import SwiftUI
import AppKit

// MARK: - Page scaffolding

struct PageHeader: View {
    let tab: Tab
    var actions: AnyView? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tab.title)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(tab.kicker)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.faint)
            }
            Spacer(minLength: 12)
            if let actions { actions }
        }
        .padding(.horizontal, 30)
        .padding(.top, 24)
        .padding(.bottom, 18)
    }
}

struct StateText: View {
    let state: Check.State
    var compact = false

    var label: String {
        switch state {
        case .ok: return "OK"
        case .warn: return compact ? "Check" : "Needs a look"
        case .fail: return "Action needed"
        }
    }

    var color: Color {
        switch state {
        case .ok: return Theme.green
        case .warn: return Theme.gold
        case .fail: return Theme.red
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            StateDot(state: state)
            Text(label).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(color)
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @Binding var tab: Tab

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(tab: .home, actions: AnyView(HStack(spacing: 7) {
                Button("Reveal bottle") { model.openBottleFolder() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(model.selectedBottle == nil)
                Button("Refresh") { model.refresh() }
                    .buttonStyle(GhostButtonStyle())
            }))

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    HeroCard(tab: $tab)
                    ReadinessStrip()
                    if !model.ready {
                        FirstRun(tab: $tab)
                    } else {
                        LaunchSummary()
                    }
                    ActivityPanel(log: model.log, model: model)
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 26)
            }
        }
    }
}

struct HeroChip: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 8.5, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(Theme.text.opacity(0.9))
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(Color.black.opacity(0.38), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

/// Shown once the bottle is patched and the provider is present: what the
/// launcher does when Play is pressed, so the screen is not a void.
private struct LaunchSummary: View {
    @EnvironmentObject var model: AppModel

    private var steps: [(String, String)] {
        var rows: [(String, String)] = []
        rows.append(("Steam", "Opens Steam inside " + (model.selectedBottle?.name ?? "the bottle") + "."))
        rows.append(("Wait", String(Int(model.settings.launchDelay)) + " seconds for Steam to settle."))
        rows.append(("Game", "Starts Forza Horizon 4 from the bottle."))
        if !model.auth.signedIn {
            rows.append(("Ownership", "Steam checks the account when the game starts."))
        }
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "When you press Play")
            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text(step.0)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .frame(width: 74, alignment: .leading)
                        Text(step.1)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 9)
                    if index < steps.count - 1 { Hairline() }
                }
            }
            .padding(.horizontal, 16)
            .background(Theme.surface.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
        }
    }
}

struct HeroCard: View {
    @EnvironmentObject var model: AppModel
    @Binding var tab: Tab

    private var patched: Int { model.statuses.filter { $0.state == .patched }.count }

    private var statusLine: String {
        if model.runner.isBusy { return model.runner.stage.title }
        if model.busy { return model.progressLabel }
        if model.engine == nil { return "No Wine engine found. Install CrossOver 26.3." }
        if model.selectedBottle == nil { return "No bottle with a Windows prefix was found" }
        if !model.installed { return String(patched) + " of 4 compatibility files installed" }
        if model.providerMissing { return "D3DMetal provider (apd12.dll) is missing from this bottle" }
        if !model.auth.signedIn { return "Patches are in place. Sign in with Steam before launch." }
        switch model.auth.ownership {
        case .owned:
            break
        case .notListed:
            return "Signed in. Steam did not list Forza Horizon 4 in this account and checks it at launch."
        case .privateProfile:
            return "Signed in. Your Steam game list is private, so Steam checks ownership at launch."
        case .unavailable:
            return "Signed in. Steam checks ownership when the game starts."
        }
        return "Patched, verified and ready on " + (model.selectedBottle?.name ?? "this bottle")
    }

