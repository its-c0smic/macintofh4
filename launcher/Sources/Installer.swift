import Foundation
import CryptoKit
import Darwin

struct Bottle: Identifiable, Hashable {
    let id: String
    let url: URL
    let name: String
    let hasGame: Bool

    var gameURL: URL? { Installer.findGame(in: url) }
    var steamPath: String { "C:\\Program Files (x86)\\Steam" }
}

enum LauncherError: LocalizedError {
    case crossOverMissing
    case notABottle(String)
    case patchesMissing(String)
    case corruptPatch(String)
    case applyFailed(String)
    case locked
    case restoreIncomplete([String])

    var errorDescription: String? {
        switch self {
        case .crossOverMissing:
            return "CrossOver was not found in /Applications. Install CrossOver 26.3 or newer first."
        case .notABottle(let p):
            return "No Windows prefix was found at " + p + "."
        case .patchesMissing(let p):
            return "Patch files are missing from " + p + "."
        case .corruptPatch(let name):
            return name + " does not match the published checksum. Download the release again."
        case .applyFailed(let m):
            return m
        case .locked:
            return "Another install or restore is already running for this bottle."
        case .restoreIncomplete(let files):
            return "Some files could not be restored: " + files.joined(separator: ", ")
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .locked:
            return "Wait for the current operation to finish, then try again."
        case .corruptPatch:
            return "Reinstall the launcher from the official release page."
        case .restoreIncomplete:
            return "Keep the *.bak_macintofh4 files and retry, or restore them by hand. See docs/install-manual.md."
        default:
            return nil
        }
    }
}

enum Patch: String, CaseIterable, Codable {
    case kernelbase = "kernelbase.dll"
    case d3d12 = "d3d12.dll"

    var summary: String {
        switch self {
        case .kernelbase:
            return "Answers the UWP/VCLibs package query the game blocks on at startup."
        case .d3d12:
            return "Proxy between the game and D3DMetal: input stride, aligned heap and exception bypasses."
        }
    }
}

struct PatchStatus: Identifiable {
    enum State: String {
        case patched, original, missing, modified

        var label: String {
            switch self {
            case .patched: return "Patched"
            case .original: return "Original"
            case .missing: return "Missing"
            case .modified: return "Changed"
            }
        }
    }

    let id: String
    let patch: Patch
    let location: String
    let url: URL
    let state: State
    let sha: String?
    let backupSHA: String?
}

struct InstallReport {
    var installed: [String] = []
    var skipped: [String] = []
    var warnings: [String] = []
    var environmentWritten = false
}

struct RestoreReport {
    var restored: [String] = []
    var failed: [String] = []
    var environmentReverted = false
}

struct InstallManifest: Codable {
    struct Entry: Codable {
        var path: String
        var backup: String
        var installedSHA: String
        var backupSHA: String
    }

    var version: String
    var installedAt: Date
    var entries: [Entry]
}

final class InstallLock {
    private let descriptor: Int32
    private let url: URL

    init(bottle: Bottle) throws {
        let fm = FileManager.default
        let dir = bottle.url.appendingPathComponent(".macintofh4")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("lock")
        descriptor = open(url.path, O_CREAT | O_RDWR, 0o644)
        guard descriptor >= 0 else { throw LauncherError.applyFailed("Could not create the bottle lock file.") }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            throw LauncherError.locked
        }
    }

    deinit {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}

struct WineEngine {
    enum Kind: String {
        case crossOver, managed, bundled

        var label: String {
            switch self {
            case .crossOver: return "CrossOver"
            case .managed: return "Wine engine"
            case .bundled: return "Bundled engine"
            }
        }
    }

    let root: URL          // contains bin/wine and lib/wine/x86_64-windows
    let bundleRoot: URL?   // outer folder with renderers/ and frameworks/
    let kind: Kind
    let version: String?

    var name: String {
        switch kind {
        case .crossOver: return "CrossOver" + (version.map { " " + $0 } ?? "")
        case .managed: return WineEngine.family(for: root) + (version.map { " " + $0 } ?? " engine")
        case .bundled: return "Bundled engine" + (version.map { " " + $0 } ?? "")
        }
    }

