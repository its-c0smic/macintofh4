import Foundation
import Combine

final class Settings: ObservableObject {
    enum Backend: String, CaseIterable, Identifiable {
        case d3dmetal
        case wined3d

        var id: String { rawValue }
        var title: String {
            switch self {
            case .d3dmetal: return "D3DMetal (GPTK 4)"
            case .wined3d: return "WineD3D"
            }
        }
    }

    @Published var backend: Backend { didSet { save() } }
    @Published var fixStride: Bool { didSet { save() } }
    @Published var fixWorldEntry: Bool { didSet { save() } }
    @Published var fixHeap: Bool { didSet { save() } }
    @Published var fixDrift: Bool { didSet { save() } }
    @Published var verbose: Bool { didSet { save() } }

    private let defaults = UserDefaults.standard

    init() {
        let storedBackend = defaults.string(forKey: "backend").flatMap(Backend.init(rawValue:)) ?? .d3dmetal
        backend = storedBackend
        fixStride = defaults.object(forKey: "fixStride") as? Bool ?? true
        fixWorldEntry = defaults.object(forKey: "fixWorldEntry") as? Bool ?? true
        fixHeap = defaults.object(forKey: "fixHeap") as? Bool ?? true
        fixDrift = defaults.object(forKey: "fixDrift") as? Bool ?? true
        verbose = defaults.object(forKey: "verbose") as? Bool ?? false
    }

    var environment: [String: String] {
        var env: [String: String] = [
            "CX_GRAPHICS_BACKEND": backend == .d3dmetal ? "d3dmetal" : "wined3d"
        ]
        if fixStride { env["HB_TSSHIM_EXPLICIT_INPUT_OFFSETS"] = "1" }
        if fixWorldEntry { env["HB_TSSHIM_FIX_WORLD_ENTRY"] = "1" }
        if fixHeap { env["HB_TSSHIM_FIX_ALIGNED_HEAP"] = "1" }
        if fixDrift { env["HB_TSSHIM_FIX_DRIFT_ZONE"] = "1" }
        return env
    }

    func reset() {
        backend = .d3dmetal
        fixStride = true
        fixWorldEntry = true
        fixHeap = true
        fixDrift = true
        verbose = false
    }

    private func save() {
        defaults.set(backend.rawValue, forKey: "backend")
        defaults.set(fixStride, forKey: "fixStride")
        defaults.set(fixWorldEntry, forKey: "fixWorldEntry")
        defaults.set(fixHeap, forKey: "fixHeap")
        defaults.set(fixDrift, forKey: "fixDrift")
        defaults.set(verbose, forKey: "verbose")
    }
}