    private var cta: (title: String, enabled: Bool, action: () -> Void) {
        if model.busy { return (model.progressLabel, false, {}) }
        if model.engine == nil {
            return ("Install CrossOver", true, {
                NSWorkspace.shared.open(URL(string: "https://www.codeweavers.com/crossover")!)
            })
        }
        if model.selectedBottle == nil {
            return ("Choose a bottle", true, { model.chooseBottle() })
        }
        if !model.installed {
            return ("Install patches", true, { model.installPatches() })
        }
        if model.providerMissing {
            return ("Check graphics", true, { tab = .diagnostics })
        }
        if !model.auth.signedIn {
            return ("Sign in to Steam", true, { tab = .account })
        }
        return ("Play", true, { model.play() })
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            HeroBanner(height: 300)

            VStack {
                HStack(spacing: 6) {
                    Spacer()
                    HeroChip(icon: "bolt.horizontal.fill", text: model.settings.backend == .d3dmetal ? "D3DMetal" : "WineD3D")
                    if let bottle = model.selectedBottle {
                        HeroChip(icon: "shippingbox", text: bottle.name)
                    }
                }
                Spacer()
            }
            .padding(16)

            LinearGradient(stops: [
                .init(color: .clear, location: 0.35),
                .init(color: Theme.bg.opacity(0.55), location: 0.72),
                .init(color: Theme.bg.opacity(0.94), location: 1)
            ], startPoint: .top, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 5) {
                Text("Forza Horizon 4")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 2)
                HStack(spacing: 7) {
                    StateDot(state: model.ready ? .ok : .warn, size: 5)
                    Text(statusLine)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text.opacity(0.8))
                        .lineLimit(1)
                }
            }
            .padding(20)
            .allowsHitTesting(false)

            HStack(alignment: .bottom) {
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Button(action: cta.action) {
                        HStack(spacing: 8) {
                            PlayGlyph()
                            Text(cta.title)
                        }
                    }
                    .buttonStyle(DriveButtonStyle(height: 42))
                    .disabled(!cta.enabled)
                    .opacity(cta.enabled ? 1 : 0.5)
                    .keyboardShortcut(.return, modifiers: .command)

                    if cta.title == "Play" && model.ready {
                        Text("⌘↩ to play")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.text.opacity(0.6))
                    }
                }
            }
            .padding(20)

            if model.busy {
                VStack {
                    Spacer()
                    ProgressBar(value: model.progressValue)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1))
    }
}

struct PlayGlyph: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.bg)
    }
}

struct ProgressBar: View {
    var value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: max(6, geo.size.width * CGFloat(min(max(value, 0), 1))))
                    .animation(.easeOut(duration: 0.3), value: value)
            }
        }
        .frame(height: 3)
    }
}

struct ReadinessStrip: View {
    @EnvironmentObject var model: AppModel

    private var patched: Int { model.statuses.filter { $0.state == .patched }.count }

    var body: some View {
        HStack(spacing: 0) {
            cell(label: "Patches",
                 value: model.statuses.isEmpty ? "—" : String(patched) + " / 4",
                 state: model.installed ? .ok : (patched > 0 ? .warn : .fail))
            separator
            cell(label: "Bottle",
                 value: model.selectedBottle?.name ?? "None",
                 state: model.selectedBottle == nil ? .fail : .ok)
            separator
            cell(label: "Graphics",
                 value: model.settings.backend == .d3dmetal ? "D3DMetal" : "WineD3D",
                 state: (model.providerMissing || model.engine == nil) ? .warn : .ok)
            separator
            cell(label: "Steam",
                 value: steamValue,
                 state: steamState)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Hairline() }
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var separator: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 30)
    }

    private var steamValue: String {
        guard model.auth.signedIn else { return "Signed out" }
        switch model.auth.ownership {
        case .owned: return "Owned"
        case .notListed: return "Not listed"
        case .privateProfile: return "Private list"
        case .unavailable: return "Checked at launch"
        }
    }

    private var steamState: Check.State {
        guard model.auth.signedIn else { return .warn }
        return model.auth.ownership == .owned ? .ok : .warn
    }

    private func cell(label: String, value: String, state: Check.State) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(text: label)
            HStack(spacing: 7) {
                StateDot(state: state, size: 5)
                Text(value)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
    }
}

struct FirstRun: View {
    @EnvironmentObject var model: AppModel
    @Binding var tab: Tab

    private var steps: [(String, String, Bool, String?, (() -> Void)?)] {
        [
            ("Engine",
             model.engine == nil ? "No Wine engine found. Install CrossOver 26.3, then reopen this launcher." : (model.engine?.name ?? "Engine") + " is available.",
             model.engine != nil,
             model.engine == nil ? "Download" : nil,
             model.engine == nil ? { NSWorkspace.shared.open(URL(string: "https://www.codeweavers.com/crossover")!) } : nil),
            ("Bottle",
             model.selectedBottle == nil ? "Pick the bottle that holds Steam and Forza Horizon 4." : model.selectedBottle!.name + " is selected.",
             model.selectedBottle != nil,
             model.selectedBottle == nil ? "Choose" : nil,
             model.selectedBottle == nil ? { model.chooseBottle() } : nil),
            ("Patches",
             model.installed ? "All four files are patched." : "Copies the patched kernelbase.dll and d3d12.dll into the engine and this bottle.",
             model.installed,
             model.installed ? nil : "Install",
             model.installed ? nil : { model.installPatches() }),
            ("Steam sign-in",
             steamStepDetail,
             model.auth.signedIn,
             model.auth.signedIn ? nil : "Open account",
             model.auth.signedIn ? nil : { tab = .account })
        ]
    }

