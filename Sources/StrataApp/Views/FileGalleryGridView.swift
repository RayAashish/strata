import SwiftUI
import StrataCore

public struct FileGalleryGridView: View {
    @Bindable var viewModel: StrataViewModel

    private let columns = [
        GridItem(.adaptive(minimum: 160, maximum: 205), spacing: 14)
    ]

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(viewModel.filteredResults) { item in
                    GalleryCard(
                        item: item,
                        isSelected: viewModel.selectedFileIDs.contains(item.file.id),
                        isPinned: viewModel.isPinned(item.file)
                    )
                    .onAppear {
                        viewModel.loadMoreResultsIfNeeded(currentItemID: item.id)
                    }
                    .onTapGesture(count: 2) {
                        FileActionsService.shared.openWithDefaultApp(item.file.url)
                    }
                    .simultaneousGesture(TapGesture().onEnded {
                        let cmdOrShift = NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift)
                        if cmdOrShift {
                            if viewModel.selectedFileIDs.contains(item.file.id) {
                                viewModel.selectedFileIDs.remove(item.file.id)
                            } else {
                                viewModel.selectedFileIDs.insert(item.file.id)
                            }
                        } else {
                            viewModel.selectedFileIDs = [item.file.id]
                        }
                    })
                    .contextMenu {
                        Button("Open") {
                            FileActionsService.shared.openWithDefaultApp(item.file.url)
                        }
                        Button("Quick Look") {
                            QuickLookCoordinator.shared.togglePreview(for: [item.file.url])
                        }
                        Button("Reveal in Finder") {
                            FileActionsService.shared.revealInFinder([item.file.url])
                        }
                        Button("Copy Path") {
                            FileActionsService.shared.copyPaths([item.file.url])
                            viewModel.showToast("Copied path")
                        }
                        Divider()
                        Button(viewModel.isPinned(item.file) ? "Unpin" : "Pin") {
                            viewModel.togglePin(item.file)
                        }
                        Button("Move to Trash...", role: .destructive) {
                            viewModel.requestTrash([item.file])
                        }
                    }
                }
            }
            .padding(16)

            if viewModel.hasMoreResults {
                Button("Show More (\(viewModel.totalMatchedCount - viewModel.filteredResults.count) remaining)") {
                    viewModel.loadMoreResults()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.bottom, 16)
            }
        }
        .onKeyPress(.space) {
            if !viewModel.selectedFiles.isEmpty {
                viewModel.quickLookSelected()
                return .handled
            }
            return .ignored
        }
    }
}

private struct GalleryCard: View {
    let item: SearchResultItem
    let isSelected: Bool
    let isPinned: Bool
    @State private var thumbnail: NSImage?

    var body: some View {
        let file = item.file
        let tint = file.category.map(StrataTheme.color(for:)) ?? .accentColor

        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.secondary.opacity(0.08))
                    .frame(height: 110)
                    .overlay {
                        if let thumbnail {
                            Image(nsImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .padding(6)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        } else {
                            Image(nsImage: IconCache.shared.icon(
                                forExtension: file.fileExtension,
                                utTypeIdentifier: file.utTypeIdentifier,
                                isPackage: file.isPackage
                            ))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 44, height: 44)
                        }
                    }

                HStack(spacing: 4) {
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .padding(4)
                            .background(.ultraThinMaterial, in: Circle())
                            .foregroundStyle(.yellow)
                    }
                    if let match = item.fuzzyMatch {
                        Text("\(Int((match.score * 100).rounded()))%")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(tint.opacity(0.88), in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .padding(6)
            }

            if let ranges = item.fuzzyMatch?.nameHighlightRanges, !ranges.isEmpty {
                HighlightedText(
                    text: file.name,
                    ranges: ranges,
                    highlightColor: tint,
                    baseFont: .callout.weight(.medium)
                )
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(file.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Text(file.classification.codeLanguage ?? file.effectiveExtension.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tint)
                Spacer()
                Text(StrataTheme.formatBytes(file.size))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.18), lineWidth: isSelected ? 2 : 1)
        )
        .task(id: file.path) {
            if let cached = ThumbnailCache.shared.cachedImage(for: file.url, maxPixelSize: 180) {
                thumbnail = cached
            } else if shouldLoadRichThumbnail(file: file) {
                thumbnail = await ThumbnailCache.shared.loadThumbnail(for: file.url, size: CGSize(width: 180, height: 135))
            }
        }
    }

    private func shouldLoadRichThumbnail(file: IndexedFile) -> Bool {
        file.category == .images || file.category == .video || file.effectiveExtension == "pdf"
    }
}
