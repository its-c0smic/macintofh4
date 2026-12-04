import SwiftUI

struct RestoreSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private var files: [PatchStatus] { model.statuses.filter { $0.backupSHA != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 11) {
                ZStack {
                    Circle().fill(Ink.red.opacity(0.12))
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Ink.red)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Restore original files?")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Ink.text)
                    Text(model.selectedBottle?.name ?? "No bottle")
                        .font(.system(size: 11))
                        .foregroundStyle(Ink.text3)
                }
                Spacer()
            }

            Text("Patching replaced these files. Restoring puts the backups back and removes the launcher's environment overrides.")
                .font(.system(size: 12))
                .foregroundStyle(Ink.text2)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                    HStack(spacing: 10) {
                        StatusDot(state: .warn, size: 5)
                        Text(file.patch.rawValue)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Ink.text)
                        Text(file.location)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Ink.text3)
                        Spacer()
                    }
                    .padding(.vertical, 7)
                    if index < files.count - 1 { Rule() }
                }

                if files.isEmpty {
                    Text("There are no backups to restore.")
                        .font(.system(size: 12))
                        .foregroundStyle(Ink.text3)
                        .padding(.vertical, 7)
                }
            }
            .padding(.horizontal, 12)
            .background(Ink.sunken, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Ink.line, lineWidth: 1))

            HStack(spacing: 9) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(height: 30))
                    .keyboardShortcut(.cancelAction)
                Button("Restore") { model.restoreOriginals() }
                    .buttonStyle(PrimaryButtonStyle(height: 30, tint: Ink.red, ink: .white))
                    .keyboardShortcut(.defaultAction)
                    .disabled(files.isEmpty || model.busy)
            }
        }
        .padding(22)
        .frame(width: 460)
        .background(Ink.raised)
        .preferredColorScheme(.dark)
    }
}