    private var done: Int { steps.filter { $0.2 }.count }

    private var steamStepDetail: String {
        guard model.auth.signedIn else {
            return "Sign in so the launcher can confirm you own the game."
        }
        switch model.auth.ownership {
        case .owned:
            return "Forza Horizon 4 is in this account."
        case .notListed:
            return "Signed in. Steam did not list the game here and checks it when the game starts."
        case .privateProfile:
            return "Signed in. Your game list is private, so Steam checks ownership at launch."
        case .unavailable:
            return "Signed in. Steam checks ownership when the game starts."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                SectionLabel(text: "First run")
                Spacer()
                Text(String(done) + " of 4 done")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(done == 4 ? Theme.green : Theme.faint)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.06)).frame(width: 56, height: 3)
                    Capsule().fill(Theme.purple).frame(width: 56 * CGFloat(done) / 4, height: 3)
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 13) {
                        ZStack {
                            Circle()
                                .fill(step.2 ? Theme.purple : Theme.surface)
                                .frame(width: 21, height: 21)
                                .overlay(Circle().strokeBorder(step.2 ? Color.clear : Theme.stroke, lineWidth: 1))
                            if step.2 {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(Theme.bg)
                            } else {
                                Text(String(index + 1))
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Theme.faint)
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(step.0)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(step.2 ? Theme.text.opacity(0.75) : Theme.text)
                            Text(step.1)
                                .font(.system(size: 11.5))
                                .foregroundStyle(step.2 ? Theme.faint : Theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 10)
                        if let title = step.3, let action = step.4 {
                            Button(title, action: action)
                                .buttonStyle(QuietButtonStyle(height: 26))
                                .disabled(model.selectedBottle == nil && title == "Install")
                        } else if step.2 {
                            StateText(state: .ok)
                        }
                    }
                    .padding(.vertical, 10)
                    if index < steps.count - 1 { Hairline().padding(.leading, 34) }
                }
            }
            .background(alignment: .topLeading) {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 1)
                    .padding(.leading, 10)
                    .padding(.vertical, 21)
            }
            .padding(.horizontal, 14)
            .background(Theme.surface.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .padding(.top, 2)
    }
}

// MARK: - Activity

struct ActivityPanel: View {
    @ObservedObject var log: LogStore
    @ObservedObject var model: AppModel

    private var recent: [String] { Array(log.lines.suffix(6)) }

    private func color(for line: String) -> Color {
        if line.contains("failed") || line.contains("error") || line.contains("Could not") { return Theme.red }
        if line.contains("install") || line.contains("Restored") || line.contains("patched") { return Theme.cyan }
        return Theme.secondary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                SectionLabel(text: "Activity")
                Spacer()
                Button("Copy report") { model.copyReport() }.buttonStyle(LinkButtonStyle())
                Text("·").foregroundStyle(Theme.faint)
                Button("Clear") { log.clear() }.buttonStyle(LinkButtonStyle())
            }

            VStack(alignment: .leading, spacing: 4) {
                if recent.isEmpty {
                    Text("No activity yet.")
                        .font(Theme.mono)
                        .foregroundStyle(Theme.faint)
                } else {
                    ForEach(Array(recent.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(Theme.mono)
                            .foregroundStyle(color(for: line))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.bg.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
        }
    }
}

// MARK: - Account

struct AccountView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(tab: .account, actions: AnyView(HStack(spacing: 7) {
                if model.auth.signedIn {
                    Button("Sign out") { model.auth.signOut() }.buttonStyle(GhostButtonStyle())
                }
            }))

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 22) {
                        SignInColumn()
                        OwnershipColumn()
                    }
                    DataHandlingRow()
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 26)
            }
        }
    }
}