    var d3dMetalFramework: URL? {
        bundleRoot?.appendingPathComponent("renderers/d3dmetal/external")
    }

    var frameworks: URL? { bundleRoot?.appendingPathComponent("frameworks") }

    /// An installer keeps engines at `<support>/<vendor>/engines/<id>/engine`;
    /// the folder name carries the build, for example `x64-crossover26.3-r24`.
    static func family(for root: URL) -> String {
        root.deletingLastPathComponent().lastPathComponent.lowercased().contains("crossover") ? "CrossOver" : "Wine"
    }

    static func version(in identifier: String) -> String? {
        for marker in ["crossover", "wine-"] {
            guard let range = identifier.range(of: marker) else { continue }
            let digits = identifier[range.upperBound...].drop { $0 == "-" || $0 == "_" }.prefix { $0.isNumber || $0 == "." }
            if !digits.isEmpty { return String(digits) }
        }
        return nil
    }

    /// Every engine folder installed under Application Support, newest first.
    static func installedEngineFolders() -> [URL] {
        let fm = FileManager.default
        let support = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let hosts = (try? fm.contentsOfDirectory(at: support, includingPropertiesForKeys: nil)) ?? []
        var folders: [URL] = []
        for host in hosts {
            let engines = host.appendingPathComponent("engines")
            guard let items = try? fm.contentsOfDirectory(at: engines, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for item in items where fm.fileExists(atPath: item.appendingPathComponent("engine/bin/wine").path) {
                folders.append(item)
            }
        }
        return folders.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
    }
}

struct Installer {
    static let version = "2.1.2"
    static let managedEnvironmentKeys = [
        "CX_GRAPHICS_BACKEND", "HB_D3D12_REAL",
        "HB_TSSHIM_EXPLICIT_INPUT_OFFSETS", "HB_TSSHIM_FIX_WORLD_ENTRY",
        "HB_TSSHIM_FIX_ALIGNED_HEAP", "HB_TSSHIM_FIX_DRIFT_ZONE"
    ]
    static let backupSuffix = ".bak_macintofh4"

    let crossOver: URL
    let patches: URL

    // MARK: - Discovery

    static func locateEngine(bundle: Bundle = .main) -> WineEngine? {
        let fm = FileManager.default

        // 1. Engine shipped inside the app.
        if let res = bundle.resourceURL {
            let outer = res.appendingPathComponent("engine")
            // Accept both layouts: a bare engine tree, or an installer's
            // <engine-id>/engine + manifest.json.
            for root in [outer, outer.appendingPathComponent("engine")] {
                guard fm.fileExists(atPath: root.appendingPathComponent("lib/wine/x86_64-windows/kernelbase.dll").path) else { continue }
                let manifest = (try? String(contentsOf: outer.appendingPathComponent("manifest.json"), encoding: .utf8))
                    ?? (try? String(contentsOf: root.appendingPathComponent("manifest.json"), encoding: .utf8))
                let version = manifest.flatMap { $0.contains("x64-crossover26.3") ? "26.3" : nil }
                return WineEngine(root: root, bundleRoot: outer, kind: .bundled, version: version)
            }
        }

        // 2. CrossOver.
        let crossOver = [
            "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver",
            NSHomeDirectory() + "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver"
        ]
        for path in crossOver where fm.fileExists(atPath: path + "/lib/wine/x86_64-windows/kernelbase.dll") {
            let url = URL(fileURLWithPath: path)
            return WineEngine(root: url, bundleRoot: nil, kind: .crossOver, version: nil)
        }

        // 3. Engines that another installer manages under Application Support.
        if let folder = WineEngine.installedEngineFolders().first {
            return WineEngine(root: folder.appendingPathComponent("engine"), bundleRoot: folder,
                              kind: .managed, version: WineEngine.version(in: folder.lastPathComponent))
        }
        return nil
    }

