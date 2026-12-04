import SwiftUI
import AppKit

struct DiagnosticsScreen: View {
    @EnvironmentObject var model: AppModel
    @Local private var showLog = false
    @Local private var copied = false

    private var failures: Int { model.checks.filter { $0.state == .fail }.count }
    private var warnings: Int { model.checks.filter { $0.state == .warn }.count }
    private var passing: Int { model.checks.filter { $0.state == .ok }.count }

    private var headline: String {
        if failures > 0 {
            return String(failures) + (failures == 1 ? " check needs attention" : " checks need attention")
        }
        if warnings > 0 {
            return String(warnings) + (warnings == 1 ? " item worth checking" : " items worth checking")
        }
        return "Everything checks out"
    }

    var body: some View {
        GeometryReader { _ in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header

                    HStack(alignment: .top, spacing: 28) {
                        VStack(alignment: .leading, spacing: 30) {
                            ForEach(groups, id: \.name) { group in
                                checkGroup(group)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Rectangle().fill(Ink.line).frame(width: 1)
                        rail.frame(width: 266, alignment: .leading)
                    }

                    log
                    limits
                }
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 28)
            }
        }
        .background(Ink.base)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    model.copyReport()
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy Report",
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .help("Copy every check and path to the clipboard")

                Button { model.updateState() } label: {
                    Label("Check Again", systemImage: "arrow.clockwise")
                }
                .help("Re-run the checks")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                StatusDot(state: model.worstState, size: 6)
                Text("SYSTEM REPORT")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Ink.text3)
            }
            Text(headline)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Ink.text)
            Text(model.systemDetail)
                .font(.system(size: 12.5))
                .foregroundStyle(Ink.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Groups

    private struct Group: Identifiable {
        let name: String
        let checks: [Check]
        var id: String { name }
        var worst: Check.State {
            if checks.contains(where: { $0.state == .fail }) { return .fail }
            if checks.contains(where: { $0.state == .warn }) { return .warn }
            return .ok
        }
    }

    private var groups: [Group] {
        let order = ["System", "Game", "Patches"]
        return order.compactMap { name in
            let checks = model.checks.filter { category(for: $0.name) == name }
            return checks.isEmpty ? nil : Group(name: name, checks: checks)
        }
    }

    private func category(for name: String) -> String {
        switch name {
        case "Apple Silicon", "macOS", "CrossOver", "Wine engine", "Bundled engine",
             "Graphics backend", "D3DMetal provider":
            return "System"
        case "Bottle", "Forza Horizon 4", "Steam":
            return "Game"
        case "Patches":
            return "Patches"
        default:
            return "System"
        }
    }

    private func checkGroup(_ group: Group) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Text(group.name.uppercased())
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)
                Text(String(group.checks.count) + (group.checks.count == 1 ? " check" : " checks"))
                    .font(.system(size: 10))
                    .foregroundStyle(Ink.text3)
                Spacer(minLength: 8)
            }
            .padding(.bottom, 7)

            Rule()

            ForEach(Array(group.checks.enumerated()), id: \.element.id) { index, check in
                checkRow(check)
                if index < group.checks.count - 1 { Rule() }
            }
        }
    }

    private func checkRow(_ check: Check) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(check.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Ink.text)
                Text(check.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.text3)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(check.detail)
            }
            Spacer(minLength: 12)
            StatusLabel(text: check.state.label, state: check.state)
                .padding(.top, 1)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Rail

    private var rail: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                Text("AT A GLANCE")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)
                    .padding(.bottom, 4)

                stat(String(format: "%02d", model.checks.count), "CHECKS", color: Ink.text)
                Rule()
                stat(String(format: "%02d", passing), "PASSING", color: Ink.text)
                Rule()
                stat(String(format: "%02d", warnings), "WARNINGS", color: warnings > 0 ? Ink.amber : Ink.text3)
                Rule()
                stat(String(format: "%02d", failures), "FAILING", color: failures > 0 ? Ink.red : Ink.text3)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("ON DISK")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)

                ForEach(Array(pathRows.enumerated()), id: \.offset) { _, row in
                    pathRow(row.0, row.1)
                }
            }
        }
    }

    private func stat(_ value: String, _ label: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(color)
            Spacer(minLength: 6)
            Text(label)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(Ink.text3)
        }
        .padding(.vertical, 9)
    }

    private var pathRows: [(String, URL?)] {
        [
            ("PATCHES", model.installer?.patches),
            ("ENGINE", model.installer?.engineDir),
            ("BOTTLE", model.selectedBottle?.url)
        ]
    }

    private func pathRow(_ label: String, _ url: URL?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(Ink.text3)
                Spacer(minLength: 4)
                if let url {
                    Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        .buttonStyle(LinkButtonStyle())
                }
            }
            Text(url?.path ?? "Not found")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(url == nil ? Ink.text3 : Ink.text2)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Log

    private var log: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { showLog.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: showLog ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Ink.text3)
                        .frame(width: 10)
                    Text("Log")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Ink.text)
                    Text(String(model.log.lines.count) + " lines")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Ink.text3)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, 8)

            if showLog {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(model.log.lines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(Ink.text2)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(10)
                    }
                    .frame(height: 190)
                    .background(Ink.sunken)

                    HStack(spacing: 10) {
                        Spacer()
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(model.log.lines.joined(separator: "\n"), forType: .string)
                        }
                        .buttonStyle(LinkButtonStyle())
                        Button("Clear") { model.log.clear() }
                            .buttonStyle(LinkButtonStyle())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Ink.raised)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Ink.line, lineWidth: 1))
            }
        }
    }

    // MARK: - Limits

    private var limits: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("KNOWN LIMITS")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Ink.text3)

            Rule()

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading),
                                GridItem(.flexible(), alignment: .topLeading)],
                      alignment: .leading, spacing: 12) {
                limit("Online play is not stable yet; story, single-player races and the festival work best.")
                limit("Some textures and shadows are still wrong under D3DMetal. That is a driver limit, not a launcher one.")
                limit("CrossOver 26.3 with GPTK 4 is the supported setup. Other engines and Intel Macs are untested.")
                limit("The kernelbase.dll patch is tied to a game version. Recheck the checksums after a Steam update.")
            }
        }
    }

    private func limit(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(Ink.text3).frame(width: 3, height: 3).padding(.top, 6)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(Ink.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
