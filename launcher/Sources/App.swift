import SwiftUI
import AppKit
import Combine

final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case idle, installing, restoring, done
    }

    @Published var bottles: [Bottle] = []
    @Published var selection: String = ""
    @Published var statuses: [PatchStatus] = []
    @Published var hasBackups = false
    @Published var providerMissing = false
    @Published var busy = false
    @Published var phase: Phase = .idle
    @Published var progressValue: Double = 0
    @Published var progressLabel = ""
    @Published var errorText: String?
    @Published var installReport: InstallReport?
    @Published var restoreReport: RestoreReport?
    @Published var checks: [Check] = []
    @Published var optionsShown = false
    @Published var confirmRestore = false
    @Published var requestedTab: Tab? = nil
    @Published var engine: WineEngine?

    let log = LogStore()
    let auth = SteamAuth()
    let runner = GameRunner()
    let settings = Settings()

    private var bag = Set<AnyCancellable>()
    private var terminationObserver: NSObjectProtocol?

    init() {
        if CommandLine.arguments.contains("--detect") { self.detect() }
        auth.log = { [weak self] text in self?.log.log(text) }
        runner.log = { [weak self] text in self?.log.log(text) }
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.runner.shutdownForExit()
        }
        settings.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.objectWillChange.send() } }
            .store(in: &bag)
        auth.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.objectWillChange.send() } }
            .store(in: &bag)
        runner.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.objectWillChange.send() } }
            .store(in: &bag)
        engine = Installer.locateEngine()
    }

    var selectedBottle: Bottle? { bottles.first { $0.id == selection } }
    var installed: Bool { !statuses.isEmpty && statuses.allSatisfy { $0.state == .patched } }
    var ready: Bool { installed && !providerMissing }

    var systemStatus: (text: String, state: Check.State) {
        if engine == nil { return ("Install an engine", .fail) }
        if selectedBottle == nil { return ("Choose a bottle", .warn) }
        if !installed { return ("Patches needed", .warn) }
        if providerMissing { return ("Graphics setup", .warn) }
        return ("Ready to play", .ok)
    }

    var systemDetail: String {
        let engineName = activeEngine?.name ?? "No engine"
        if let bottle = selectedBottle { return engineName + " · " + bottle.name }
        return engineName
    }

    /// The engine that belongs to the selected bottle. A bottle names its
    /// engine in bottle.json, and that engine may not be the newest one.
    var activeEngine: WineEngine? {
        if let engine, engine.kind == .bundled { return engine }
        guard let selectedBottle else { return engine }
        return Installer.engine(for: selectedBottle, fallback: engine)
    }

    var installer: Installer? {
        guard let activeEngine, let patches = Installer.locatePatches() else { return nil }
        return Installer(crossOver: activeEngine.root, patches: patches)
    }

    func refresh() {
        engine = Installer.locateEngine()
        guard let engine else {
            log.log("No Wine engine found")
            runDiagnostics()
            return
        }
        bottles = Installer.bottles(engine: engine)
        if !bottles.contains(where: { $0.id == selection }) {
            selection = (bottles.first(where: { $0.hasGame }) ?? bottles.first)?.id ?? ""
        }
        updateState()
        log.log("found " + String(bottles.count) + " bottle(s)")
    }

    func updateState() {
        guard let installer, let bottle = selectedBottle else {
            statuses = []
            hasBackups = false
            providerMissing = false
            runDiagnostics()
            return
        }
        statuses = installer.status(bottle)
        hasBackups = installer.hasBackups(bottle)
        providerMissing = installer.missingProvider(bottle)
        runDiagnostics()
    }

    func runDiagnostics() {
        checks = Diagnostics.run(bottle: selectedBottle, engine: activeEngine, installed: installed, settings: settings)
    }

    var worstState: Check.State {
        if checks.contains(where: { $0.state == .fail }) { return .fail }
        if checks.contains(where: { $0.state == .warn }) { return .warn }
        return .ok
    }

    // MARK: - Operations

    func installPatches() {
        guard !busy, let installer, let bottle = selectedBottle else { return }
        busy = true
        phase = .installing
        progressValue = 0
        progressLabel = "Preparing"
        errorText = nil
        installReport = nil
        log.log("installing patches into " + bottle.name)
        let env = settings.environment
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let report = try installer.install(into: bottle, env: env) { [weak self] text in
                    DispatchQueue.main.async {
                        self?.progressLabel = text
                        if text.hasPrefix("Installing") || text.hasPrefix("Backing up") {
                            self?.progressValue = min(0.95, (self?.progressValue ?? 0) + 0.18)
                        }
                    }
                    DispatchQueue.main.async { self?.log.log(text) }
                }
                DispatchQueue.main.async {
                    self.busy = false
                    self.phase = .done
                    self.progressValue = 1
                    self.installReport = report
                    self.updateState()
                }
            } catch {
                DispatchQueue.main.async {
                    self.busy = false
                    self.phase = .idle
                    self.errorText = Self.message(for: error)
                    self.log.log("install failed: " + Self.message(for: error))
                    self.updateState()
                }
            }
        }
    }

    func restoreOriginals() {
        guard !busy, let installer, let bottle = selectedBottle else { return }
        busy = true
        phase = .restoring
        progressValue = 0
        progressLabel = "Restoring"
        errorText = nil
        restoreReport = nil
        confirmRestore = false
        log.log("restoring originals in " + bottle.name)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let report = try installer.uninstall(from: bottle) { [weak self] text in
                    DispatchQueue.main.async {
                        self?.progressLabel = text
                        self?.progressValue = min(0.95, (self?.progressValue ?? 0) + 0.2)
                    }
                    DispatchQueue.main.async { self?.log.log(text) }
                }
                DispatchQueue.main.async {
                    self.busy = false
                    self.phase = .done
                    self.progressValue = 1
                    self.restoreReport = report
                    self.updateState()
                }
            } catch {
                DispatchQueue.main.async {
                    self.busy = false
                    self.phase = .idle
                    self.errorText = Self.message(for: error)
                    self.log.log("restore failed: " + Self.message(for: error))
                    self.updateState()
                }
            }
        }
    }

    func applyEnvironment() {
        guard !busy, let installer, let bottle = selectedBottle else { return }
        let env = settings.environment
        DispatchQueue.global(qos: .userInitiated).async {
            let result = installer.writeEnvironment(bottle: bottle, env: env) { [weak self] text in
                DispatchQueue.main.async { self?.log.log(text) }
            }
            DispatchQueue.main.async {
                switch result {
                case .written: self.log.log("environment applied")
                case .missingSection: self.log.log("cxbottle.conf has no environment section; variables are passed at launch")
                case .noConfig: self.log.log("cxbottle.conf is missing; variables are passed at launch")
                }
            }
        }
    }

    func chooseBottle() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Select a bottle folder (the one containing drive_c)"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let bottle = try Installer.bottle(at: url)
                if !bottles.contains(where: { $0.id == bottle.id }) { bottles.append(bottle) }
                selection = bottle.id
                updateState()
            } catch {
                errorText = Self.message(for: error)
                log.log(error.localizedDescription)
            }
        }
    }

    func play() {
        guard ready, let activeEngine, let bottle = selectedBottle else { return }
        runner.play(bottle: bottle, engine: activeEngine, env: settings.environment, delay: settings.launchDelay)
    }

    func stop() { runner.stop() }

    func copyReport() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Diagnostics.report(checks), forType: .string)
        log.log("compatibility report copied")
    }

    func openBottleFolder() {
        guard let bottle = selectedBottle else { return }
        NSWorkspace.shared.open(bottle.url)
    }

    static func message(for error: Error) -> String {
        let base = error.localizedDescription
        if let suggestion = (error as? LocalizedError)?.recoverySuggestion, !suggestion.isEmpty {
            return base + " " + suggestion
        }
        return base
    }

    private func detect() {
        if let engine = Installer.locateEngine() {
            print("engine: " + engine.name + " at " + engine.root.path)
            for b in Installer.bottles(engine: engine) {
                print("bottle: " + b.name + " game=" + String(b.hasGame))
            }
        } else {
            print("crossover: not found")
        }
        print("patches: " + (Installer.locatePatches()?.path ?? "not found"))
        if let p = Installer.locatePatches() {
            for f in Patch.allCases {
                let url = p.appendingPathComponent(f.rawValue)
                print(f.rawValue + ": " + ((try? Installer.sha256(url)) ?? "missing"))
            }
        }
        exit(0)
    }
}

