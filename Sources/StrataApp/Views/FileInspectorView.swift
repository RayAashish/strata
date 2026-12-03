import SwiftUI
import StrataCore

public struct FileInspectorView: View {
    @Bindable var viewModel: StrataViewModel

    @State private var thumbnail: NSImage?
    @State private var textSnippet: String?
    @State private var compatibleApps: [InstalledAppChoice] = []
    @State private var newTagText: String = ""

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        if let result = viewModel.primarySelectedResult {
            inspectorContent(for: result)
        } else {
            ContentUnavailableView(
                "No File Selected",
                systemImage: "sidebar.right",
                description: Text("Select a file to inspect classification metadata, preview thumbnails or code snippets, manage tags, and run quick actions.")
            )
        }
    }

    @ViewBuilder
    private func inspectorContent(for result: SearchResultItem) -> some View {
        let file = result.file
        let tint = file.category.map(StrataTheme.color(for:)) ?? .secondary

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header Preview Card
                VStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.secondary.opacity(0.08))
                            .frame(height: 150)

                        if let thumbnail {
                            Image(nsImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 136)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 64, height: 64)
                        }
                    }

                    Text(file.name)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)

                    HStack(spacing: 6) {
                        if let cat = file.category {
                            Label(cat.displayName, systemImage: cat.systemImage)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .foregroundStyle(tint)
                                .background(tint.opacity(0.14), in: Capsule())
                        }
                        if let lang = file.classification.codeLanguage {
                            Text(lang)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .foregroundStyle(.white)
                                .background(tint, in: Capsule())
                        } else if let group = file.classification.formatGroup {
                            Text(group.displayName)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.14), in: Capsule())
                        }
                    }
                }

                // Quick Actions Toolbar
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            QuickLookCoordinator.shared.togglePreview(for: [file.url])
                        } label: {
                            Label("Quick Look", systemImage: "eye")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button {
                            FileActionsService.shared.openWithDefaultApp(file.url)
                        } label: {
                            Label("Open", systemImage: "arrow.up.forward.app")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    HStack(spacing: 8) {
                        Button {
                            FileActionsService.shared.revealInFinder([file.url])
                        } label: {
                            Label("Finder", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            FileActionsService.shared.copyPaths([file.url])
                            viewModel.showToast("Copied file path")
                        } label: {
                            Label("Copy Path", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    HStack(spacing: 8) {
                        Menu {
                            if compatibleApps.isEmpty {
                                Text("No apps registered")
                            } else {
                                ForEach(compatibleApps) { app in
                                    Button(app.name) {
                                        FileActionsService.shared.open([file.url], withApplicationAt: app.url)
                                    }
                                }
                            }
                        } label: {
                            Label("Open With...", systemImage: "app.dashed")
                                .frame(maxWidth: .infinity)
                        }
                        .controlSize(.small)

                        Button {
                            viewModel.togglePin(file)
                        } label: {
                            Label(viewModel.isPinned(file) ? "Pinned" : "Pin", systemImage: viewModel.isPinned(file) ? "pin.slash" : "pin")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(viewModel.isPinned(file) ? .yellow : nil)
                    }
                }

                // Fuzzy Score Breakdown (when active)
                if let match = result.fuzzyMatch {
                    GroupBox("Fuzzy Match Score") {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(match.kind.badgeTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(tint)
                                Spacer()
                                Text("\(Int((match.score * 100).rounded()))% relevance")
                                    .font(.caption.monospacedDigit())
                            }
                            ProgressView(value: match.score, total: 1.0)
                                .tint(tint)
                        }
                        .padding(.top, 4)
                    }
                }

                // Inline Text / Code Preview Snippet (for text/code/config files)
                if let snippet = textSnippet, !snippet.isEmpty {
                    GroupBox("Preview Snippet") {
                        ScrollView(.horizontal, showsIndicators: true) {
                            Text(snippet)
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 150)
                        .padding(.top, 4)
                    }
                }

                // Tags Section
                GroupBox("Tags") {
                    VStack(alignment: .leading, spacing: 8) {
                        let tags = viewModel.tags(for: file)
                        if !tags.isEmpty {
                            FlowTagsRow(tags: tags) { tag in
                                viewModel.removeTag(tag, from: file)
                            }
                        }
                        HStack {
                            TextField("Add tag (e.g. Review, Important)...", text: $newTagText)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit {
                                    viewModel.addTag(newTagText, to: [file])
                                    newTagText = ""
                                }
                            Button("Add") {
                                viewModel.addTag(newTagText, to: [file])
                                newTagText = ""
                            }
                            .disabled(newTagText.trimmingCharacters(in: .whitespaces).isEmpty)
                            .controlSize(.small)
                        }
                    }
                    .padding(.top, 4)
                }

                // Metadata Table
                GroupBox("File Details") {
                    VStack(alignment: .leading, spacing: 8) {
                        detailRow("Size", "\(StrataTheme.formatBytes(file.size)) (\(file.size) bytes)")
                        detailRow("Extension", file.effectiveExtension.isEmpty ? "None" : ".\(file.effectiveExtension)")
                        detailRow("Modified", Self.dateFormatter.string(from: file.dateModified))
                        detailRow("Created", Self.dateFormatter.string(from: file.dateCreated))
                        detailRow("Rule", file.classification.reason)
                        if let uti = file.utTypeIdentifier {
                            detailRow("UTType", uti)
                        }
                        if !file.classification.codeTags.isEmpty {
                            detailRow("Languages", file.classification.codeTags.joined(separator: ", "))
                        }
                        detailRow("Folder", file.parentDirectory)
                    }
                    .padding(.top, 4)
                }

                // Safe Move to Trash
                Button(role: .destructive) {
                    viewModel.requestTrash([file])
                } label: {
                    Label("Move to Trash", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            .padding(14)
        }
        .task(id: file.path) {
            thumbnail = await ThumbnailCache.shared.loadThumbnail(for: file.url, size: CGSize(width: 280, height: 190))
            textSnippet = await Self.loadTextSnippetIfApplicable(file: file)
            compatibleApps = FileActionsService.shared.compatibleApplications(for: file.url)
        }
    }

    @ViewBuilder
    private func detailRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption)
                .textSelection(.enabled)
                .lineLimit(3)
        }
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .medium
        return df
    }()

    private nonisolated static func loadTextSnippetIfApplicable(file: IndexedFile) async -> String? {
        let textFriendly = file.category == .code ||
            file.classification.formatGroup == .docWordText ||
            file.classification.formatGroup == .docStructuredConfig
        guard textFriendly, file.size > 0, file.size < 2_000_000, !file.isPackage else { return nil }
        guard let handle = try? FileHandle(forReadingFrom: file.url),
              let data = try? handle.read(upToCount: 4_096) else {
            return nil
        }
        try? handle.close()
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        return text.split(separator: "\n", omittingEmptySubsequences: false).prefix(24).joined(separator: "\n")
    }
}

private struct FlowTagsRow: View {
    let tags: [String]
    let onRemove: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    HStack(spacing: 4) {
                        Text(tag)
                            .font(.caption)
                        Button {
                            onRemove(tag)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
            }
        }
    }
}
