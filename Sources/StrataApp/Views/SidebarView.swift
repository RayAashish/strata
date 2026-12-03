import SwiftUI
import StrataCore

public struct SidebarView: View {
    @Bindable var viewModel: StrataViewModel

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        List(selection: Binding<SidebarScope?>(
            get: { viewModel.selectedScope },
            set: { if let newVal = $0 { viewModel.selectedScope = newVal } }
        )) {
            Section("Library") {
                sidebarRow(
                    title: "All Files",
                    systemImage: "square.stack.3d.up.fill",
                    tint: .primary,
                    count: viewModel.totalClassifiedCount,
                    bytes: viewModel.totalClassifiedBytes,
                    shortcutBadge: "⌘0"
                )
                .tag(SidebarScope.allFiles)

                ForEach(FileCategory.allCases) { category in
                    sidebarRow(
                        title: category.displayName,
                        systemImage: category.systemImage,
                        tint: StrataTheme.color(for: category),
                        count: viewModel.categoryCounts[category] ?? 0,
                        bytes: viewModel.categoryBytes[category] ?? 0,
                        shortcutBadge: "⌘\(category.shortcutKey)"
                    )
                    .tag(SidebarScope.category(category))
                }

                sidebarRow(
                    title: "Pinned",
                    systemImage: "pin.fill",
                    tint: .yellow,
                    count: viewModel.config.pinnedFilePaths.count,
                    bytes: nil,
                    shortcutBadge: nil
                )
                .tag(SidebarScope.pinned)
            }

            Section {
                ForEach(viewModel.config.smartFilters) { preset in
                    HStack(spacing: 8) {
                        Image(systemName: preset.iconName)
                            .foregroundStyle(preset.targetCategory.map(StrataTheme.color(for:)) ?? .accentColor)
                            .frame(width: 18)
                        Text(preset.name)
                            .lineLimit(1)
                        Spacer()
                    }
                    .tag(SidebarScope.smartFilter(preset.id))
                    .contextMenu {
                        Button("Delete Smart Filter", role: .destructive) {
                            viewModel.deleteSmartFilter(preset.id)
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Smart Filters")
                    Spacer()
                    Button {
                        viewModel.showSmartFilterSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("Save current filters as Smart Filter")
                }
            }

            Section {
                if viewModel.isIndexingEverythingHome {
                    HStack(spacing: 8) {
                        Image(systemName: "house.fill")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Everything (Home)")
                                .font(.callout)
                            Text("Desktop, Docs, Music, Movies, Pictures, Code")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if viewModel.config.scannerPreferences.watchFolderLiveUpdates {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 6, height: 6)
                                .help("Live FSEvents watcher active")
                        }
                    }
                    .contextMenu {
                        Button("Target Specific Folder...") {
                            viewModel.targetSingleFolder()
                        }
                        Button("Add Additional Folder...") {
                            viewModel.pickAndAddFolders()
                        }
                    }
                } else {
                    ForEach(viewModel.config.rootFolderPaths, id: \.self) { path in
                        let url = URL(fileURLWithPath: path)
                        HStack(spacing: 8) {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(url.lastPathComponent)
                                    .font(.callout)
                                    .lineLimit(1)
                                Text(path)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            if viewModel.config.scannerPreferences.watchFolderLiveUpdates {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .contextMenu {
                            Button("Reveal in Finder") {
                                FileActionsService.shared.revealInFinder([url])
                            }
                            Button("Scan Everything (Home)") {
                                viewModel.switchToScanEverythingHome()
                            }
                            Divider()
                            Button("Remove Folder", role: .destructive) {
                                viewModel.removeRootFolder(path)
                            }
                        }
                    }

                    Button {
                        viewModel.switchToScanEverythingHome()
                    } label: {
                        Label("Reset to Everything (~)", systemImage: "house")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
            } header: {
                HStack {
                    Text("Index Scope")
                    Spacer()
                    Menu {
                        Button("Target Specific Folder...") {
                            viewModel.targetSingleFolder()
                        }
                        Button("Add Additional Folder...") {
                            viewModel.pickAndAddFolders()
                        }
                        if !viewModel.isIndexingEverythingHome {
                            Divider()
                            Button("Scan Everything (Home ~)") {
                                viewModel.switchToScanEverythingHome()
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.caption)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Divider()
                HStack(spacing: 8) {
                    Button {
                        viewModel.showCodeLanguagesSheet = true
                    } label: {
                        Label("Languages", systemImage: "chevron.left.forwardslash.chevron.right")
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        viewModel.ensureInsightsComputed()
                        viewModel.showInsightsSheet = true
                    } label: {
                        Label("Insights", systemImage: "chart.pie.fill")
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
                .padding(.top, 2)
            }
            .background(.ultraThinMaterial)
        }
    }

    @ViewBuilder
    private func sidebarRow(
        title: String,
        systemImage: String,
        tint: Color,
        count: Int,
        bytes: Int64?,
        shortcutBadge: String?
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body)
                if let bytes, bytes > 0 {
                    Text(StrataTheme.formatBytes(bytes))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.12), in: Capsule())
        }
        .help(shortcutBadge.map { "\(title) (\($0))" } ?? title)
    }
}