/// What the launcher sends and stores, stated plainly so the empty
/// lower half of the Account screen carries facts instead of space.
private struct DataHandlingRow: View {
    private let facts: [(String, String)] = [
        ("Steam password", "Never requested. Sign-in happens on Steam's own page in your browser."),
        ("API key", "Kept in memory for this session. Never written to disk or to the log."),
        ("Game list", "Read once to confirm app 1293830, then discarded."),
        ("Network calls", "Steam sign-in and the ownership check. Nothing else.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Your data")
            HStack(alignment: .top, spacing: 26) {
                ForEach(facts, id: \.0) { fact in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(fact.0)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text(fact.1)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(18)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

private struct SignInColumn: View {
    @EnvironmentObject var model: AppModel

    @ViewBuilder
    private func waiting(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                ProgressView().controlSize(.small).tint(Theme.cyan)
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text)
            }
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Cancel") { model.auth.signOut() }.buttonStyle(QuietButtonStyle(height: 28))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionLabel(text: "Steam")
            Text("Sign in to confirm ownership")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text("The launcher opens Steam in your browser, waits for the callback and reads your game list. It talks to Steam and nothing else. Your API key stays on this Mac.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420, alignment: .leading)

            switch model.auth.phase {
            case .idle:
                Button {
                    model.auth.signIn(apiKey: model.auth.apiKey)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "person.badge.key")
                        Text("Sign in with Steam")
                    }
                }
                .buttonStyle(DriveButtonStyle(height: 40))

                if !model.auth.hint.isEmpty {
                    Text(model.auth.hint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.gold)
                        .fixedSize(horizontal: false, vertical: true)
                }

            case .waiting:
                waiting("Waiting for Steam", "Finish signing in in your browser. This window updates by itself.")

            case .verifying:
                waiting("Verifying with Steam", "Checking the OpenID response and your library.")

            case .signedIn:
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Theme.green)
                    Text("Steam account connected")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                }
                Text("Signed in as " + (model.auth.playerName.isEmpty ? model.auth.steamID : model.auth.playerName) + ".")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                Button("Check ownership again") { model.auth.refreshOwnership() }
                    .buttonStyle(QuietButtonStyle(height: 28))

            case .failed(let message):
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.gold)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.gold)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Try again") {
                    model.auth.signIn(apiKey: model.auth.apiKey)
                }
                .buttonStyle(QuietButtonStyle(height: 30))
            }

            Hairline().padding(.top, 2)

            HStack(spacing: 20) {
                bullet("key.fill", "Steam OpenID only")
                bullet("lock.fill", "Key stays local")
                bullet("waveform.path.ecg", "No ownership bypass")
            }

            Hairline().padding(.top, 4)

            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "How it works")
                flowRow("1", "Your browser opens Steam's own sign-in page.")
                flowRow("2", "Steam redirects to a one-shot localhost listener.")
                flowRow("3", "The launcher verifies Steam's reply and reads your public game list, or uses the Web API when your profile is private.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bullet(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 9)).foregroundStyle(Theme.faint)
            Text(text).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
        }
    }

    private func flowRow(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(number)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.cyan)
                .frame(width: 16, height: 16)
                .background(Theme.cyan.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct OwnershipColumn: View {
    @EnvironmentObject var model: AppModel
    @Local private var showKey = false

    private var owns: Bool? { model.auth.ownsGame }

    private var statusLabel: String {
        guard model.auth.signedIn else { return "Sign-in required" }
        switch model.auth.ownership {
        case .owned: return "Forza Horizon 4 owned"
        case .notListed: return "Not in this account's game list"
        case .privateProfile: return "Game list is private"
        case .unavailable: return "Steam checks ownership at launch"
        }
    }

    private var statusColor: Color {
        guard model.auth.signedIn else { return Theme.faint }
        switch model.auth.ownership {
        case .owned: return Theme.green
        case .notListed: return Theme.gold
        case .privateProfile: return Theme.gold
        case .unavailable: return Theme.faint
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(text: "Ownership")

            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(Theme.purple.opacity(0.18))
                    Text(initials)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.purple)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(model.auth.playerName.isEmpty ? "Steam account" : model.auth.playerName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(model.auth.steamID.isEmpty ? "Not connected" : model.auth.steamID)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Theme.faint)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            HStack(spacing: 7) {
                Circle().fill(statusColor).frame(width: 6, height: 6)
                Text(statusLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.auth.ownership == .owned ? Theme.text : Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !model.auth.hint.isEmpty {
                Text(model.auth.hint)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.gold)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Hairline()

            Button {
                withAnimation(.easeOut(duration: 0.18)) { showKey.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showKey ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                    Text("Steam Web API key")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Text("optional").font(.system(size: 10)).foregroundStyle(Theme.faint)
                }
                .foregroundStyle(Theme.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showKey {
                Text("Only needed when your profile game details are private. Create one at steamcommunity.com/dev/apikey.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.faint)
                    .fixedSize(horizontal: false, vertical: true)
                TextFieldBox(placeholder: "Paste API key", text: Binding(
                    get: { model.auth.apiKey },
                    set: { model.auth.apiKey = $0 }), secure: true)
                HStack(spacing: 8) {
                    Button("Use key") { model.auth.applyAPIKey() }
                        .buttonStyle(QuietButtonStyle(height: 26, selected: true))
                    Button("Clear") { model.auth.apiKey = "" }
                        .buttonStyle(QuietButtonStyle(height: 26))
                }
            }
        }
        .padding(18)
        .frame(width: 306, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }

    private var initials: String {
        let name = model.auth.playerName
        let parts = name.split(separator: " ")
        if parts.count >= 2 { return String(parts[0].prefix(1) + parts[1].prefix(1)).uppercased() }
        if let first = name.first { return String(first).uppercased() }
        return "ST"
    }
}

// MARK: - Patches

struct PatchesView: View {
    @EnvironmentObject var model: AppModel

    private var patched: Int { model.statuses.filter { $0.state == .patched }.count }

    private var summary: String {
        if model.statuses.isEmpty { return "Select a bottle to see its compatibility files." }
        if model.installed { return "All four files are patched and verified." }
        if patched == 0 { return "Original files in place. Nothing has been modified." }
        return String(patched) + " of 4 files patched. The rest are original or changed."
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(tab: .patches, actions: AnyView(HStack(spacing: 7) {
                Button("Reveal engine") {
                    if let path = model.installer?.engineDir { NSWorkspace.shared.open(path) }
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(model.installer == nil)
                Button("Restore originals") { model.confirmRestore = true }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(!model.hasBackups || model.busy)
            }))

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(summary)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.text)
                            Text(model.selectedBottle.map { $0.name } ?? "No bottle selected")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.faint)
                        }
                        Spacer()
                        Button(model.installed ? "Reinstall" : "Install patches") { model.installPatches() }
                            .buttonStyle(DriveButtonStyle(height: 34, compact: true))
                            .disabled(model.busy || model.installer == nil || model.selectedBottle == nil)
                    }

                    if model.busy || model.phase == .done {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(model.progressLabel.isEmpty ? "Working" : model.progressLabel)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Theme.secondary)
                                Spacer()
                                if model.phase == .done {
                                    Text("Finished").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.green)
                                }
                            }
                            ProgressBar(value: model.progressValue)
                        }
                        .padding(.vertical, 3)
                    }

                    if let error = model.errorText {
                        Banner(tone: .error, title: "Operation failed", lines: [error]) {
                            model.errorText = nil
                        }
                    }

                    if let report = model.installReport {
                        let lines = report.installed.map { "Installed " + $0 }
                            + report.skipped.map { "Already patched: " + $0 }
                            + report.warnings
                        Banner(tone: report.warnings.isEmpty ? .success : .warning,
                               title: report.warnings.isEmpty ? "Patches installed" : "Installed with notes",
                               lines: lines, onClose: { model.installReport = nil })
                    }

                    if let report = model.restoreReport {
                        let lines = report.restored.map { "Restored " + $0 }
                            + (report.environmentReverted ? ["Environment entries removed"] : [])
                        Banner(tone: .success, title: "Originals restored", lines: lines) {
                            model.restoreReport = nil
                        }
                    }

                    SectionLabel(text: "Compatibility files")
                        .padding(.top, 4)

                    if model.statuses.isEmpty {
                        Text("Choose a bottle in Setup to inspect its files.")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.faint)
                            .padding(.vertical, 18)
                    } else {
                        ForEach(["engine", "bottle"], id: \.self) { location in
                            let rows = model.statuses.filter { $0.location == location }
                            if !rows.isEmpty {
                                HStack(spacing: 8) {
                                    SectionLabel(text: location == "engine" ? "Engine files" : "Bottle files")
                                    Spacer()
                                    Text(location == "engine" ? "Wine engine" : (model.selectedBottle?.name ?? "Bottle"))
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(Theme.faint)
                                }
                                .padding(.top, 8)
                                VStack(spacing: 0) {
                                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, status in
                                        PatchRow(status: status)
                                        if index < rows.count - 1 { Hairline() }
                                    }
                                }
                            }
                        }
                    }

                    SectionLabel(text: "What this changes")
                        .padding(.top, 6)

                    VStack(spacing: 0) {
                        ForEach(Array(Patch.allCases.enumerated()), id: \.element) { index, patch in
                            HStack(alignment: .top, spacing: 12) {
                                Text(patch.rawValue)
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Theme.cyan)
                                    .frame(width: 92, alignment: .leading)
                                Text(patch.summary)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            if index < Patch.allCases.count - 1 { Hairline() }
                        }
                    }

                    HStack(spacing: 6) {
                        Text("Backups are stored next to each file as")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.faint)
                        Text("*.bak_macintofh4")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Theme.secondary)
                        Text("and removed only after a verified restore.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.faint)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 26)
            }
        }
    }
}

