import SwiftUI
import StrataCore
import UniformTypeIdentifiers

public struct ContentView: View {
    @Bindable var viewModel: StrataViewModel
    @State private var isDropTargeted = false

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 215, ideal: 245, max: 300)
        } detail: {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    TopToolbarAndFilterBar(viewModel: viewModel)
                    Divider()
                    mainContentPane
                    Divider()
                    bottomStatusBar
                }
                .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)

                if viewModel.showInspector {
                    Divider()
                    FileInspectorView(viewModel: viewModel)
                        .frame(width: 300)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                if !viewModel.isIndexingEverythingHome {
                    Button {
                        viewModel.switchToScanEverythingHome()
                    } label: {
                        Label("All Mac Files", systemImage: "house")
                    }
                    .help("Scan all folders in Home (~)")
                }

                Button {
                    viewModel.targetSingleFolder()
                } label: {
                    Label("Target Folder", systemImage: "folder.badge.plus")
                }
                .help("Target a specific folder (⌘O)")

                if viewModel.isScanning {
                    Button {
                        viewModel.cancelScan()
                    } label: {
                        Label("Cancel Scan", systemImage: "stop.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .help("Cancel running scan")
                } else {
                    Button {
                        viewModel.rescan(incremental: true)
                    } label: {
                        Label("Rescan", systemImage: "arrow.clockwise")
                    }
                    .disabled(viewModel.config.rootFolderPaths.isEmpty)
                    .help("Refresh index (⌘R)")
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                if viewModel.canUndoTrash {
                    Button {
                        viewModel.undoLastTrash()
                    } label: {
                        Label("Undo Trash", systemImage: "arrow.uturn.backward")
                    }
                    .help("Restore last trashed item(s) (⌘Z)")
                }

                Picker("Layout", selection: Binding(
                    get: { viewModel.config.resultDisplayMode },
                    set: { viewModel.updateResultDisplayMode($0) }
                )) {
                    Image(systemName: "list.bullet").tag(ResultDisplayMode.list)
                    Image(systemName: "square.grid.2x2").tag(ResultDisplayMode.gallery)
                }
                .pickerStyle(.segmented)
                .help("Toggle List or Gallery layout")

                Button {
                    viewModel.showCodeLanguagesSheet = true
                } label: {
                    Label("Languages", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .help("Configure Code languages & custom extensions")

                Button {
                    viewModel.ensureInsightsComputed()
                    viewModel.showInsightsSheet = true
                } label: {
                    Label("Insights", systemImage: "chart.pie")
                }
                .help("Storage Insights & Duplicate Finder")

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        viewModel.showInspector.toggle()
                    }
                } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
                .help("Toggle Inspector Pane (⌘I)")
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = viewModel.toast {
                HStack(spacing: 8) {
                    Image(systemName: toast.systemImage)
                        .foregroundStyle(toast.isError ? .red : .accentColor)
                    Text(toast.title)
                        .font(.callout.weight(.medium))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .shadow(radius: 8)
                .padding(.bottom, 36)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .background(Color.accentColor.opacity(0.08))
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 42))
                            Text("Drop Folders to Index in Strata")
                                .font(.title3.bold())
                        }
                        .padding(24)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(12)
            }
        }
        .confirmationDialog(
            "Move \(viewModel.pendingTrashFiles.count) Item(s) to Trash?",
            isPresented: $viewModel.showTrashConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                viewModel.confirmMoveToTrash()
            }
            Button("Cancel", role: .cancel) {
                viewModel.pendingTrashFiles = []
            }
        } message: {
            let total = viewModel.pendingTrashFiles.reduce(Int64(0)) { $0 + $1.size }
            Text("Files are moved safely to your macOS Trash (\(StrataTheme.formatBytes(total))) and can be undone with ⌘Z.")
        }
        .sheet(isPresented: $viewModel.showCodeLanguagesSheet) {
            CodeLanguagesSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showInsightsSheet) {
            InsightsAndDuplicatesSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showSmartFilterSheet) {
            SmartFilterSheet(viewModel: viewModel)
        }
        .preferredColorScheme(colorScheme(for: viewModel.config.appearanceMode))
    }

    @ViewBuilder
    private var mainContentPane: some View {
        if viewModel.config.rootFolderPaths.isEmpty {
            emptyWelcomeState
        } else if viewModel.isScanning && viewModel.allIndexedFiles.isEmpty {
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                if let progress = viewModel.scanProgress {
                    Text("Scanning \(progress.scannedFiles) files (\(StrataTheme.formatBytes(progress.totalBytes)))...")
                        .font(.headline.monospacedDigit())
                    Text(progress.currentDirectory)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 460)
                } else {
                    Text("Scanning folders...")
                        .font(.headline)
                }
                Button("Cancel") {
                    viewModel.cancelScan()
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.filteredResults.isEmpty {
            ContentUnavailableView {
                Label("No Matching Files", systemImage: "magnifyingglass")
            } description: {
                Text("Adjust your fuzzy search sensitivity, scope, or active filters to broaden results.")
            } actions: {
                if viewModel.filterCriteria.isActiveNonQueryFilter {
                    Button("Clear Filters") {
                        viewModel.resetFilters()
                    }
                    .buttonStyle(.borderedProminent)
                }
                if viewModel.filterCriteria.searchScope != .allIndexedFiles && !viewModel.filterCriteria.query.isEmpty {
                    Button("Search All Indexed Files") {
                        viewModel.filterCriteria.searchScope = .allIndexedFiles
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            if viewModel.config.resultDisplayMode == .gallery {
                FileGalleryGridView(viewModel: viewModel)
            } else {
                FileResultsListView(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private var emptyWelcomeState: some View {
        VStack(spacing: 16) {
            if let brand = StrataTheme.loadBrandIcon() {
                Image(nsImage: brand)
                    .resizable()
                    .frame(width: 88, height: 88)
                    .shadow(radius: 10)
            } else {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(Color.accentColor)
            }

            Text("Welcome to Strata")
                .font(.largeTitle.bold())

            Text("Classify Audio, Video, Images, Documents, and configurable Code files across folders with instant fuzzy search.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: 12) {
                Button {
                    viewModel.pickAndAddFolders()
                } label: {
                    Label("Choose Folder to Index...", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    viewModel.showCodeLanguagesSheet = true
                } label: {
                    Label("Configure Languages", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Text("Tip: You can also drag and drop folders directly onto this window.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var bottomStatusBar: some View {
        HStack(spacing: 12) {
            if viewModel.isScanning, let p = viewModel.scanProgress {
                ProgressView()
                    .controlSize(.mini)
                Text("Scanning: \(p.scannedFiles) files · \(StrataTheme.formatBytes(p.totalBytes))")
                    .font(.caption.monospacedDigit())
            } else {
                if viewModel.hasMoreResults {
                    Text("Showing \(viewModel.filteredResults.count) of \(viewModel.totalMatchedCount) files")
                        .font(.caption.monospacedDigit().weight(.medium))
                } else {
                    Text("\(viewModel.totalMatchedCount) files")
                        .font(.caption.monospacedDigit().weight(.medium))
                }
                Text("(\(StrataTheme.formatBytes(viewModel.totalMatchedBytes)))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if !viewModel.selectedFileIDs.isEmpty {
                    Text("· \(viewModel.selectedFileIDs.count) selected")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                }
                if let summary = viewModel.lastScanSummary {
                    Text("· \(summary)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if !viewModel.scanWarnings.isEmpty {
                Menu {
                    ForEach(viewModel.scanWarnings.prefix(15)) { warning in
                        Text("\(warning.path): \(warning.message)")
                    }
                } label: {
                    Label("\(viewModel.scanWarnings.count) skipped permission warning(s)", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                .menuStyle(.borderlessButton)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(.bar)
    }

    private func colorScheme(for mode: AppAppearanceMode) -> ColorScheme? {
        switch mode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    return
                }
                Task { @MainActor in
                    viewModel.addFolderURLs([url])
                }
            }
        }
        return accepted
    }
}