    static func installedEngine(identifier: String) -> WineEngine? {
        guard let base = WineEngine.installedEngineFolders().first(where: { $0.lastPathComponent == identifier }) else { return nil }
        return WineEngine(root: base.appendingPathComponent("engine"), bundleRoot: base,
                          kind: .managed, version: WineEngine.version(in: identifier))
    }

    /// A bottle may record the engine it was built with; follow that choice when we can.
    static func engine(for bottle: Bottle, fallback: WineEngine?) -> WineEngine? {
        guard let data = try? Data(contentsOf: bottle.url.appendingPathComponent("bottle.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["engineID"] as? String,
              let engine = installedEngine(identifier: id) else { return fallback }
        return engine
    }

    static func locateCrossOver() -> URL? { locateEngine()?.root }

    static func locatePatches() -> URL? {
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL { candidates.append(res.appendingPathComponent("patches")) }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        candidates.append(exe.deletingLastPathComponent().appendingPathComponent("patches"))
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("patches"))
        for url in candidates where FileManager.default.fileExists(atPath: url.appendingPathComponent("kernelbase.dll").path) {
            return url
        }
        return nil
    }

    static func findGame(in bottle: URL) -> URL? {
        let fm = FileManager.default
        let direct = ["Program Files (x86)/Steam/steamapps/common/ForzaHorizon4/ForzaHorizon4.exe",
                      "Program Files/Steam/steamapps/common/ForzaHorizon4/ForzaHorizon4.exe",
                      "steamapps/common/ForzaHorizon4/ForzaHorizon4.exe",
                      "Program Files (x86)/SteamLibrary/steamapps/common/ForzaHorizon4/ForzaHorizon4.exe"]
        for rel in direct {
            let url = bottle.appendingPathComponent(rel)
            if fm.fileExists(atPath: url.path) { return url }
        }
        let roots = ["Program Files (x86)/Steam", "Program Files/Steam", "SteamLibrary", "Games"]
        for root in roots {
            let base = bottle.appendingPathComponent(root)
            guard let e = fm.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey],
                                        options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let item as URL in e where item.lastPathComponent == "ForzaHorizon4.exe" {
                return item
            }
        }

        // Libraries mapped through the bottle's dosdevices.
        var volumes: [URL] = []
        let devices = bottle.appendingPathComponent("dosdevices")
        if let entries = try? fm.contentsOfDirectory(at: devices, includingPropertiesForKeys: [.isSymbolicLinkKey]) {
            for entry in entries {
                let name = entry.lastPathComponent
                guard name.count == 2, name.hasSuffix(":"), name.first!.isLetter else { continue }
                volumes.append(entry.resolvingSymlinksInPath())
            }
        }
        let libraryPaths = [
            "SteamLibrary/steamapps/common/ForzaHorizon4/ForzaHorizon4.exe",
            "steamapps/common/ForzaHorizon4/ForzaHorizon4.exe",
            "Games/ForzaHorizon4/ForzaHorizon4.exe"
        ]
        for volume in volumes {
            for rel in libraryPaths {
                let url = volume.appendingPathComponent(rel)
                if fm.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }

    static func bottles(engine: WineEngine) -> [Bottle] {
        let fm = FileManager.default
        let home = URL(fileURLWithPath: NSHomeDirectory())
        var roots = [home.appendingPathComponent("Library/Application Support/CrossOver/Bottles")]
        let support = home.appendingPathComponent("Library/Application Support")
        if let hosts = try? fm.contentsOfDirectory(at: support, includingPropertiesForKeys: nil) {
            for host in hosts {
                roots.append(host.appendingPathComponent("Bottles"))
                roots.append(host.appendingPathComponent("bottles"))
            }
        }
        var seen = Set<String>()
        var out: [Bottle] = []
        for dir in roots {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey]) else { continue }
            for item in items {
                guard (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                guard fm.fileExists(atPath: item.appendingPathComponent("drive_c").path) else { continue }
                let key = item.resolvingSymlinksInPath().path
                guard seen.insert(key).inserted else { continue }
                out.append(Bottle(id: item.path, url: item, name: item.lastPathComponent, hasGame: findGame(in: item) != nil))
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func bottle(at url: URL) throws -> Bottle {
        guard FileManager.default.fileExists(atPath: url.appendingPathComponent("drive_c").path) else {
            throw LauncherError.notABottle(url.path)
        }
        return Bottle(id: url.path, url: url, name: url.lastPathComponent, hasGame: findGame(in: url) != nil)
    }

    // MARK: - Locations

    var engineDir: URL { crossOver.appendingPathComponent("lib/wine/x86_64-windows") }
    func bottleDir(_ bottle: Bottle) -> URL { bottle.url.appendingPathComponent("drive_c/windows/system32") }
    func manifestURL(_ bottle: Bottle) -> URL { bottle.url.appendingPathComponent(".macintofh4/manifest.json") }

    func targets(_ bottle: Bottle) -> [(patch: Patch, dir: URL, label: String)] {
        var out: [(Patch, URL, String)] = []
        for patch in Patch.allCases { out.append((patch, engineDir, "engine")) }
        for patch in Patch.allCases { out.append((patch, bottleDir(bottle), "bottle")) }
        return out
    }

    // MARK: - State

    func status(_ bottle: Bottle) -> [PatchStatus] {
        let fm = FileManager.default
        let expected = (try? expectedHashes()) ?? [:]
        return targets(bottle).map { target in
            let dst = target.dir.appendingPathComponent(target.patch.rawValue)
            let bak = dst.appendingPathExtension("bak_macintofh4")
            let exists = fm.fileExists(atPath: dst.path)
            let sha = try? Self.sha256(dst)
            let backupSHA = try? Self.sha256(bak)
            var state: PatchStatus.State = .missing
            if let sha {
                if let want = expected[target.patch.rawValue], sha == want {
                    state = .patched
                } else if backupSHA == nil || sha == backupSHA {
                    state = .original
                } else {
                    state = .modified
                }
            }
            return PatchStatus(id: target.patch.rawValue + "." + target.label,
                               patch: target.patch,
                               location: target.label,
                               url: dst,
                               state: exists ? state : .missing,
                               sha: sha,
                               backupSHA: backupSHA)
        }
    }

    func installed(_ bottle: Bottle) -> Bool {
        status(bottle).allSatisfy { $0.state == .patched }
    }

    func hasBackups(_ bottle: Bottle) -> Bool {
        FileManager.default.fileExists(atPath: manifestURL(bottle).path)
            || targets(bottle).contains { FileManager.default.fileExists(atPath: $0.dir.appendingPathComponent($0.patch.rawValue + Self.backupSuffix).path) }
    }

    func missingProvider(_ bottle: Bottle) -> Bool {
        !FileManager.default.fileExists(atPath: bottleDir(bottle).appendingPathComponent("apd12.dll").path)
    }

    // MARK: - Checksums

    static func sha256(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1 << 20) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Hashes of the patch files this build expects: SHA256SUMS when shipped,
    /// otherwise the files next to the launcher.
    func expectedHashes() throws -> [String: String] {
        var out: [String: String] = [:]
        let sums = patches.appendingPathComponent("SHA256SUMS")
        if let text = try? String(contentsOf: sums, encoding: .utf8) {
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: " ", omittingEmptySubsequences: true)
                guard parts.count >= 2 else { continue }
                let name = parts.last!.trimmingCharacters(in: CharacterSet(charactersIn: "*"))
                if Patch(rawValue: name) != nil { out[name] = String(parts[0]).lowercased() }
            }
        }
        for patch in Patch.allCases where out[patch.rawValue] == nil {
            let src = patches.appendingPathComponent(patch.rawValue)
            if let sha = try? Self.sha256(src) { out[patch.rawValue] = sha }
        }
        return out
    }

    func validatePatchSources() throws -> [Patch: String] {
        let fm = FileManager.default
        var hashes: [Patch: String] = [:]
        for patch in Patch.allCases {
            let src = patches.appendingPathComponent(patch.rawValue)
            guard fm.fileExists(atPath: src.path) else { throw LauncherError.patchesMissing(patches.path) }
            let size = (try? src.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size > 64 * 1024 else { throw LauncherError.corruptPatch(patch.rawValue) }
            let handle = try FileHandle(forReadingFrom: src)
            let magic = (try? handle.read(upToCount: 2)) ?? Data()
            try? handle.close()
            guard magic == Data([0x4D, 0x5A]) else { throw LauncherError.corruptPatch(patch.rawValue) }
            let sha = try Self.sha256(src)
            hashes[patch] = sha
        }
        let expected = try expectedHashes()
        for (patch, sha) in hashes {
            if let want = expected[patch.rawValue], want != sha {
                throw LauncherError.corruptPatch(patch.rawValue)
            }
        }
        return hashes
    }

    // MARK: - Install

    func install(into bottle: Bottle, env: [String: String], progress: (String) -> Void) throws -> InstallReport {
        let lock = try InstallLock(bottle: bottle)
        defer { _ = lock }

        let fm = FileManager.default
        guard fm.fileExists(atPath: engineDir.path) else {
            throw LauncherError.applyFailed("The CrossOver engine directory is missing: " + engineDir.path)
        }
        guard fm.fileExists(atPath: bottleDir(bottle).path) else {
            throw LauncherError.applyFailed("This bottle has no drive_c/windows/system32 directory.")
        }

        progress("Checking the patch files")
        let sourceHashes = try validatePatchSources()

        var report = InstallReport()
        var doneTargets: [(URL, URL)] = []

        func rollback() {
            for (dst, bak) in doneTargets.reversed() where fm.fileExists(atPath: bak.path) {
                try? Self.replace(dst: dst, with: bak)
                progress("Rolled back " + dst.lastPathComponent + " in " + dst.deletingLastPathComponent().lastPathComponent)
            }
        }

        do {
            for target in targets(bottle) {
                let src = patches.appendingPathComponent(target.patch.rawValue)
                let dst = target.dir.appendingPathComponent(target.patch.rawValue)
                let bak = target.dir.appendingPathComponent(target.patch.rawValue + Self.backupSuffix)
                    .deletingLastPathComponent()
                    .appendingPathComponent(target.patch.rawValue + Self.backupSuffix)
                let label = target.patch.rawValue + " (" + target.label + ")"

                if !fm.fileExists(atPath: dst.path) {
                    throw LauncherError.applyFailed("Missing " + dst.path + ". The bottle or engine is incomplete.")
                }

                let currentSHA = try Self.sha256(dst)
                let sourceSHA = sourceHashes[target.patch] ?? ""
                if currentSHA == sourceSHA {
                    report.skipped.append(label)
                    progress(label + " is already patched")
                    continue
                }

                if !fm.fileExists(atPath: bak.path) {
                    progress("Backing up " + label)
                    try Self.copyPreservingPermissions(from: dst, to: bak)
                    let backupSHA = try Self.sha256(bak)
                    guard backupSHA == currentSHA else {
                        throw LauncherError.applyFailed("Backup verification failed for " + dst.path)
                    }
                } else {
                    let backupSHA = try Self.sha256(bak)
                    if backupSHA == sourceSHA {
                        report.warnings.append("The backup for " + label + " already contains the patched file; the original cannot be recovered from it.")
                    }
                }

                progress("Installing " + label)
                try Self.replace(dst: dst, with: src)
                guard try Self.sha256(dst) == sourceSHA else {
                    throw LauncherError.applyFailed("Checksum mismatch after installing " + dst.path)
                }
                doneTargets.append((dst, bak))
                report.installed.append(label)
            }
        } catch {
            rollback()
            throw error
        }

        progress("Writing environment")
        switch writeEnvironment(bottle: bottle, env: env, progress: progress) {
        case .written: report.environmentWritten = true
        case .missingSection: report.warnings.append("cxbottle.conf has no [EnvironmentVariables] section; variables are passed at launch instead.")
        case .noConfig: report.warnings.append("cxbottle.conf is missing; variables are passed at launch instead.")
        }

        if missingProvider(bottle) {
            report.warnings.append("apd12.dll (GPTK 4 / D3DMetal) is missing from this bottle.")
        }

        try writeManifest(bottle: bottle, hashes: sourceHashes, progress: progress)
        progress("Done")
        return report
    }

    // MARK: - Restore

    func uninstall(from bottle: Bottle, progress: (String) -> Void) throws -> RestoreReport {
        let lock = try InstallLock(bottle: bottle)
        defer { _ = lock }

        let fm = FileManager.default
        var report = RestoreReport()

        for target in targets(bottle) {
            let dst = target.dir.appendingPathComponent(target.patch.rawValue)
            let bak = target.dir.appendingPathComponent(target.patch.rawValue + Self.backupSuffix)
            let label = target.patch.rawValue + " (" + target.label + ")"

            guard fm.fileExists(atPath: bak.path) else {
                if fm.fileExists(atPath: dst.path) { report.failed.append(label + ": no backup") }
                continue
            }
            let backupSHA = (try? Self.sha256(bak)) ?? ""
            do {
                progress("Restoring " + label)
                try Self.replace(dst: dst, with: bak)
                let restoredSHA = try Self.sha256(dst)
                guard !backupSHA.isEmpty, restoredSHA == backupSHA else {
                    throw LauncherError.applyFailed("Restored file does not match the backup")
                }
                try fm.removeItem(at: bak)
                report.restored.append(label)
                progress("Restored " + label)
            } catch {
                report.failed.append(label + ": " + error.localizedDescription)
                progress("Could not restore " + label + ": " + error.localizedDescription)
            }
        }

        report.environmentReverted = revertEnvironment(bottle: bottle, progress: progress)

        if report.failed.isEmpty {
            try? fm.removeItem(at: manifestURL(bottle))
            progress("All originals restored")
        } else {
            throw LauncherError.restoreIncomplete(report.failed)
        }
        return report
    }

    // MARK: - Environment

    enum EnvironmentResult {
        case written
        case missingSection
        case noConfig
    }

    @discardableResult
    func writeEnvironment(bottle: Bottle, env: [String: String], progress: (String) -> Void) -> EnvironmentResult {
        let conf = bottle.url.appendingPathComponent("cxbottle.conf")
        guard var text = try? String(contentsOf: conf, encoding: .utf8) else { return .noConfig }
        let crlf = text.contains("\r\n")
        var lines = text.components(separatedBy: crlf ? "\r\n" : "\n")

        guard let header = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "[EnvironmentVariables]" }) else {
            return .missingSection
        }

        func sectionEnd() -> Int {
            var i = header + 1
            while i < lines.count {
                if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("[") { return i }
                i += 1
            }
            return lines.count
        }

        for key in Self.managedEnvironmentKeys where env[key] == nil {
            var i = header + 1
            while i < sectionEnd() {
                if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("\"" + key + "\"") {
                    lines.remove(at: i)
                } else {
                    i += 1
                }
            }
        }

        for (key, value) in env.sorted(by: { $0.key < $1.key }) {
            let entry = "\"" + key + "\" = \"" + value + "\""
            let end = sectionEnd()
            if let existing = lines[header..<end].firstIndex(where: {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix("\"" + key + "\"")
            }) {
                lines[existing] = entry
            } else {
                lines.insert(entry, at: end)
            }
        }

        text = lines.joined(separator: crlf ? "\r\n" : "\n")
        do {
            try Self.atomicWrite(text.data(using: .utf8) ?? Data(), to: conf)
            progress("Wrote " + String(env.count) + " environment variables")
            return .written
        } catch {
            progress("Could not write cxbottle.conf: " + error.localizedDescription)
            return .noConfig
        }
    }

    func revertEnvironment(bottle: Bottle, progress: (String) -> Void) -> Bool {
        let conf = bottle.url.appendingPathComponent("cxbottle.conf")
        guard var text = try? String(contentsOf: conf, encoding: .utf8) else { return false }
        let crlf = text.contains("\r\n")
        var lines = text.components(separatedBy: crlf ? "\r\n" : "\n")
        guard let header = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "[EnvironmentVariables]" }) else {
            return false
        }
        var end = lines.count
        var i = header + 1
        while i < lines.count {
            if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("[") { end = i; break }
            i += 1
        }
        var removed = 0
        var index = header + 1
        while index < end {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if Self.managedEnvironmentKeys.contains(where: { trimmed.hasPrefix("\"" + $0 + "\"") }) {
                lines.remove(at: index)
                end -= 1
                removed += 1
            } else {
                index += 1
            }
        }
        guard removed > 0 else { return true }
        text = lines.joined(separator: crlf ? "\r\n" : "\n")
        do {
            try Self.atomicWrite(text.data(using: .utf8) ?? Data(), to: conf)
            progress("Removed " + String(removed) + " environment entries")
            return true
        } catch {
            progress("Could not update cxbottle.conf: " + error.localizedDescription)
            return false
        }
    }

