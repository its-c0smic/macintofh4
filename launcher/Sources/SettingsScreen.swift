import SwiftUI
import AppKit

struct SettingsScreen: View {
    @EnvironmentObject var model: AppModel
    @Local private var tab: Tab = .general

    private enum Tab: String, CaseIterable, Identifiable {
        case general = "General"
        case compatibility = "Compatibility"
        case advanced = "Advanced"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Rule()
            ScrollView(showsIndicators: false) {
                Group {
                    switch tab {
                    case .general: GeneralSettings(settings: model.settings)
                    case .compatibility: CompatibilitySettings(settings: model.settings)
                    case .advanced: AdvancedSettings(settings: model.settings)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 24)
            }
            .id(tab)

            footer
        }
        .frame(width: 580, height: 500)
        .background(Ink.base)
        .preferredColorScheme(.dark)
        .tint(Ink.accent)
    }

    private var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? Installer.version
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("MacintoFH4")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Ink.text3)
            Text(version)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(Ink.text3.opacity(0.7))
            Spacer(minLength: 8)
            if let engine = model.activeEngine?.name {
                Text(engine)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Ink.text3.opacity(0.7))
            }
        }
        .padding(.horizontal, 24)
        .frame(height: 30)
        .background(Ink.sunken)
        .overlay(alignment: .top) { Rule() }
    }

    private var tabBar: some View {
        HStack(spacing: 22) {
            ForEach(Tab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    VStack(spacing: 7) {
                        Text(item.rawValue)
                            .font(.system(size: 12.5, weight: tab == item ? .semibold : .regular))
                            .foregroundStyle(tab == item ? Ink.text : Ink.text3)
                        Rectangle()
                            .fill(tab == item ? Ink.accent : Color.clear)
                            .frame(height: 2)
                    }
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 9)
    }
}

// MARK: - Shared pieces

private struct SectionBox<Content: View>: View {
    let title: String
    let note: String?
    @ViewBuilder let content: Content

    init(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Ink.text3)
            Rule().padding(.top, 7)

            content

            if let note {
                Text(note)
                    .font(.system(size: 11))
                    .foregroundStyle(Ink.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
    }
}

private struct SettingRow<Control: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Ink.text)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Ink.text3)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 11)
    }
}

private struct CompactSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.12)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? Ink.accent : Ink.lineStrong)
                    .frame(width: 32, height: 18)
                Circle()
                    .fill(isOn ? Color.black : Ink.text2)
                    .frame(width: 14, height: 14)
                    .padding(.horizontal, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

private struct MenuLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Ink.text)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(Ink.text3)
        }
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(Ink.sunken, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
            .strokeBorder(Ink.lineStrong, lineWidth: 1))
    }
}

private struct FixToggleRow: View {
    let title: String
    let detail: String
    let variable: String
    @Binding var value: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Ink.text)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(Ink.text3)
                    .fixedSize(horizontal: false, vertical: true)
                Text(variable)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Ink.text3.opacity(0.8))
            }
            Spacer(minLength: 12)
            CompactSwitch(isOn: $value)
                .accessibilityLabel(title)
                .padding(.top, 1)
        }
        .padding(.vertical, 11)
    }
}

private struct PopoverRow: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.text)
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Ink.accent)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(hover ? Color.white.opacity(0.06) : Color.clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @ObservedObject var settings: Settings
    @EnvironmentObject var model: AppModel
    @Local private var showBottles = false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SectionBox("BOTTLE",
                       note: "The Windows prefix that holds Steam and Forza Horizon 4.") {
                SettingRow(title: model.selectedBottle?.name ?? "No bottle found",
                           detail: model.selectedBottle?.url.path ?? "Choose a bottle to continue") {
                    Button { showBottles.toggle() } label: {
                        MenuLabel(text: "Change")
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showBottles, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(model.bottles) { bottle in
                                PopoverRow(title: bottle.name,
                                           selected: model.selection == bottle.id) {
                                    model.selection = bottle.id
                                    model.updateState()
                                    showBottles = false
                                }
                            }
                            Rule().padding(.vertical, 4)
                            Button {
                                showBottles = false
                                model.chooseBottle()
                            } label: {
                                Text("Choose Another Bottle…")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Ink.accent)
                                    .padding(.horizontal, 8)
                                    .frame(height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(6)
                        .frame(width: 250)
                        .presentationBackground(Ink.raised)
                    }
                }
            }

            SectionBox("LAUNCH",
                       note: "How long to wait after Steam starts before the game opens. Twenty seconds is a safe default.") {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Delay before the game")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Ink.text)
                        Text("Steam needs a moment to finish signing in.")
                            .font(.system(size: 11))
                            .foregroundStyle(Ink.text3)
                    }
                    Spacer(minLength: 12)
                    Text(String(Int(settings.launchDelay)) + " s")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Ink.text2)
                        .monospacedDigit()
                    Slider(value: $settings.launchDelay, in: 0...60, step: 5)
                        .frame(width: 150)
                        .tint(Ink.accent)
                }
                .padding(.vertical, 11)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Compatibility

