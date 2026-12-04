import SwiftUI
import AppKit

// MARK: - Routes

enum Route: String, CaseIterable, Identifiable, Hashable {
    case play, patches, account, diagnostics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .play: return "Play"
        case .patches: return "Patches"
        case .account: return "Account"
        case .diagnostics: return "Diagnostics"
        }
    }

    var icon: String {
        switch self {
        case .play: return "play.fill"
        case .patches: return "wrench.adjustable.fill"
        case .account: return "person.crop.circle"
        case .diagnostics: return "stethoscope"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .play: return "1"
        case .patches: return "2"
        case .account: return "3"
        case .diagnostics: return "4"
        }
    }
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Local private var route: Route = .play

    var body: some View {
        NavigationSplitView {
            Sidebar(route: $route)
                .navigationSplitViewColumnWidth(min: 198, ideal: 214, max: 250)
        } detail: {
            Group {
                switch route {
                case .play: PlayScreen(route: $route)
                case .patches: PatchesScreen()
                case .account: AccountScreen()
                case .diagnostics: DiagnosticsScreen()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(route.title)
            .id(route)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbarBackground(Ink.sunken, for: .windowToolbar)
        .frame(minWidth: 980, minHeight: 660)
        .background(Ink.base)
        .tint(Ink.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $model.confirmRestore) {
            RestoreSheet().environmentObject(model)
        }
        .onAppear { model.refresh() }
        .onChange(of: model.route) { _, newValue in
            guard let newValue else { return }
            withAnimation(.easeOut(duration: 0.18)) { route = newValue }
            model.route = nil
        }
        .windowSetup()
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @Binding var route: Route
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
            Text("LIBRARY")
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.3)
                .foregroundStyle(Ink.text3)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 7)
            VStack(spacing: 2) {
                ForEach(Route.allCases) { item in
                    SidebarRow(item: item, selected: route == item) {
                        route = item
                    }
                }
            }
            .padding(.horizontal, 8)
            Spacer(minLength: 16)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Ink.sunken)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.white.opacity(0.055))
                .frame(width: 1)
        }
    }

    private var brand: some View {
        HStack(spacing: 9) {
            LogoMark(size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text("MacintoFH4")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Ink.text)
                Text("FORZA HORIZON 4")
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(1.15)
                    .foregroundStyle(Ink.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 2)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rule()
                .padding(.horizontal, 14)

            Button {
                withAnimation(.easeOut(duration: 0.18)) { route = .diagnostics }
            } label: {
                HStack(spacing: 7) {
                    StatusDot(state: model.systemStatus.state, size: 6)
                    Text(model.systemStatus.text)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Ink.text2)
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Ink.text3)
                }
                .padding(.horizontal, 14)
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                openSettings()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 14)
                    Text("Settings")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer(minLength: 6)
                    Text("⌘,")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Ink.text3)
                }
                .foregroundStyle(Ink.text2)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
        .padding(.bottom, 10)
    }
}

private struct SidebarRow: View {
    let item: Route
    let selected: Bool
    let action: () -> Void
    @Local private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: item.icon)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 17)
                    .foregroundStyle(selected ? Ink.accent : Ink.text3)
                Text(item.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Ink.text : Ink.text2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.065)
                          : (hovering ? Color.white.opacity(0.032) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Small shared pieces

struct InlineNotice: View {
    enum Kind { case info, warning, error }
    let kind: Kind
    let text: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    private var color: Color {
        switch kind {
        case .info: return Ink.text2
        case .warning: return Ink.amber
        case .error: return Ink.red
        }
    }

    private var symbol: String {
        switch kind {
        case .info: return "info.circle"
        case .warning: return "exclamationmark.triangle"
        case .error: return "xmark.octagon"
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
            Text(text)
                .font(InkType.secondary)
                .foregroundStyle(Ink.text2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(LinkButtonStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(color.opacity(0.16), lineWidth: 1))
    }
}

/// A key/value line used in the lower half of screens.
struct FactLine: View {
    let label: String
    let value: String
    var mono = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(InkType.secondary)
                .foregroundStyle(Ink.text3)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .font(mono ? InkType.mono : InkType.body)
                .foregroundStyle(Ink.text2)
                .textSelection(.enabled)
                .lineLimit(2)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }
}