    // MARK: - Manifest

    func writeManifest(bottle: Bottle, hashes: [Patch: String], progress: (String) -> Void) throws {
        var entries: [InstallManifest.Entry] = []
        for target in targets(bottle) {
            let dst = target.dir.appendingPathComponent(target.patch.rawValue)
            let bak = target.dir.appendingPathComponent(target.patch.rawValue + Self.backupSuffix)
            guard let installedSHA = try? Self.sha256(dst) else { continue }
            let backupSHA = (try? Self.sha256(bak)) ?? ""
            entries.append(.init(path: dst.path, backup: bak.path, installedSHA: installedSHA, backupSHA: backupSHA))
        }
        let manifest = InstallManifest(version: Self.version, installedAt: Date(), entries: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let dir = bottle.url.appendingPathComponent(".macintofh4")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Self.atomicWrite(try encoder.encode(manifest), to: manifestURL(bottle))
        progress("Recorded install manifest")
    }

    func manifest(_ bottle: Bottle) -> InstallManifest? {
        guard let data = try? Data(contentsOf: manifestURL(bottle)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(InstallManifest.self, from: data)
    }

    // MARK: - File helpers

    static func copyPreservingPermissions(from src: URL, to dst: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
        try fm.copyItem(at: src, to: dst)
        let attrs = try? fm.attributesOfItem(atPath: src.path)
        if let permissions = attrs?[.posixPermissions] {
            try? fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: dst.path)
        }
    }

    /// Copies src over dst atomically, keeping dst permissions when it exists.
    static func replace(dst: URL, with src: URL) throws {
        let fm = FileManager.default
        let dir = dst.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".macintofh4-" + dst.lastPathComponent + "-" + UUID().uuidString + ".tmp")
        defer { try? fm.removeItem(at: tmp) }
        try fm.copyItem(at: src, to: tmp)
        if let permissions = (try? fm.attributesOfItem(atPath: dst.path))?[.posixPermissions] {
            try? fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: tmp.path)
        } else {
            try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: tmp.path)
        }
        guard rename(tmp.path, dst.path) == 0 else {
            throw LauncherError.applyFailed("Could not replace " + dst.path + " (" + String(cString: strerror(errno)) + ")")
        }
    }

    static func atomicWrite(_ data: Data, to url: URL) throws {
        let dir = url.deletingLastPathComponent()
        let tmp = dir.appendingPathComponent(".macintofh4-" + url.lastPathComponent + "-" + UUID().uuidString + ".tmp")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try data.write(to: tmp, options: .atomic)
        if let permissions = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] {
            try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: tmp.path)
        }
        guard rename(tmp.path, url.path) == 0 else {
            throw LauncherError.applyFailed("Could not write " + url.path + " (" + String(cString: strerror(errno)) + ")")
        }
    }
}
