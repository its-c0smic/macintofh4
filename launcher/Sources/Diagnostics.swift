import Foundation

struct Check: Identifiable {
    enum State: String {
        case ok, warn, fail
    }

    let id = UUID()
    let name: String
    let detail: String
    let state: State
}

enum Diagnostics {
    static func crossOverVersion(_ cx: URL) -> String? {
        let plist = cx.appendingPathComponent("../../Info.plist").standardizedFileURL
        guard let data = try? Data(contentsOf: plist),
              let obj = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return obj["CFBundleShortVersionString"] as? String
    }

    static func run(bottle: Bottle?, engine: WineEngine?, installed: Bool, settings: Settings) -> [Check] {
        var checks: [Check] = []

        #if arch(arm64)
        checks.append(Check(name: "Apple Silicon", detail: "arm64 host detected", state: .ok))
        #else
        checks.append(Check(name: "Apple Silicon", detail: "This build targets Intel Macs", state: .warn))
        #endif

        let v = ProcessInfo.processInfo.operatingSystemVersion
        let macOK = v.majorVersion >= 13
        checks.append(Check(name: "macOS",
                            detail: String(v.majorVersion) + "." + String(v.minorVersion) + "." + String(v.patchVersion),
                            state: macOK ? .ok : .fail))

        if let engine {
            checks.append(Check(name: engine.kind.label, detail: engine.name + " at " + engine.root.path, state: .ok))
        } else {
            checks.append(Check(name: "Wine engine", detail: "No CrossOver 26.3 engine found", state: .fail))
        }

        guard let bottle else {
            checks.append(Check(name: "Bottle", detail: "No bottle selected", state: .fail))
            return checks
        }

        let fm = FileManager.default
        let provider = bottle.url.appendingPathComponent("drive_c/windows/system32/apd12.dll")
        if fm.fileExists(atPath: provider.path) {
            checks.append(Check(name: "D3DMetal provider", detail: "apd12.dll present in the bottle", state: .ok))
        } else {
            checks.append(Check(name: "D3DMetal provider",
                                detail: "apd12.dll missing - run the game once through CrossOver first",
                                state: .fail))
        }

        if let game = bottle.gameURL {
            checks.append(Check(name: "Forza Horizon 4", detail: game.path, state: .ok))
        } else {
            checks.append(Check(name: "Forza Horizon 4", detail: "ForzaHorizon4.exe not found in this bottle", state: .fail))
        }

        if let steam = GameRunner.steamBinary(in: bottle) {
            checks.append(Check(name: "Steam", detail: "Found at " + steam.path, state: .ok))
        } else {
            checks.append(Check(name: "Steam", detail: "steam.exe not found in this bottle", state: .warn))
        }

        checks.append(Check(name: "Patches",
                            detail: installed ? "kernelbase.dll and d3d12.dll installed" : "Not installed",
                            state: installed ? .ok : .warn))

        if settings.backend == .d3dmetal && !fm.fileExists(atPath: provider.path) {
            checks.append(Check(name: "Graphics backend",
                                detail: "D3DMetal selected but apd12.dll is missing",
                                state: .fail))
        } else {
            checks.append(Check(name: "Graphics backend", detail: settings.backend.title, state: .ok))
        }

        return checks
    }

    static func report(_ checks: [Check]) -> String {
        var lines: [String] = ["MacintoFH4 compatibility report"]
        for c in checks {
            lines.append("[" + c.state.rawValue.uppercased() + "] " + c.name + ": " + c.detail)
        }
        return lines.joined(separator: "\n")
    }
}