private struct PatchRow: View {
    let status: PatchStatus

    private var color: Color {
        switch status.state {
        case .patched: return Theme.green
        case .original: return Theme.secondary
        case .missing: return Theme.red
        case .modified: return Theme.gold
        }
    }

    private var folder: String {
        if status.location == "engine" { return "lib/wine/x86_64-windows" }
        return "drive_c/windows/system32"
    }

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(color).frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.patch.rawValue)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.text)
                Text(folder)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Theme.faint)
            }
            Spacer(minLength: 8)
            Text(status.sha.map { String($0.prefix(10)) } ?? "missing")
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(Theme.faint)
                .frame(width: 74, alignment: .trailing)
            Tag(text: status.state.label, color: color)
                .frame(width: 68, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }
}

struct Banner: View {
    enum Tone { case success, warning, error }

    let tone: Tone
    let title: String
    let lines: [String]
    var onClose: (() -> Void)? = nil

    private var color: Color {
        switch tone {
        case .success: return Theme.green
        case .warning: return Theme.gold
        case .error: return Theme.red
        }
    }

    private var icon: String {
        switch tone {
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.text)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.faint)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 1))
    }
}


// MARK: - Diagnostics

struct DiagnosticsView: View {
    @EnvironmentObject var model: AppModel

    private var failures: Int { model.checks.filter { $0.state == .fail }.count }
    private var warnings: Int { model.checks.filter { $0.state == .warn }.count }