// MARK: - Navigation

enum Tab: String, CaseIterable, Identifiable {
    case home, account, patches, diagnostics

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "flag.checkered"
        case .account: return "person.crop.circle"
        case .patches: return "square.stack.3d.up"
        case .diagnostics: return "stethoscope"
        }
    }

    var title: String {
        switch self {
        case .home: return "Home"
        case .account: return "Account"
        case .patches: return "Patches"
        case .diagnostics: return "Diagnostics"
        }
    }

    var kicker: String {
        switch self {
        case .home: return "Forza Horizon 4 on macOS"
        case .account: return "Steam sign-in"
        case .patches: return "Compatibility files"
        case .diagnostics: return "System check"
        }
    }
}

// MARK: - Shell

struct LogoMark: View {
    var size: CGFloat = 30

    /// The app icon, so the sidebar and the Dock carry the same mark.
    private var icon: NSImage? {
        NSImage(named: "AppIcon") ?? Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
    }

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(Theme.accent)
                    .overlay {
                        Text("4")
                            .font(.system(size: size * 0.52, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(Theme.bg)
                    }
            }
        }
        .frame(width: size, height: size)
    }
}

struct NavRow: View {
    let tab: Tab
    let selected: Bool
    let action: () -> Void
    @Local private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: tab.icon)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 17)
                    .foregroundStyle(selected ? Theme.text : (hover ? Theme.secondary : Theme.faint))
                Text(tab.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Theme.text : (hover ? Theme.text.opacity(0.85) : Theme.secondary))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.065) : (hover ? Color.white.opacity(0.03) : .clear))
            )
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(selected ? Theme.purple : .clear)
                    .frame(width: 3, height: 16)
                    .offset(x: -1)
            }
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @Binding var tab: Tab

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LogoMark()
                VStack(alignment: .leading, spacing: 1) {
                    Text("MACINTOFH4")
                        .font(.system(size: 11.5, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Theme.text)
                    Text("FH4 launcher for macOS")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.faint)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 26)

            SectionLabel(text: "Launcher")
                .padding(.horizontal, 18)
                .padding(.bottom, 8)

            VStack(spacing: 3) {
                ForEach(Tab.allCases) { item in
                    NavRow(tab: item, selected: tab == item) {
                        withAnimation(.easeOut(duration: 0.16)) { tab = item }
                    }
                }
            }
            .padding(.horizontal, 9)

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "System")
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { tab = .diagnostics }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            StateDot(state: model.systemStatus.state)
                            Text(model.systemStatus.text)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(Theme.faint)
                        }
                        Text(model.systemDetail)
                            .font(.system(size: 9.5))
                            .foregroundStyle(Theme.faint)
                            .lineLimit(1)
                            .padding(.leading, 15)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Hairline()

                Button {
                    model.optionsShown = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 11, weight: .medium))
                        Text("Setup")
                            .font(.system(size: 11.5, weight: .medium))
                        Spacer(minLength: 0)
                        Text(Installer.version)
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.faint)
                    }
                    .foregroundStyle(Theme.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 20)
        }
        .frame(width: 232)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar.opacity(0.94))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.hairline).frame(width: 1)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @Local private var tab: Tab = .home
    @Local private var booting = true

    var body: some View {
        ZStack {
            AppBackground()

            HStack(spacing: 0) {
                Sidebar(tab: $tab)
                Group {
                    switch tab {
                    case .home: HomeView(tab: $tab)
                    case .account: AccountView()
                    case .patches: PatchesView()
                    case .diagnostics: DiagnosticsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if booting {
                SplashView()
                    .transition(.opacity)
                    .zIndex(2)
            }

            if model.runner.stage != .idle {
                LaunchOverlay()
                    .zIndex(3)
            }
        }
        .frame(width: 1120, height: 760)
        .background(Theme.bg)
        .tint(Theme.purple)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $model.optionsShown) {
            OptionsView(settings: model.settings, model: model)
        }
        .sheet(isPresented: $model.confirmRestore) {
            RestoreSheet()
                .environmentObject(model)
        }
        .onChange(of: model.requestedTab) { _, newValue in
            guard let newValue else { return }
            withAnimation(.easeOut(duration: 0.16)) { tab = newValue }
            model.requestedTab = nil
        }
        .onAppear {
            model.refresh()
            if let index = CommandLine.arguments.firstIndex(of: "--tab"),
               index + 1 < CommandLine.arguments.count,
               let requested = Tab(rawValue: CommandLine.arguments[index + 1]) {
                tab = requested
            }
            if CommandLine.arguments.contains("--options") {
                model.optionsShown = true
            }
            if CommandLine.arguments.contains("--confirm-restore") {
                model.confirmRestore = true
            }
            if CommandLine.arguments.contains("--no-splash") {
                booting = false
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation(.easeInOut(duration: 0.45)) { booting = false }
                }
            }
        }
    }
}

@main
struct MacintoFH4App: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Game") {
                Button("Play Forza Horizon 4") { model.play() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.busy || model.runner.isBusy || !model.ready)
                Button("Stop") { model.stop() }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(!model.runner.isBusy)
            }
        }
    }
}