private struct CompatibilitySettings: View {
    @ObservedObject var settings: Settings
    @EnvironmentObject var model: AppModel
    @Local private var showBackends = false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SectionBox("RENDERER",
                       note: "D3DMetal needs the GPTK 4 runtime and apd12.dll in the bottle. WineD3D is slower but needs nothing extra.") {
                SettingRow(title: "Graphics backend",
                           detail: settings.backend == .d3dmetal ? "The supported path on Apple Silicon" : "Fallback for machines without GPTK") {
                    Button { showBackends.toggle() } label: {
                        MenuLabel(text: settings.backend == .d3dmetal ? "D3DMetal" : "WineD3D")
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showBackends, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 0) {
                            PopoverRow(title: "D3DMetal · GPTK 4",
                                       selected: settings.backend == .d3dmetal) {
                                settings.backend = .d3dmetal
                                showBackends = false
                            }
                            PopoverRow(title: "WineD3D",
                                       selected: settings.backend == .wined3d) {
                                settings.backend = .wined3d
                                showBackends = false
                            }
                        }
                        .padding(6)
                        .frame(width: 230)
                        .presentationBackground(Ink.raised)
                    }
                }
            }

            SectionBox("COMPATIBILITY FIXES",
                       note: "Passed to the bottle as HB_* environment variables. Leave them on unless a specific file needs the original behaviour.") {
                FixToggleRow(title: "Explicit input offsets",
                             detail: "Passes controller and keyboard offsets through d3d12 instead of relying on the shim's guess.",
                             variable: "HB_TSSHIM_EXPLICIT_INPUT_OFFSETS",
                             value: $settings.fixStride)
                Rule()
                FixToggleRow(title: "World entry",
                             detail: "Works around the entry point that crashes when the festival world loads.",
                             variable: "HB_TSSHIM_FIX_WORLD_ENTRY",
                             value: $settings.fixWorldEntry)
                Rule()
                FixToggleRow(title: "Aligned heap",
                             detail: "Keeps ALIGNED_HEAP allocations in the layout d3d12 expects.",
                             variable: "HB_TSSHIM_FIX_ALIGNED_HEAP",
                             value: $settings.fixHeap)
                Rule()
                FixToggleRow(title: "Drift Zone",
                             detail: "Avoids the shim's shortcut in Drift Zone events.",
                             variable: "HB_TSSHIM_FIX_DRIFT_ZONE",
                             value: $settings.fixDrift)
            }

            Button("Reset to Defaults") { settings.reset() }
                .buttonStyle(LinkButtonStyle())
                .disabled(model.busy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Advanced

private struct AdvancedSettings: View {
    @ObservedObject var settings: Settings
    @EnvironmentObject var model: AppModel

    private var version: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? Installer.version
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SectionBox("LOCATIONS",
                       note: "Paths are resolved from the installed CrossOver and the selected bottle.") {
                locationRow("Engine", model.installer?.engineDir)
                Rule()
                locationRow("Bottle", model.selectedBottle?.url)
                Rule()
                locationRow("Patches", model.installer?.patches)
            }

            SectionBox("ABOUT") {
                SettingRow(title: "Version", detail: nil) {
                    Text(version)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Ink.text2)
                        .textSelection(.enabled)
                }
                Rule()
                SettingRow(title: "Engine", detail: nil) {
                    Text(model.activeEngine?.name ?? "Not found")
                        .font(.system(size: 11.5))
                        .foregroundStyle(model.activeEngine == nil ? Ink.text3 : Ink.text2)
                }
                Rule()
                HStack {
                    Button("Install manual") {
                        if let url = URL(string: "https://github.com/its-c0smic/macintofh4/blob/main/docs/install-manual.md") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(LinkButtonStyle())
                    Spacer()
                }
                .padding(.vertical, 11)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func locationRow(_ label: String, _ url: URL?) -> some View {
        SettingRow(title: label, detail: url?.path ?? "Not found") {
            if let url {
                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    .buttonStyle(LinkButtonStyle())
            }
        }
    }
}