    private var headline: String {
        if failures > 0 { return String(failures) + " check" + (failures == 1 ? "" : "s") + " need attention" }
        if warnings > 0 { return String(warnings) + " item" + (warnings == 1 ? "" : "s") + " worth checking" }
        return "Everything checks out"
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(tab: .diagnostics, actions: AnyView(HStack(spacing: 7) {
                Button("Copy report") { model.copyReport() }.buttonStyle(GhostButtonStyle())
                Button("Reveal bottle") { model.openBottleFolder() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(model.selectedBottle == nil)
            }))

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .center, spacing: 10) {
                        StateDot(state: model.worstState, size: 8)
                        Text(headline)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Button("Run again") { model.updateState() }
                            .buttonStyle(QuietButtonStyle(height: 28))
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(model.checks.enumerated()), id: \.element.id) { index, check in
                            HStack(alignment: .top, spacing: 12) {
                                StateDot(state: check.state)
                                    .padding(.top, 4)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(check.name)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(Theme.text)
                                    Text(check.detail)
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.faint)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 10)
                                StateText(state: check.state, compact: true)
                            }
                            .padding(.vertical, 11)
                            if index < model.checks.count - 1 { Hairline() }
                        }
                    }

                    SectionLabel(text: "Paths")
                        .padding(.top, 4)

                    VStack(spacing: 0) {
                        pathRow("Patches", model.installer?.patches.path ?? "not found")
                        Hairline()
                        pathRow("Engine", model.installer?.engineDir.path ?? "not found")
                        Hairline()
                        pathRow("Bottle", model.selectedBottle?.url.path ?? "none selected")
                    }

                    SectionLabel(text: "Known limits")
                        .padding(.top, 4)

                    VStack(alignment: .leading, spacing: 9) {
                        limit("Online play is not stable. Story, single-player races and the festival work best.")
                        limit("Some textures and shadows are still wrong under D3DMetal; this is a driver-level limit.")
                        limit("CrossOver 25 and Intel Macs are untested. CrossOver 26.3 with GPTK 4 is the supported setup.")
                        limit("The kernelbase.dll patch is version-specific. Check the checksum in the patch list after a Steam update.")
                    }

                    HStack(spacing: 6) {
                        Text("Full manual:")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.faint)
                        Button("docs/install-manual.md") {
                            NSWorkspace.shared.open(URL(string: "https://github.com/its-c0smic/macintofh4/blob/main/docs/install-manual.md")!)
                        }
                        .buttonStyle(LinkButtonStyle())
                    }
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 26)
            }
        }
    }

    private func pathRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.faint)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    private func limit(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(Theme.faint).frame(width: 3, height: 3).padding(.top, 6)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Options

struct DelaySlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...60

    var body: some View {
        GeometryReader { geo in
            let span = range.upperBound - range.lowerBound
            let fraction = min(max((value - range.lowerBound) / span, 0), 1)
            let knobX = max(0, min(geo.size.width - 14, CGFloat(fraction) * geo.size.width - 7))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.09))
                    .frame(height: 4)
                Capsule()
                    .fill(Theme.purple)
                    .frame(width: max(6, CGFloat(fraction) * geo.size.width), height: 4)
                Circle()
                    .fill(Theme.text)
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .offset(x: knobX)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                let raw = Double(min(max(gesture.location.x / geo.size.width, 0), 1)) * span + range.lowerBound
                value = (raw / 5).rounded() * 5
            })
        }
        .frame(height: 20)
    }
}

