import SwiftUI
import AppKit

struct AccountScreen: View {
    @EnvironmentObject var model: AppModel
    @Local private var showKey = false
    @Local private var revealField = false

    private var auth: SteamAuth { model.auth }

    var body: some View {
        GeometryReader { _ in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header

                    if case .failed(let message) = auth.phase {
                        InlineNotice(kind: .error, text: message,
                                     actionTitle: "Try Again") { auth.signIn(apiKey: auth.apiKey) }
                    }

                    if !auth.hint.isEmpty {
                        Text(auth.hint)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Ink.amber)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(alignment: .top, spacing: 28) {
                        VStack(alignment: .leading, spacing: 28) {
                            facts
                            library
                            apiKeySection
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Rectangle().fill(Ink.line)
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                        rail.frame(width: 266, alignment: .leading)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 28)
            }
        }
        .background(Ink.base)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if auth.signedIn {
                    Button { auth.refreshOwnership() } label: {
                        Label("Check Library", systemImage: "arrow.clockwise")
                    }
                    .help("Read the public game list again")
                }
            }
        }
    }

    // MARK: - Header

    private var eyebrow: String {
        switch auth.phase {
        case .waiting: return "WAITING FOR STEAM"
        case .verifying: return "CHECKING LIBRARY"
        case .failed: return "SIGN-IN INCOMPLETE"
        case .signedIn: return "SIGNED IN"
        case .idle: return "STEAM"
        }
    }

    private var headline: String {
        switch auth.phase {
        case .waiting: return "Waiting for Steam"
        case .verifying: return "Checking your library"
        case .failed: return "Sign-in incomplete"
        case .signedIn: return auth.playerName.isEmpty ? "Steam account" : auth.playerName
        case .idle: return "Not signed in"
        }
    }

    private var detail: String {
        switch auth.phase {
        case .idle:
            return "Forza Horizon 4 runs under Steam. Sign in to confirm the game is in this library."
        case .waiting:
            return "Finish signing in on Steam's page in your browser."
        case .verifying:
            return "Reading the OpenID response and the public game list."
        case .signedIn:
            return auth.ownership == .owned
                ? "Forza Horizon 4 is in this library."
                : "The library check is in the table below."
        case .failed:
            return "Steam did not complete the sign-in."
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    accountDot
                    Text(eyebrow)
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(auth.signedIn ? Ink.green : Ink.text3)
                }
                Text(headline)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Ink.text)
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Ink.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 620, alignment: .leading)
            }
            Spacer(minLength: 12)
            headerAction
        }
    }

    @ViewBuilder
    private var headerAction: some View {
        switch auth.phase {
        case .signedIn:
            Button("Sign Out") { auth.signOut() }
                .buttonStyle(SecondaryButtonStyle(height: 32))
        case .waiting, .verifying:
            Button("Cancel") { auth.signOut() }
                .buttonStyle(SecondaryButtonStyle(height: 32))
        case .idle, .failed:
            Button {
                auth.signIn(apiKey: auth.apiKey)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "person.badge.key")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Sign in with Steam")
                }
            }
            .buttonStyle(PrimaryButtonStyle(height: 32))
        }
    }

    private var accountDot: some View {
        Group {
            if auth.signedIn {
                StatusDot(state: .ok, size: 6)
            } else if auth.phase.isWorking {
                StatusDot(state: .warn, size: 6)
            } else {
                Circle().fill(Ink.text3).frame(width: 6, height: 6)
            }
        }
    }

    // MARK: - Facts

    private var facts: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("ACCOUNT")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Ink.text3)
                .padding(.bottom, 8)

            Rule()

            fact("STATUS") {
                HStack(spacing: 7) {
                    accountDot
                    Text(auth.signedIn ? "Signed in" : "Not signed in")
                }
            }
            Rule()
            fact("LIBRARY") {
                HStack(spacing: 7) {
                    libraryDot
                    Text(ownershipTitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Rule()
            fact("STEAM ID") {
                Text(auth.steamID.isEmpty ? "—" : auth.steamID)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
            }
            Rule()
            fact("METHOD") {
                Text("Steam OpenID")
            }
        }
    }

    private func fact<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(Ink.text3)
            Spacer(minLength: 20)
            content()
                .font(.system(size: 12.5))
                .foregroundStyle(Ink.text2)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
    }

    private var ownershipTitle: String {
        switch auth.ownership {
        case .owned: return "Forza Horizon 4 is in this library"
        case .notListed: return "Not listed in this account"
        case .privateProfile: return "Game list is private"
        case .unavailable: return "Checked when the game starts"
        }
    }

    private var libraryDot: some View {
        Group {
            switch auth.ownership {
            case .owned:
                StatusDot(state: .ok, size: 6)
            case .notListed, .privateProfile:
                StatusDot(state: .warn, size: 6)
            case .unavailable:
                Circle().fill(Ink.text3).frame(width: 6, height: 6)
            }
        }
    }

    // MARK: - Library

    private var library: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Text("LIBRARY")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)
                Text("Steam")
                    .font(.system(size: 10))
                    .foregroundStyle(Ink.text3)
                Spacer()
            }
            .padding(.bottom, 8)

            Rule()

            fact("GAME") {
                Text("Forza Horizon 4")
            }
            Rule()
            fact("APP ID") {
                Text("1293830")
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
            }
            Rule()
            fact("REQUIREMENT") {
                Text("A Steam copy is required")
            }
            Rule()

            Text("The launcher reads the public game list at sign-in and at launch. It never writes to your Steam account.")
                .font(.system(size: 11.5))
                .foregroundStyle(Ink.text3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }

    // MARK: - API key

    private var apiKeySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { showKey.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: showKey ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Ink.text3)
                        .frame(width: 10)
                    Text("Steam Web API key")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Ink.text)
                    Text("Optional")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Ink.text3)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showKey {
                Text("Steam hides game details on private profiles. A key from steamcommunity.com/dev/apikey lets the launcher read the same list without changing your privacy settings.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 560, alignment: .leading)

                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        if revealField {
                            TextField("Paste your 32-character key", text: keyBinding)
                        } else {
                            SecureField("Paste your 32-character key", text: keyBinding)
                        }
                        Button {
                            revealField.toggle()
                        } label: {
                            Image(systemName: revealField ? "eye.slash" : "eye")
                                .font(.system(size: 11))
                                .foregroundStyle(Ink.text3)
                        }
                        .buttonStyle(.plain)
                        .help(revealField ? "Hide the key" : "Show the key")
                    }
                    .font(.system(size: 11.5, design: .monospaced))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Ink.sunken, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Ink.lineStrong, lineWidth: 1))

                    Button("Save") { auth.applyAPIKey() }
                        .buttonStyle(SecondaryButtonStyle(height: 30))
                        .disabled(auth.apiKey.trimmingCharacters(in: .whitespaces).isEmpty)

                    if !auth.apiKey.isEmpty {
                        Button("Clear") {
                            auth.apiKey = ""
                            auth.applyAPIKey()
                        }
                        .buttonStyle(LinkButtonStyle())
                    }
                }
                .frame(maxWidth: 500, alignment: .leading)

                Text("Kept in memory for this session. It is never written to disk or to the log.")
                    .font(.system(size: 11))
                    .foregroundStyle(Ink.text3)
            }
        }
    }

    private var keyBinding: Binding<String> {
        Binding(get: { auth.apiKey }, set: { auth.apiKey = $0 })
    }

    // MARK: - Rail

    private var rail: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("HOW IT WORKS")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Ink.text3)

            step("01", "Steam's own page", "Sign-in opens in your browser on steamcommunity.com.")
            step("02", "A signed response", "Steam hands a confirmation back to the launcher.")
            step("03", "Your library", "The launcher reads the public game list. No password is shared.")

            VStack(alignment: .leading, spacing: 6) {
                Text("PRIVACY")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)
                Text("The sign-in is kept for this session. Signing out clears it.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 6)
        }
    }

    private func step(_ number: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Ink.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Ink.text)
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private extension SteamAuth.Phase {
    var isWorking: Bool {
        switch self {
        case .waiting, .verifying: return true
        case .idle, .signedIn, .failed: return false
        }
    }
}
