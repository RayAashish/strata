import SwiftUI
import StrataCore

public struct SmartFilterSheet: View {
    @Bindable var viewModel: StrataViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var selectedIcon: String = "line.3.horizontal.decrease.circle"

    private let iconOptions = [
        "line.3.horizontal.decrease.circle",
        "star.fill",
        "bolt.fill",
        "clock.arrow.circlepath",
        "film.circle",
        "waveform.circle",
        "photo.circle",
        "doc.circle",
        "chevron.left.forwardslash.chevron.right"
    ]

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Save Smart Filter")
                .font(.title3.bold())

            TextField("Filter Name (e.g. Large Swift Sources)", text: $name)
                .textFieldStyle(.roundedBorder)

            VStack(alignment: .leading, spacing: 6) {
                Text("Icon")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(iconOptions, id: \.self) { icon in
                        Button {
                            selectedIcon = icon
                        } label: {
                            Image(systemName: icon)
                                .frame(width: 28, height: 28)
                                .background(selectedIcon == icon ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save Smart Filter") {
                    viewModel.saveCurrentAsSmartFilter(name: name, iconName: selectedIcon)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}