struct OptionsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var bundleVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? Installer.version
    }

    /// CrossOver records the launch environment in cxbottle.conf. Other
    /// engines have no such file and take the variables from the launcher.
    private var supportsEnvFile: Bool {
        guard let bottle = model.selectedBottle else { return false }
        return FileManager.default.fileExists(atPath: bottle.url.appendingPathComponent("cxbottle.conf").path)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Setup")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("v" + bundleVersion)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.faint)
            }
            .padding(.bottom, 18)

            ScrollView(showsIndicators: true) {
                VStack(alignment: .leading, spacing: 15) {
                    group("Bottle") {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Windows bottle")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text("The prefix that contains Steam and Forza Horizon 4.")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.faint)
                            }
                            Spacer()
                            if model.bottles.isEmpty {
                                Text("No bottles found")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.faint)
                                    .frame(width: 150, alignment: .trailing)
                            } else {
                                Picker("", selection: Binding(
                                    get: { model.selection },
                                    set: { value in
                                        model.selection = value
                                        model.updateState()
                                    })) {
                                    ForEach(model.bottles) { bottle in
                                        Text(bottle.name).tag(bottle.id)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 170)
                            }
                            Button("Choose…") { model.chooseBottle() }
                                .buttonStyle(QuietButtonStyle(height: 26))
                        }
                    }

                    group("Engine") {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(model.activeEngine?.name ?? "Not found")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text(model.activeEngine?.root.path ?? "Install CrossOver 26.3.")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(Theme.faint)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            if let engine = model.activeEngine {
                                Tag(text: engine.kind.label, color: Theme.cyan)
                            }
                            Button("Rescan") {
                                model.refresh()
                            }
                            .buttonStyle(QuietButtonStyle(height: 26))
                        }
                    }

                    group("Graphics") {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Renderer")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text("D3DMetal needs GPTK 4 and apd12.dll in the bottle.")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.faint)
                            }
                            Spacer()
                            HStack(spacing: 3) {
                                ForEach(Settings.Backend.allCases) { backend in
                                    Button(backend == .d3dmetal ? "D3DMetal" : "WineD3D") {
                                        settings.backend = backend
                                    }
                                    .buttonStyle(QuietButtonStyle(height: 25, selected: settings.backend == backend))
                                }
                            }
                            .padding(3)
                            .background(Theme.bg.opacity(0.5), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
                        }
                    }

                    group("Launch") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Wait before the game starts")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Text(String(Int(settings.launchDelay)) + "s")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Theme.cyan)
                            }
                            DelaySlider(value: $settings.launchDelay)
                            Text("Steam needs a few seconds before the game can reach it.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.faint)
                        }
                    }

                    group("Compatibility") {
                        toggleRow("Explicit input offsets", "HB_TSSHIM_EXPLICIT_INPUT_OFFSETS", $settings.fixStride)
                        Hairline()
                        toggleRow("World entry fix", "HB_TSSHIM_FIX_WORLD_ENTRY", $settings.fixWorldEntry)
                        Hairline()
                        toggleRow("Aligned heap fix", "HB_TSSHIM_FIX_ALIGNED_HEAP", $settings.fixHeap)
                        Hairline()
                        toggleRow("Drift zone fix", "HB_TSSHIM_FIX_DRIFT_ZONE", $settings.fixDrift)
                        Hairline()
                        HStack(alignment: .top) {
                            Text(supportsEnvFile
                                 ? "Writes the variables to cxbottle.conf and reinstalls the proxy settings."
                                 : "This engine has no cxbottle.conf. The launcher passes the variables to the game at launch.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.faint)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button("Apply environment") { model.applyEnvironment() }
                                .buttonStyle(QuietButtonStyle(height: 26))
                                .disabled(!supportsEnvFile)
                        }
                        .padding(.top, 4)
                    }

                    group("Folders") {
                        pathLine("Patches", model.installer?.patches.path ?? "not found")
                        pathLine("Engine", model.installer?.engineDir.path ?? "not found")
                    }
                }
                .padding(.bottom, 14)
            }

            HStack(spacing: 8) {
                Button("Reset to defaults") { settings.reset() }
                    .buttonStyle(GhostButtonStyle())
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(DriveButtonStyle(height: 32, compact: true))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 600, height: 690)
        .background(Theme.bg)
        .background(
            RadialGradient(colors: [Theme.purple.opacity(0.14), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 420)
        )
        .preferredColorScheme(.dark)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: title)
            content()
        }
    }

    private func toggleRow(_ title: String, _ variable: String, _ binding: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(variable)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Theme.faint)
            }
            Spacer()
            Toggle("", isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Theme.purple)
        }
        .padding(.vertical, 3)
    }

    private func pathLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.faint)
                .frame(width: 52, alignment: .leading)
            Text(value)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Restore confirmation

