import SwiftUI
import AppKit

struct PlayScreen: View {
    @EnvironmentObject var model: AppModel
    @Binding var route: Route
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                stage(width: geo.size.width)
                if hasNotice {
                    notices.padding(.horizontal, 24).padding(.vertical, 12)
                }
                rail
            }
        }
        .background(Ink.base)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.refresh() } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Check engines, bottles and patches again")
            }
        }
    }

    // MARK: - State

    private enum StageAction {
        case play, stop, install, chooseBottle, getCrossOver, fixGraphics
    }

    private var action: StageAction {
        if model.runner.isBusy { return .stop }
        if model.engine == nil { return .getCrossOver }
        if model.selectedBottle == nil { return .chooseBottle }
        if !model.installed { return .install }
        if model.providerMissing { return .fixGraphics }
        return .play
    }

    private var actionTitle: String {
        switch action {
        case .play: return "Play"
        case .stop: return "Stop"
        case .install: return "Install Patches"
        case .chooseBottle: return "Choose Bottle"
        case .getCrossOver: return "Get CrossOver"
        case .fixGraphics: return "Open Diagnostics"
        }
    }

    private var actionIcon: String {
        switch action {
        case .play: return "play.fill"
        case .stop: return "stop.fill"
        case .install: return "arrow.down.circle.fill"
        case .chooseBottle: return "folder.fill"
        case .getCrossOver: return "arrow.up.right.square.fill"
        case .fixGraphics: return "stethoscope"
        }
    }

    private func perform() {
        switch action {
        case .play: model.play()
        case .stop: model.stop()
        case .install:
            model.installPatches()
            route = .patches
        case .chooseBottle: model.chooseBottle()
        case .getCrossOver:
            NSWorkspace.shared.open(URL(string: "https://www.codeweavers.com/crossover")!)
        case .fixGraphics: route = .diagnostics
        }
    }

    private var statusText: String {
        if model.runner.isBusy { return "Running" }
        if model.engine == nil { return "CrossOver not found" }
        if model.selectedBottle == nil { return "No bottle selected" }
        if !model.installed { return "Patches not installed" }
        if model.providerMissing { return "D3DMetal provider missing" }
        return "Ready"
    }

    private var statusState: Check.State {
        model.ready || model.runner.isBusy ? .ok : .warn
    }

    private var readinessHint: String? {
        if model.runner.isBusy { return nil }
        if model.engine == nil { return "CrossOver 26.3 or newer is needed to run Forza Horizon 4." }
        if model.selectedBottle == nil { return "Pick the bottle that holds Steam and Forza Horizon 4." }
        if !model.installed { return "Copy the patched libraries into the engine and this bottle." }
        if model.providerMissing { return "This bottle is missing the D3DMetal provider." }
        return nil
    }

    private var metaText: String {
        let engine = model.activeEngine?.name ?? "No engine"
        let bottle = model.selectedBottle?.name ?? "No bottle"
        return engine + "  ·  " + bottle
    }

    private var patchValue: String {
        guard !model.statuses.isEmpty else { return "Unavailable" }
        let count = model.statuses.filter { $0.state == .patched }.count
        if count == model.statuses.count { return String(count) + " of " + String(count) + " patched" }
        if count == 0 { return "Not installed" }
        return String(count) + " of " + String(model.statuses.count) + " patched"
    }

    private var patchState: Check.State {
        guard !model.statuses.isEmpty else { return .warn }
        return model.installed ? .ok : .warn
    }

    private var graphicsValue: String {
        model.providerMissing ? "Provider missing" : model.settings.backend.d3dLabel
    }

    private var graphicsState: Check.State {
        model.providerMissing ? .warn : .ok
    }

    private var steamValue: String {
        if model.auth.signedIn, !model.auth.playerName.isEmpty { return model.auth.playerName }
        return model.auth.signedIn ? "Signed in" : "Not signed in"
    }

    private var steamDot: Color {
        model.auth.signedIn ? Ink.green : Ink.text3
    }

    // MARK: - Stage

    private func stage(width: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            art
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.80), location: 0.0),
                    .init(color: .black.opacity(0.30), location: 0.42),
                    .init(color: .clear, location: 0.78)
                ],
                startPoint: .leading, endPoint: .trailing
            )
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.38),
                    .init(color: .black.opacity(0.34), location: 0.74),
                    .init(color: .black.opacity(0.86), location: 1.0)
                ],
                startPoint: .top, endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                statusPill
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 24) {
                    VStack(alignment: .leading, spacing: 7) {
                        Rectangle()
                            .fill(Ink.accent)
                            .frame(width: 46, height: 3)
                            .padding(.bottom, 5)
                        Text("Forza Horizon 4")
                            .font(.custom("AvenirNextCondensed-HeavyItalic", size: min(60, max(42, width * 0.05))))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.35), radius: 10, y: 2)
                        Text(metaText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.78))
                        if let readinessHint {
                            Text(readinessHint)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.62))
                                .padding(.top, 1)
                        }
                    }
                    Spacer(minLength: 16)
                    actionButton
                }
            }
            .padding(.horizontal, 30)
            .padding(.top, 24)
            .padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var art: some View {
        Color.clear
            .overlay {
                if let image = Self.hero {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                } else {
                    Ink.horizon
                }
            }
            .clipped()
    }

    private static let hero: NSImage? = {
        guard let url = Bundle.main.url(forResource: "hero", withExtension: "jpg") else { return nil }
        return NSImage(contentsOf: url)
    }()

    private var statusPill: some View {
        HStack(spacing: 7) {
            StatusDot(state: statusState, size: 6)
            Text(statusText)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
            if model.runner.isBusy, let start = model.runner.startedAt {
                Rectangle().fill(.white.opacity(0.25)).frame(width: 1, height: 9)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(Self.elapsed(since: start))
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(.black.opacity(0.38), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
    }

    private var actionButton: some View {
        Button(action: perform) {
            HStack(spacing: 8) {
                Image(systemName: actionIcon)
                    .font(.system(size: 12, weight: .bold))
                Text(actionTitle)
                if action == .play {
                    Text("⌘↩")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .opacity(0.55)
                        .padding(.leading, 2)
                }
            }
        }
        .buttonStyle(StageButtonStyle(prominent: action != .stop))
        .help(actionTitle + (action == .play ? " (⌘↩)" : ""))
    }

    private static func elapsed(since start: Date) -> String {
        let seconds = max(0, Int(Date().timeIntervalSince(start)))
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    // MARK: - Rail

    private var rail: some View {
        HStack(spacing: 0) {
            RailCell(label: "Patches", value: patchValue, dot: patchState.color) { route = .patches }
            railDivider
            RailCell(label: "Graphics", value: graphicsValue, dot: graphicsState.color) { openSettings() }
            railDivider
            RailCell(label: "Steam", value: steamValue, dot: steamDot) { route = .account }
            Spacer(minLength: 8)
            Button("Setup…") { openSettings() }
                .buttonStyle(LinkButtonStyle())
        }
        .frame(height: 64)
        .padding(.horizontal, 24)
        .overlay(alignment: .top) { Rule() }
    }

    private var railDivider: some View {
        Rectangle().fill(Ink.line).frame(width: 1, height: 26)
    }

    private struct RailCell: View {
        let label: String
        let value: String
        let dot: Color
        let action: () -> Void
        @Local private var hover = false

        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.15)
                        .foregroundStyle(Ink.text3)
                    HStack(spacing: 6) {
                        Circle().fill(dot).frame(width: 6, height: 6)
                        Text(value)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Ink.text)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minWidth: 168, alignment: .leading)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(hover ? Color.white.opacity(0.035) : .clear)
                )
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 }
        }
    }

    // MARK: - Notices

    private var hasNotice: Bool {
        model.errorText != nil || model.installReport != nil || model.restoreReport != nil
    }

    @ViewBuilder
    private var notices: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error = model.errorText {
                InlineNotice(kind: .error, text: error,
                             actionTitle: "Dismiss") { model.errorText = nil }
            }
            if let report = model.installReport {
                InlineNotice(kind: .info,
                             text: "Installed " + String(report.installed.count) + " files into " + (model.selectedBottle?.name ?? "the bottle") + ".",
                             actionTitle: "Review") { route = .patches }
            }
            if let report = model.restoreReport {
                InlineNotice(kind: .info,
                             text: "Restored " + String(report.restored.count) + " original files.",
                             actionTitle: "Review") { route = .patches }
            }
        }
    }
}

// MARK: - Convenience

extension Settings.Backend {
    var d3dLabel: String {
        switch self {
        case .d3dmetal: return "D3DMetal"
        case .wined3d: return "WineD3D"
        }
    }
}