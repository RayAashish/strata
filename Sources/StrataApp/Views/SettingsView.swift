import SwiftUI
import StrataCore

public struct SettingsView: View {
    @Bindable var viewModel: StrataViewModel
    @State private var newSkipDir: String = ""

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            indexingTab
                .tabItem {
                    Label("Indexing & Watcher", systemImage: "folder.badge.gearshape")
                }
        }
        .frame(width: 520, height: 390)
        .padding()
    }

    @ViewBuilder
    private var generalTab: some View {
        Form {
            Picker("Appearance", selection: Binding(
                get: { viewModel.config.appearanceMode },
                set: { viewModel.updateAppearance($0) }
            )) {
                ForEach(AppAppearanceMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Picker("Default Fuzzy Sensitivity", selection: Binding(
                get: { viewModel.config.defaultSensitivity },
                set: {
                    viewModel.config.defaultSensitivity = $0
                    viewModel.filterCriteria.sensitivity = $0
                    viewModel.persistConfig()
                }
            )) {
                ForEach(FuzzySensitivity.allCases) { sens in
                    Text(sens.displayName).tag(sens)
                }
            }

            Picker("Default Layout", selection: Binding(
                get: { viewModel.config.resultDisplayMode },
                set: { viewModel.updateResultDisplayMode($0) }
            )) {
                ForEach(ResultDisplayMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Button("Configure Code Languages & Custom Extensions...") {
                viewModel.showCodeLanguagesSheet = true
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var indexingTab: some View {
        Form {
            Toggle("Watch Indexed Folders for Live Changes (FSEvents)", isOn: Binding(
                get: { viewModel.config.scannerPreferences.watchFolderLiveUpdates },
                set: {
                    var p = viewModel.config.scannerPreferences
                    p.watchFolderLiveUpdates = $0
                    viewModel.updateScannerPreferences(p)
                }
            ))

            Toggle("Skip Heavy Build & Dependency Directories", isOn: Binding(
                get: { viewModel.config.scannerPreferences.skipHeavyBuildDirectories },
                set: {
                    var p = viewModel.config.scannerPreferences
                    p.skipHeavyBuildDirectories = $0
                    viewModel.updateScannerPreferences(p)
                }
            ))

            Toggle("Scan Hidden Directories", isOn: Binding(
                get: { viewModel.config.scannerPreferences.scanHiddenDirectories },
                set: {
                    var p = viewModel.config.scannerPreferences
                    p.scanHiddenDirectories = $0
                    viewModel.updateScannerPreferences(p)
                }
            ))

            Toggle("Follow Symbolic Links", isOn: Binding(
                get: { viewModel.config.scannerPreferences.followSymlinks },
                set: {
                    var p = viewModel.config.scannerPreferences
                    p.followSymlinks = $0
                    viewModel.updateScannerPreferences(p)
                }
            ))

            Section("Skipped Directory Names") {
                HStack {
                    TextField("Add folder name (e.g. coverage)", text: $newSkipDir)
                    Button("Add") {
                        let trimmed = newSkipDir.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        var p = viewModel.config.scannerPreferences
                        p.skippedDirectoryNames.insert(trimmed)
                        viewModel.updateScannerPreferences(p)
                        newSkipDir = ""
                    }
                    .disabled(newSkipDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 6) {
                        ForEach(Array(viewModel.config.scannerPreferences.skippedDirectoryNames).sorted(), id: \.self) { dirName in
                            HStack {
                                Text(dirName)
                                    .font(.caption.monospaced())
                                Spacer()
                                Button {
                                    var p = viewModel.config.scannerPreferences
                                    p.skippedDirectoryNames.remove(dirName)
                                    viewModel.updateScannerPreferences(p)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.1), in: Capsule())
                        }
                    }
                }
                .frame(height: 90)
            }
        }
        .formStyle(.grouped)
    }
}