struct RestoreSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var files: [PatchStatus] { model.statuses.filter { $0.backupSHA != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.purple)
                Text("Restore original files?")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
            }

            Text("The patched files are replaced with the copies saved before installation. Each restore is checked against the backup before the backup is removed.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                    HStack(spacing: 8) {
                        Image(systemName: "doc")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.faint)
                        Text(file.patch.rawValue)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Theme.text)
                        Text(file.location)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.faint)
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    if index < files.count - 1 { Hairline() }
                }
            }
            .padding(.horizontal, 10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            Text("The launcher also removes the environment entries it added. Other bottle settings are kept.")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.faint)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(QuietButtonStyle(height: 30))
                Button("Restore originals") {
                    model.restoreOriginals()
                    dismiss()
                }
                .buttonStyle(DriveButtonStyle(height: 30, compact: true))
            }
        }
        .padding(22)
        .frame(width: 430)
        .background(Theme.bg)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Splash and launch overlay

struct SplashView: View {
    @Local private var revealed = false

    var body: some View {
        ZStack {
            Theme.bg

            VStack(spacing: 14) {
                LogoMark(size: 54)
                Text("MACINTOFH4")
                    .font(.system(size: 15, weight: .bold))
                    .tracking(3.2)
                    .foregroundStyle(Theme.text)
                Text("Forza Horizon 4 launcher for macOS")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.faint)

                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08)).frame(width: 150, height: 2)
                    Capsule().fill(Theme.accent).frame(width: revealed ? 150 : 0, height: 2)
                        .animation(.easeInOut(duration: 1.1), value: revealed)
                }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { revealed = true }
    }
}

struct LaunchOverlay: View {
    @EnvironmentObject var model: AppModel
    @Local private var hidden = false
    @Local private var showProgress = false

    private var stage: GameRunner.Stage { model.runner.stage }

    private var steps: [(String, Bool)] {
        let steamDone: Bool
        switch stage {
        case .waiting, .launching, .running, .stopped: steamDone = true
        default: steamDone = false
        }
        let gameStarted: Bool
        switch stage {
        case .running, .stopped: gameStarted = true
        default: gameStarted = false
        }
        return [("Steam session", steamDone), ("Forza Horizon 4", gameStarted)]
    }

    var body: some View {
        ZStack {
            if hidden {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) { hidden = false }
                        } label: {
                            HStack(spacing: 7) {
                                Circle().fill(Theme.cyan).frame(width: 5, height: 5)
                                Text(stage.title).font(.system(size: 11, weight: .medium))
                            }
                        }
                        .buttonStyle(QuietButtonStyle(height: 28))
                        .padding(18)
                    }
                }
            } else {
                Color.black.opacity(0.6).ignoresSafeArea()

                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("LAUNCH")
                            .font(Theme.micro).tracking(2)
                            .foregroundStyle(Theme.cyan)
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) { hidden = true }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Theme.faint)
                        }
                        .buttonStyle(.plain)
                    }

                    Text(stage.title)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)

                    if case .waiting(let seconds) = stage {
                        Text("Steam is opening. The game starts in " + String(seconds) + " seconds.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.secondary)
                    } else if case .failed(let message) = stage {
                        Text(message)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.gold)
                    } else {
                        Text("Keep this window open until the game appears.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.secondary)
                    }

                    VStack(spacing: 8) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                            HStack(spacing: 9) {
                                Image(systemName: step.1 ? "checkmark.circle.fill" : "circle.dotted")
                                    .font(.system(size: 11))
                                    .foregroundStyle(step.1 ? Theme.green : Theme.faint)
                                Text(step.0)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(step.1 ? Theme.text : Theme.secondary)
                                Spacer()
                            }
                        }
                    }
                    .padding(11)
                    .background(Theme.bg.opacity(0.5), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                    HStack(spacing: 8) {
                        Text("⌘. stops the launch")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.faint)
                        Spacer()
                        Button("Stop") { model.stop() }
                            .buttonStyle(QuietButtonStyle(height: 30))
                    }
                }
                .padding(20)
                .frame(width: 380)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 30, y: 14)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showProgress = true }
        }
    }
}

