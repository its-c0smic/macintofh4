import SwiftUI
import AppKit

struct PatchesScreen: View {
    @EnvironmentObject var model: AppModel

    private var patchedCount: Int { model.statuses.filter { $0.state == .patched }.count }
    private var total: Int { model.statuses.count }

    private var headline: String {
        if model.installed { return "Patches installed" }
        if patchedCount == 0 { return "Patches not installed" }
        return String(patchedCount) + " of " + String(total) + " files patched"
    }

    private var statusLine: String {
        if model.installed { return "All files patched" }
        if patchedCount == 0 { return "Patches not installed" }
        return String(patchedCount) + " of " + String(total) + " patched"
    }

    private var detail: String {
        guard model.selectedBottle != nil else {
            return "Choose a bottle to see where the compatibility files go."
        }
        return "kernelbase.dll and d3d12.dll, copied into the engine and the bottle."
    }

    var body: some View {
        GeometryReader { _ in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header

                    if model.busy {
                        VStack(alignment: .leading, spacing: 7) {
                            ThinProgress(value: model.progressValue)
                            Text(model.progressLabel)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Ink.text3)
                                .lineLimit(1)
                        }
                    }

                    if let error = model.errorText {
                        InlineNotice(kind: .error, text: error,
                                     actionTitle: "Dismiss") { model.errorText = nil }
                    }

                    if model.selectedBottle != nil {
                        HStack(alignment: .top, spacing: 28) {
                            table
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Rectangle().fill(Ink.line).frame(width: 1)
                            rail.frame(width: 266, alignment: .leading)
                        }
                    } else {
                        InlineNotice(kind: .info, text: "No bottle is selected yet.",
                                     actionTitle: "Choose…") { model.chooseBottle() }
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
                Button { model.refresh() } label: {
                    Label("Check Again", systemImage: "arrow.clockwise")
                }
                .help("Compare the files on disk with the published checksums")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    StatusDot(state: model.installed ? .ok : .warn, size: 6)
                    Text(statusLine.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(model.installed ? Ink.green : Ink.amber)
                }
                Text(headline)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Ink.text)
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Ink.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if model.installed {
                Button("Reinstall") { model.installPatches() }
                    .buttonStyle(SecondaryButtonStyle(height: 32))
                    .disabled(model.busy || model.selectedBottle == nil || model.installer == nil)
            } else {
                Button("Install Patches") { model.installPatches() }
                    .buttonStyle(PrimaryButtonStyle(height: 32))
                    .disabled(model.busy || model.selectedBottle == nil || model.installer == nil)
            }
        }
    }

    // MARK: - Table

    private var table: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("FILE").frame(maxWidth: .infinity, alignment: .leading)
                Text("CHECKSUM").frame(width: 100, alignment: .leading)
                Text("STATE").frame(width: 84, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .tracking(1.3)
            .foregroundStyle(Ink.text3)
            .padding(.bottom, 8)

            Rule()

            group(tag: "ENGINE",
                  subtitle: model.activeEngine?.name ?? "No engine",
                  directory: model.installer?.engineDir,
                  rows: model.statuses.filter { $0.location == "engine" })
                .padding(.top, 18)

            group(tag: "BOTTLE",
                  subtitle: model.selectedBottle?.name ?? "No bottle",
                  directory: model.selectedBottle?.url,
                  rows: model.statuses.filter { $0.location == "bottle" })
                .padding(.top, 28)

            Text("Built from the sources in this repository and installed as copies. The game executable is never modified.")
                .font(.system(size: 11))
                .foregroundStyle(Ink.text3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
        }
    }

    private func group(tag: String, subtitle: String, directory: URL?, rows: [PatchStatus]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(tag)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)
                Text(subtitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Ink.text)
                Spacer(minLength: 8)
                if let directory {
                    Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([directory]) }
                        .buttonStyle(LinkButtonStyle())
                }
            }
            if let directory {
                Text(directory.path)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Ink.text3)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .padding(.top, 1)
                    .padding(.bottom, 9)
            }

            Rule()

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                fileRow(row)
                if index < rows.count - 1 { Rule() }
            }

            if rows.isEmpty {
                Text("Nothing to check in this location.")
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.text3)
                    .padding(.vertical, 10)
            }
        }
    }

    private func fileRow(_ row: PatchStatus) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.patch.rawValue)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Ink.text)
                Text(stateMeaning(row.state))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.text3)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(row.sha.map { String($0.prefix(10)) } ?? "—")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Ink.text3)
                .frame(width: 100, alignment: .leading)
                .padding(.top, 2)
                .help(row.sha ?? "No checksum")

            StatusLabel(text: stateLabel(row.state), state: stateKind(row.state))
                .frame(width: 84, alignment: .leading)
                .padding(.top, 1)
        }
        .padding(.vertical, 10)
        .help(row.url.path)
    }

    private func stateLabel(_ state: PatchStatus.State) -> String {
        switch state {
        case .patched: return "Patched"
        case .original: return "Unpatched"
        case .modified: return "Changed"
        case .missing: return "Missing"
        }
    }

    private func stateKind(_ state: PatchStatus.State) -> Check.State {
        switch state {
        case .patched: return .ok
        case .original: return .warn
        case .modified, .missing: return .fail
        }
    }

    private func stateMeaning(_ state: PatchStatus.State) -> String {
        switch state {
        case .patched: return "Matches the published checksum."
        case .original: return "The original game or engine file."
        case .modified: return "Differs from both the patch and the original."
        case .missing: return "Not present at this location."
        }
    }

    // MARK: - Rail

    private var rail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("AT A GLANCE")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Ink.text3)
                .padding(.bottom, 4)

            stat(String(format: "%02d / %02d", patchedCount, total), "FILES PATCHED")
            Rule()
            stat(model.activeEngine?.version ?? "—", "CROSSOVER ENGINE")
            Rule()
            stat(model.selectedBottle?.name ?? "—", "BOTTLE")

            VStack(alignment: .leading, spacing: 9) {
                Text("MAINTENANCE")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(Ink.text3)

                Text("Restore the files backed up before patching and remove the launcher's environment overrides.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Ink.text2)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Restore…") { model.confirmRestore = true }
                    .buttonStyle(SecondaryButtonStyle(height: 28, destructive: true))
                    .disabled(!model.hasBackups || model.busy)
                    .help(model.hasBackups ? "Restore the files that were backed up before patching" : "Nothing has been backed up yet")
            }
            .padding(.top, 26)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Ink.text)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(label)
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(Ink.text3)
                .lineLimit(1)
        }
        .padding(.vertical, 12)
    }
}
