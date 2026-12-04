import SwiftUI
import AppKit

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

// MARK: - Palette

/// One ink base, one horizon accent, quiet status colours. Everything
/// else is a text or line opacity on top of these.
enum Ink {
    static let base = Color(hex: 0x0A0C10)
    static let raised = Color(hex: 0x12151B)
    static let sunken = Color(hex: 0x07080B)

    static let text = Color(hex: 0xF3F4F6)
    static let text2 = Color(hex: 0x9AA1AD)
    static let text3 = Color(hex: 0x676E7A)

    static let line = Color.white.opacity(0.065)
    static let lineStrong = Color.white.opacity(0.11)

    /// Horizon orange, the single action colour.
    static let accent = Color(hex: 0xFF5A1F)
    static let accentPressed = Color(hex: 0xE84A12)
    static let accentInk = Color(hex: 0x190A03)

    static let green = Color(hex: 0x44BE83)
    static let amber = Color(hex: 0xDDA43F)
    static let red = Color(hex: 0xE25757)

    static var horizon: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFF7A18), Color(hex: 0xF0276B)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

// MARK: - Type

enum InkType {
    /// Condensed italic, used only for the game title and the session clock.
    static func display(_ size: CGFloat) -> Font {
        .custom("AvenirNextCondensed-HeavyItalic", size: size)
    }

    static let title = Font.system(size: 19, weight: .semibold)
    static let heading = Font.system(size: 14, weight: .semibold)
    static let body = Font.system(size: 13)
    static let secondary = Font.system(size: 12)
    static let caption = Font.system(size: 11)
    static let mono = Font.system(size: 11.5, design: .monospaced)
    static let button = Font.system(size: 12.5, weight: .semibold)
}

// MARK: - Status

extension Check.State {
    var color: Color {
        switch self {
        case .ok: return Ink.green
        case .warn: return Ink.amber
        case .fail: return Ink.red
        }
    }

    var label: String {
        switch self {
        case .ok: return "OK"
        case .warn: return "Check"
        case .fail: return "Action needed"
        }
    }
}

struct StatusDot: View {
    let state: Check.State
    var size: CGFloat = 6

    var color: Color { state.color }

    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
    }
}

struct StatusLabel: View {
    let text: String
    let state: Check.State

    var color: Color { state.color }

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(state: state, size: 6)
            Text(text).font(InkType.caption.weight(.medium)).foregroundStyle(color)
        }
    }
}

// MARK: - Text bits

struct Mono: View {
    let text: String
    var color: Color = Ink.text3

    var body: some View {
        Text(text)
            .font(InkType.mono)
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: AnyView? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(InkType.caption.weight(.medium))
                .foregroundStyle(Ink.text3)
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

struct Rule: View {
    var body: some View {
        Rectangle().fill(Ink.line).frame(height: 1)
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 34
    var width: CGFloat? = nil
    var tint: Color = .white
    var ink: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        PrimaryBody(configuration: configuration, height: height, width: width, tint: tint, ink: ink)
    }

    private struct PrimaryBody: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        let width: CGFloat?
        let tint: Color
        let ink: Color
        @Local private var hover = false

        var body: some View {
            configuration.label
                .font(InkType.button)
                .foregroundStyle(ink)
                .padding(.horizontal, 16)
                .frame(width: width, height: height)
                .background(configuration.isPressed ? tint.opacity(0.82) : tint,
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .brightness(hover ? 0.05 : 0)
                .opacity(configuration.isPressed ? 0.92 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 30
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        SecondaryBody(configuration: configuration, height: height, destructive: destructive)
    }

    private struct SecondaryBody: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        let destructive: Bool
        @Local private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(destructive ? Ink.red : Ink.text)
                .padding(.horizontal, 12)
                .frame(height: height)
                .background(Color.white.opacity(configuration.isPressed ? 0.10 : (hover ? 0.075 : 0.045)),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.white.opacity(hover ? 0.14 : 0.08), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
        }
    }
}

/// Text-only action that behaves like a link but keeps button semantics.
struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        LinkBody(configuration: configuration)
    }

    private struct LinkBody: View {
        let configuration: ButtonStyleConfiguration
        @Local private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hover ? Ink.text : Ink.text2)
                .opacity(configuration.isPressed ? 0.7 : 1)
                .contentShape(Rectangle())
                .onHover { hover = $0 }
        }
    }
}

// MARK: - Stage button

/// The single call to action that sits on the artwork. Prominent uses the
/// horizon orange; the stop state uses a dark translucent plate so it never
/// looks like the thing to press first.
struct StageButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        StageBody(configuration: configuration, prominent: prominent)
    }

    private struct StageBody: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Local private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(prominent ? Color.black : Color.white.opacity(0.94))
                .padding(.horizontal, 20)
                .frame(height: 44)
                .background {
                    if prominent {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(configuration.isPressed ? Color.white.opacity(0.82) : Color.white)
                            .brightness(hover ? 0.02 : 0)
                    } else {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(.black.opacity(configuration.isPressed ? 0.55 : (hover ? 0.45 : 0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(.white.opacity(hover ? 0.28 : 0.18), lineWidth: 1))
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .shadow(color: .black.opacity(prominent ? 0.28 : 0), radius: 10, y: 3)
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.12), value: hover)
        }
    }
}

// MARK: - Progress

struct ThinProgress: View {
    var value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(Ink.horizon)
                    .frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: 3)
    }
}

// MARK: - Window

/// Applies the Mac-side window setup that SwiftUI does not expose: a dark
/// chrome, a size the screens are laid out for, and no unintended zoom.
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.appearance = NSAppearance(named: .darkAqua)
            window.titlebarAppearsTransparent = false
            window.isMovableByWindowBackground = false
            window.minSize = NSSize(width: 980, height: 660)
            window.setFrameAutosaveName("MacintoFH4Main")
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

extension View {
    func windowSetup() -> some View {
        background(WindowConfigurator().frame(width: 0, height: 0))
    }
}