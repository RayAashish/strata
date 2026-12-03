import SwiftUI
import StrataCore

public struct FileResultsListView: View {
    @Bindable var viewModel: StrataViewModel

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        List(selection: $viewModel.selectedFileIDs) {
            ForEach(viewModel.filteredResults) { item in
                FileResultRow(
                    item: item,
                    isPinned: viewModel.isPinned(item.file),
                    tags: viewModel.tags(for: item.file)
                )
                .tag(item.file.id)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    FileActionsService.shared.openWithDefaultApp(item.file.url)
                }
                .contextMenu {
                    contextMenuContent(for: item.file)
                }
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
        .onKeyPress(.space) {
            if !viewModel.selectedFiles.isEmpty {
                viewModel.quickLookSelected()
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.return) {
            if let first = viewModel.selectedFiles.first {
                FileActionsService.shared.openWithDefaultApp(first.url)
                return .handled
            }
            return .ignored
        }
    }

    @ViewBuilder
    private func contextMenuContent(for file: IndexedFile) -> some View {
        let targets = viewModel.selectedFileIDs.contains(file.id) && !viewModel.selectedFiles.isEmpty
            ? viewModel.selectedFiles
            : [file]
        let urls = targets.map(\.url)

        Button("Open") {
            for u in urls { FileActionsService.shared.openWithDefaultApp(u) }
        }
        Menu("Open With") {
            let apps = FileActionsService.shared.compatibleApplications(for: file.url)
            if apps.isEmpty {
                Text("No registered applications")
            } else {
                ForEach(apps) { app in
                    Button(app.name) {
                        FileActionsService.shared.open(urls, withApplicationAt: app.url)
                    }
                }
            }
        }
        Button("Quick Look (Space)") {
            QuickLookCoordinator.shared.togglePreview(for: urls)
        }
        Button("Reveal in Finder") {
            FileActionsService.shared.revealInFinder(urls)
        }
        Divider()
        Button("Copy Path\(urls.count > 1 ? "s" : "")") {
            FileActionsService.shared.copyPaths(urls)
            viewModel.showToast("Copied \(urls.count) path(s)", systemImage: "doc.on.doc")
        }
        Button("Copy Filename\(urls.count > 1 ? "s" : "")") {
            FileActionsService.shared.copyFilenames(urls)
            viewModel.showToast("Copied \(urls.count) filename(s)", systemImage: "doc.on.doc")
        }
        Divider()
        if targets.count == 1 {
            Button(viewModel.isPinned(file) ? "Unpin File" : "Pin File") {
                viewModel.togglePin(file)
            }
        } else {
            Button("Pin Selected") {
                viewModel.batchPin(targets, pin: true)
            }
            Button("Unpin Selected") {
                viewModel.batchPin(targets, pin: false)
            }
        }
        Divider()
        Button("Move to Trash...", role: .destructive) {
            viewModel.requestTrash(targets)
        }
    }
}

private struct FileResultRow: View {
    let item: SearchResultItem
    let isPinned: Bool
    let tags: [String]

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.file.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    HighlightedText(
                        text: item.file.name,
                        ranges: item.fuzzyMatch?.nameHighlightRanges ?? [],
                        highlightColor: categoryTint,
                        baseFont: .body.weight(.medium)
                    )
                    .lineLimit(1)

                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.yellow)
                    }

                    ForEach(tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                    }
                }

                HStack(spacing: 6) {
                    HighlightedText(
                        text: item.file.relativePath,
                        ranges: item.fuzzyMatch?.pathHighlightRanges ?? [],
                        highlightColor: .accentColor,
                        baseFont: .caption
                    )
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            // Fuzzy relevance pill when searching
            if let match = item.fuzzyMatch {
                HStack(spacing: 4) {
                    Text(match.kind.badgeTitle)
                        .font(.caption2.weight(.semibold))
                    Text("\(Int((match.score * 100).rounded()))%")
                        .font(.caption2.monospacedDigit())
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .foregroundStyle(categoryTint)
                .background(categoryTint.opacity(0.14), in: Capsule())
            }

            // Category / Code Language Tag
            if let lang = item.file.classification.codeLanguage {
                Text(lang)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .foregroundStyle(StrataTheme.color(for: .code))
                    .background(StrataTheme.color(for: .code).opacity(0.12), in: Capsule())
            } else if let cat = item.file.category {
                Text(cat.displayName)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .foregroundStyle(StrataTheme.color(for: cat))
                    .background(StrataTheme.color(for: cat).opacity(0.12), in: Capsule())
            }

            Text(item.file.effectiveExtension.isEmpty ? "—" : ".\(item.file.effectiveExtension)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 68, alignment: .trailing)

            Text(StrataTheme.formatBytes(item.file.size))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .trailing)

            Text(Self.dateFormatter.string(from: item.file.dateModified))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(width: 145, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }

    private var categoryTint: Color {
        item.file.category.map(StrataTheme.color(for:)) ?? .accentColor
    }
}
