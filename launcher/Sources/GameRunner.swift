import Foundation
import Combine

final class GameRunner: ObservableObject {
    enum Stage: Equatable {
        case idle
        case steam
        case waiting(Int)
        case launching
        case running
        case stopped
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .steam, .waiting, .launching, .running: return true
            default: return false
            }
        }

        var title: String {
            switch self {
            case .idle: return "Idle"
            case .steam: return "Starting Steam"
            case .waiting(let s): return "Starting the game in " + String(s) + "s"
            case .launching: return "Launching Forza Horizon 4"
            case .running: return "Game is running"
            case .stopped: return "Stopped"
            case .failed(let m): return m
            }
        }
    }

    @Published private(set) var stage: Stage = .idle
    @Published private(set) var startedAt: Date?

    var log: ((String) -> Void)?

    private var steam: Process?
    private var game: Process?
    private var timer: DispatchSourceTimer?
    private var generation = 0

    // Kept so Steam can be asked to exit on its own terms.
    private var steamWine: URL?
    private var steamWindowsPath: String?
    private var steamEnvironment: [String: String]?

    var isBusy: Bool { stage.isBusy }

    // MARK: - Discovery

    static func wineBinary(_ engine: WineEngine) -> URL? {
        for rel in ["bin/wine64", "bin/wine", "wine/bin/wine64"] {
            let url = engine.root.appendingPathComponent(rel)
            if FileManager.default.isExecutableFile(atPath: url.path) { return url }
        }
        return nil
    }

    static func windowsPath(of url: URL, in bottle: Bottle) -> String? {
        let fm = FileManager.default
        let target = url.resolvingSymlinksInPath().standardizedFileURL.path
        let driveC = bottle.url.appendingPathComponent("drive_c").resolvingSymlinksInPath().path
        if target.hasPrefix(driveC + "/") {
            return "C:\\" + String(target.dropFirst(driveC.count + 1)).replacingOccurrences(of: "/", with: "\\")
        }
        let devices = bottle.url.appendingPathComponent("dosdevices")
        guard let entries = try? fm.contentsOfDirectory(at: devices, includingPropertiesForKeys: []) else { return nil }
        for entry in entries {
            let name = entry.lastPathComponent
            guard name.count == 2, name.hasSuffix(":"), let letter = name.first, letter.isLetter else { continue }
            let root = entry.resolvingSymlinksInPath().standardizedFileURL.path
            if target.hasPrefix(root + "/") {
                return String(letter).uppercased() + ":\\" + String(target.dropFirst(root.count + 1)).replacingOccurrences(of: "/", with: "\\")
            }
        }
        return nil
    }


    static func steamBinary(in bottle: Bottle) -> URL? {
        let candidates = ["drive_c/Program Files (x86)/Steam/steam.exe",
                          "drive_c/Program Files/Steam/steam.exe",
                          "drive_c/Steam/steam.exe"]
        for rel in candidates {
            let url = bottle.url.appendingPathComponent(rel)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    static func steamWindowsPath(_ bottle: Bottle) -> String? {
        guard let steam = steamBinary(in: bottle) else { return nil }
        return windowsPath(of: steam, in: bottle)
    }

    // MARK: - Launch

    func play(bottle: Bottle, engine: WineEngine, env: [String: String], delay: Double) {
        guard !isBusy else {
            log?("launch ignored: an operation is already running")
            return
        }
        guard let wine = Self.wineBinary(engine) else {
            stage = .failed(engine.name + " has no wine binary to run.")
            log?("wine binary missing in " + engine.root.path)
            return
        }
        guard let gameURL = bottle.gameURL else {
            stage = .failed("ForzaHorizon4.exe was not found in this bottle.")
            log?("ForzaHorizon4.exe not found in " + bottle.url.path)
            return
        }
        guard let gamePath = Self.windowsPath(of: gameURL, in: bottle) else {
            stage = .failed("The game sits outside drive_c; pick the bottle that contains it.")
            return
        }
        if let key = env.keys.first(where: { $0.hasPrefix("HB_TSSHIM") && env[$0] != "1" }) {
            log?("note: " + key + " is not 1")
        }

        generation += 1
        let token = generation

        var runEnv = ProcessInfo.processInfo.environment
        for (key, value) in env { runEnv[key] = value }
        runEnv["WINEPREFIX"] = bottle.url.path
        runEnv["WINEDEBUG"] = "-all"

        // A managed engine keeps the D3DMetal framework outside the Wine tree
        // and passes it when it launches. Match that so Play works without
        // opening the wrapper first.
        if engine.kind == .managed || engine.kind == .bundled {
            if let external = engine.d3dMetalFramework {
                let paths = [external.path, engine.frameworks?.path].compactMap { $0 }
                runEnv["DYLD_FALLBACK_FRAMEWORK_PATH"] = paths.joined(separator: ":")
                runEnv["DYLD_FALLBACK_LIBRARY_PATH"] = paths.joined(separator: ":")
            }
            if let frameworks = engine.frameworks {
                runEnv["GST_PLUGIN_PATH"] = frameworks.appendingPathComponent("GStreamer.framework/Versions/1.0/lib/gstreamer-1.0").path
                runEnv["D3DM_MTL4"] = "0"
            }
            if let data = try? Data(contentsOf: bottle.url.appendingPathComponent("bottle.json")),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let bottleEnv = json["environment"] as? [String: String] {
                for (key, value) in bottleEnv where key != "DYLD_INSERT_LIBRARIES" {
                    runEnv[key] = value
                }
            }
        }

        if let steamURL = Self.steamBinary(in: bottle),
           let steamPath = Self.steamWindowsPath(bottle) {
            stage = .steam
            log?("starting Steam from " + steamURL.path)
            let process = Process()
            process.executableURL = wine
            // Show Steam's window so a first-time sign-in can actually happen;
            // -silent used to hide it and leave Play spinning with no session.
            process.arguments = [steamPath]
            process.currentDirectoryURL = steamURL.deletingLastPathComponent()
            process.environment = runEnv
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                steam = process
                steamWine = wine
                steamWindowsPath = steamPath
                steamEnvironment = runEnv
            } catch {
                log?("Steam did not start: " + error.localizedDescription)
            }
        } else {
            log?("Steam is not installed in this bottle; starting the game directly")
        }

        let seconds = max(0, Int(delay.rounded()))
        stage = .waiting(seconds)
        log?("game starts in " + String(seconds) + "s")

        let source = DispatchSource.makeTimerSource(queue: .main)
        var remaining = seconds
        source.schedule(deadline: .now() + 1, repeating: 1)
        source.setEventHandler { [weak self] in
            guard let self, self.generation == token else { return }
            remaining -= 1
            if remaining > 0 {
                self.stage = .waiting(remaining)
            } else {
                source.cancel()
                self.timer = nil
                self.launchGame(wine: wine,
                                gamePath: gamePath,
                                workingDirectory: gameURL.deletingLastPathComponent(),
                                environment: runEnv,
                                token: token)
            }
        }
        timer = source
        source.resume()
    }

    private func launchGame(wine: URL,
                            gamePath: String,
                            workingDirectory: URL,
                            environment: [String: String],
                            token: Int) {
        guard generation == token else { return }
        stage = .launching
        log?("launching " + gamePath)

        let process = Process()
        process.executableURL = wine
        process.arguments = [gamePath]
        process.currentDirectoryURL = workingDirectory
        process.environment = environment

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            DispatchQueue.main.async {
                for line in lines where !line.isEmpty {
                    self?.log?("game: " + line)
                }
            }
        }

        process.terminationHandler = { [weak self] finished in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.log?("game exited with status " + String(finished.terminationStatus))
                self.stage = .stopped
                self.startedAt = nil
                self.game = nil
                self.requestSteamShutdown()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    guard let self, case .stopped = self.stage else { return }
                    self.stage = .idle
                }
            }
        }

        do {
            try process.run()
            game = process
            startedAt = Date()
            stage = .running
            log?("game process started")
        } catch {
            stage = .failed("Could not start the game: " + error.localizedDescription)
            log?("launch failed: " + error.localizedDescription)
        }
    }

    func stop() {
        generation += 1
        timer?.cancel()
        timer = nil
        game?.terminate()
        requestSteamShutdown()
        game = nil
        startedAt = nil
        stage = .stopped
        log?("stopped")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, case .stopped = self.stage else { return }
            self.stage = .idle
        }
    }

    /// Called when the application closes. Steam is asked to exit so it can
    /// write its login state; the game process is stopped directly.
    func shutdownForExit() {
        generation += 1
        timer?.cancel()
        timer = nil
        game?.terminate()
        game = nil
        requestSteamShutdown()
    }

    /// Steam saves its session when it is told to quit. Killing the process
    /// costs the user their stored sign-in, so ask it to close first and only
    /// force it if it does not.
    private func requestSteamShutdown() {
        guard let steam, steam.isRunning else {
            self.steam = nil
            return
        }
        guard let wine = steamWine,
              let path = steamWindowsPath,
              let environment = steamEnvironment else {
            steam.terminate()
            self.steam = nil
            return
        }

        log?("asking Steam to shut down")
        let helper = Process()
        helper.executableURL = wine
        helper.arguments = [path, "-shutdown"]
        helper.environment = environment
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        do {
            try helper.run()
        } catch {
            log?("Steam shutdown command failed: " + error.localizedDescription)
            steam.terminate()
            self.steam = nil
            return
        }

        let deadline = Date().addingTimeInterval(8)
        let running = steam
        DispatchQueue.global(qos: .utility).async { [weak self] in
            while Date() < deadline {
                if !running.isRunning {
                    DispatchQueue.main.async { self?.steam = nil }
                    return
                }
                Thread.sleep(forTimeInterval: 0.25)
            }
            guard running.isRunning else { return }
            self?.log?("Steam did not close in time; stopping it")
            running.terminate()
            DispatchQueue.main.async { self?.steam = nil }
        }
    }
}
