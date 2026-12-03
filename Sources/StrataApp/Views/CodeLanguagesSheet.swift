import SwiftUI
import StrataCore

/// Interactive Code Language & Custom Extension Configurator supporting Top 10 defaults,
/// custom grouped rules, presets, and JSON import/export.
public struct CodeLanguagesSheet: View {
    @Bindable var viewModel: StrataViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var draftConfig: CodeExtensionConfiguration
    @State private var newExtensionPattern: String = ""
    @State private var newGroupName: String = "Custom"
    @State private var newPresetName: String = ""
    @State private var showSavePresetField: Bool = false

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
        self._draftConfig = State(initialValue: viewModel.config.codeConfiguration)
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Code Languages & Custom Extensions")
                        .font(.title3.bold())
                    Text("Configure Top 10 programming languages, toggle or group custom suffixes, and save presets.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Import JSON...") { importJSON() }
                Button("Export JSON...") { exportJSON() }
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Presets Bar
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Presets")
                                .font(.headline)
                            Spacer()
                            Button {
                                showSavePresetField.toggle()
                            } label: {
                                Label("Save Current Preset", systemImage: "plus.circle")
                                    .font(.caption)
                            }
                        }

                        if showSavePresetField {
                            HStack {
                                TextField("Preset name (e.g. Backend + Infra)", text: $newPresetName)
                                    .textFieldStyle(.roundedBorder)
                                Button("Save") {
                                    let trimmed = newPresetName.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    let preset = CodeExtensionPreset(
                                        name: trimmed,
                                        enabledTopTenIDs: Set(draftConfig.topLanguages.filter(\.isEnabled).map(\.id)),
                                        customRules: draftConfig.customRules
                                    )
                                    draftConfig.savedPresets.append(preset)
                                    newPresetName = ""
                                    showSavePresetField = false
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(draftConfig.savedPresets) { preset in
                                    Button(preset.name) {
                                        draftConfig.applyPreset(preset)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }

                    Divider()

                    // Top 10 Programming Languages
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Default Top 10 Programming Languages")
                            .font(.headline)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach($draftConfig.topLanguages) { $lang in
                                HStack {
                                    Toggle(isOn: $lang.isEnabled) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(lang.displayName)
                                                .font(.callout.weight(.semibold))
                                            Text(lang.extensions.map { ".\($0)" }.joined(separator: ", "))
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .toggleStyle(.switch)
                                    Spacer()
                                }
                                .padding(10)
                                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }

                    Divider()

                    // Add Custom Extension
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Custom Code Extensions & Groups")
                            .font(.headline)

                        HStack(spacing: 8) {
                            TextField("Extension or suffix (e.g. sql, sh, blade.php, dockerfile)", text: $newExtensionPattern)
                                .textFieldStyle(.roundedBorder)
                            TextField("Group (e.g. Shell & DevOps)", text: $newGroupName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 190)
                            Button("Add Rule") {
                                draftConfig.upsertCustomRule(pattern: newExtensionPattern, groupName: newGroupName, isEnabled: true)
                                newExtensionPattern = ""
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(newExtensionPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        // Grouped Custom Rules
                        ForEach(draftConfig.customGroupNames, id: \.self) { groupName in
                            let indices = draftConfig.customRules.indices.filter { draftConfig.customRules[$0].groupName == groupName }
                            let allEnabled = indices.allSatisfy { draftConfig.customRules[$0].isEnabled }

                            GroupBox {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(groupName)
                                            .font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Button(allEnabled ? "Disable Group" : "Enable Group") {
                                            draftConfig.setGroup(groupName, enabled: !allEnabled)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }

                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 6) {
                                        ForEach(indices, id: \.self) { idx in
                                            let ruleID = draftConfig.customRules[idx].id
                                            HStack(spacing: 4) {
                                                Toggle(isOn: $draftConfig.customRules[idx].isEnabled) {
                                                    Text(draftConfig.customRules[idx].matchesExactFilename ? draftConfig.customRules[idx].pattern : ".\(draftConfig.customRules[idx].pattern)")
                                                        .font(.caption.monospaced())
                                                }
                                                .toggleStyle(.checkbox)
                                                Spacer()
                                                Button {
                                                    draftConfig.customRules.removeAll { $0.id == ruleID }
                                                } label: {
                                                    Image(systemName: "trash")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            }

            Divider()

            // Footer
            HStack {
                Button("Restore Defaults") {
                    draftConfig = .default
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Apply & Reclassify") {
                    viewModel.updateCodeConfiguration(draftConfig)
                    viewModel.showToast("Updated Code classification rules", systemImage: "checkmark.circle.fill")
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(minWidth: 720, minHeight: 580)
    }

    private func exportJSON() {
        do {
            if let url = try FileActionsService.shared.exportCodeConfig(draftConfig) {
                viewModel.showToast("Exported \(url.lastPathComponent)")
            }
        } catch {
            viewModel.showToast("Export failed: \(error.localizedDescription)", systemImage: "exclamationmark.triangle", isError: true)
        }
    }

    private func importJSON() {
        do {
            if let imported = try FileActionsService.shared.importCodeConfig() {
                draftConfig = imported
                viewModel.showToast("Imported code configuration")
            }
        } catch {
            viewModel.showToast("Import failed: \(error.localizedDescription)", systemImage: "exclamationmark.triangle", isError: true)
        }
    }
}
