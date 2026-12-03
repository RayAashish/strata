import SwiftUI
import StrataCore

public struct InsightsAndDuplicatesSheet: View {
    @Bindable var viewModel: StrataViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: Int = 0
    @State private var selectedDuplicateIDs: Set<UUID> = []

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Section", selection: $selectedTab) {
                    Text("Storage Insights").tag(0)
                    Text("Duplicate Finder").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 300)

                Spacer()

                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()

            Divider()

            if selectedTab == 0 {
                insightsView
            } else {
                duplicatesView
            }
        }
        .frame(minWidth: 780, minHeight: 560)
    }

    @ViewBuilder
    private var insightsView: some View {
        if let summary = viewModel.insightsSummary, summary.totalFiles > 0 {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        statCard("Indexed Files", "\(summary.totalFiles)", icon: "doc.on.doc.fill", tint: .accentColor)
                        statCard("Classified", "\(summary.classifiedFiles)", icon: "checkmark.seal.fill", tint: .green)
                        statCard("Total Storage", StrataTheme.formatBytes(summary.totalBytes), icon: "externaldrive.fill", tint: .purple)
                    }

                    // Proportional Distribution Bar
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Storage Distribution by Category")
                            .font(.headline)
                        GeometryReader { geo in
                            HStack(spacing: 2) {
                                ForEach(summary.categoryBreakdown) { catSummary in
                                    let ratio = summary.totalBytes > 0 ? CGFloat(catSummary.totalBytes) / CGFloat(summary.totalBytes) : 0
                                    if ratio > 0.005 {
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(StrataTheme.color(for: catSummary.category))
                                            .frame(width: max(6, geo.size.width * ratio))
                                            .help("\(catSummary.category.displayName): \(StrataTheme.formatBytes(catSummary.totalBytes))")
                                    }
                                }
                            }
                        }
                        .frame(height: 18)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    // Category Breakdown Cards
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(summary.categoryBreakdown) { cat in
                            GroupBox {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Label(cat.category.displayName, systemImage: cat.category.systemImage)
                                            .font(.headline)
                                            .foregroundStyle(StrataTheme.color(for: cat.category))
                                        Spacer()
                                        Text("\(cat.fileCount) files · \(StrataTheme.formatBytes(cat.totalBytes))")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    if cat.topExtensions.isEmpty {
                                        Text("No files in this category")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    } else {
                                        ForEach(cat.topExtensions.prefix(5)) { extStat in
                                            HStack {
                                                Text(".\(extStat.ext)")
                                                    .font(.caption.monospaced())
                                                Spacer()
                                                Text("\(extStat.fileCount) · \(StrataTheme.formatBytes(extStat.totalBytes))")
                                                    .font(.caption.monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                                .padding(4)
                            }
                        }
                    }

                    // Largest Files Table
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Largest Files")
                            .font(.headline)
                        ForEach(summary.largestFiles.prefix(15)) { file in
                            HStack {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                                    .resizable()
                                    .frame(width: 20, height: 20)
                                VStack(alignment: .leading) {
                                    Text(file.name)
                                        .font(.callout)
                                        .lineLimit(1)
                                    Text(file.relativePath)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(StrataTheme.formatBytes(file.size))
                                    .font(.callout.monospacedDigit().weight(.semibold))
                                Button("Reveal") {
                                    FileActionsService.shared.revealInFinder([file.url])
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                                Button(role: .destructive) {
                                    viewModel.requestTrash([file])
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                            .padding(.vertical, 4)
                            Divider()
                        }
                    }
                }
                .padding()
            }
        } else {
            ContentUnavailableView(
                "No Storage Insights Yet",
                systemImage: "chart.pie",
                description: Text("Add and scan a folder to view category breakdowns and largest files.")
            )
        }
    }

    @ViewBuilder
    private var duplicatesView: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    selectedDuplicateIDs.removeAll()
                    viewModel.runDuplicateScan()
                } label: {
                    Label("Scan Exact Duplicates (SHA-256)", systemImage: "doc.on.doc.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isScanningDuplicates || viewModel.allIndexedFiles.isEmpty)

                if viewModel.isScanningDuplicates {
                    ProgressView(value: viewModel.duplicateScanProgress)
                        .frame(width: 160)
                }

                Spacer()

                if !viewModel.duplicateGroups.isEmpty {
                    Button("Keep Oldest (Select Extras)") {
                        var picks = Set<UUID>()
                        for group in viewModel.duplicateGroups {
                            for file in group.files.dropFirst() {
                                picks.insert(file.id)
                            }
                        }
                        selectedDuplicateIDs = picks
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        let targets = viewModel.duplicateGroups.flatMap { group -> [IndexedFile] in
                            let chosen = group.files.filter { selectedDuplicateIDs.contains($0.id) }
                            // Safety guard: always keep at least 1 copy in every duplicate group!
                            if chosen.count >= group.files.count {
                                return Array(chosen.dropFirst())
                            }
                            return chosen
                        }
                        viewModel.requestTrash(targets)
                        selectedDuplicateIDs.removeAll()
                    } label: {
                        Label("Trash Selected (\(selectedDuplicateIDs.count))", systemImage: "trash")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(selectedDuplicateIDs.isEmpty)
                }
            }
            .padding(.horizontal)
            .padding(.top, 12)

            if viewModel.duplicateGroups.isEmpty {
                Spacer()
                ContentUnavailableView(
                    viewModel.isScanningDuplicates ? "Scanning Content Hashes..." : "No Duplicates Loaded",
                    systemImage: "checkmark.shield",
                    description: Text("Run a fast 3-stage size + partial hash + full SHA-256 scan to locate identical files safely.")
                )
                Spacer()
            } else {
                let totalWaste = viewModel.duplicateGroups.reduce(Int64(0)) { $0 + $1.wastedBytes }
                HStack {
                    Label("\(viewModel.duplicateGroups.count) duplicate clusters · \(StrataTheme.formatBytes(totalWaste)) reclaimable", systemImage: "exclamationmark.triangle")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("Safety guard: at least 1 copy is always preserved.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)

                List {
                    ForEach(viewModel.duplicateGroups) { group in
                        Section {
                            ForEach(group.files) { file in
                                let isSelected = selectedDuplicateIDs.contains(file.id)
                                HStack {
                                    Toggle(isOn: Binding(
                                        get: { isSelected },
                                        set: { checked in
                                            if checked {
                                                selectedDuplicateIDs.insert(file.id)
                                            } else {
                                                selectedDuplicateIDs.remove(file.id)
                                            }
                                        }
                                    )) {
                                        VStack(alignment: .leading) {
                                            Text(file.name)
                                                .font(.callout.weight(.medium))
                                            Text(file.relativePath)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .toggleStyle(.checkbox)

                                    Spacer()

                                    Button("Reveal") {
                                        FileActionsService.shared.revealInFinder([file.url])
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                            }
                        } header: {
                            Text("\(group.files.count) identical copies · \(StrataTheme.formatBytes(group.fileSize)) each (Wasted: \(StrataTheme.formatBytes(group.wastedBytes)))")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func statCard(_ title: String, _ value: String, icon: String, tint: Color) -> some View {
        GroupBox {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(tint)
                VStack(alignment: .leading) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.title3.bold().monospacedDigit())
                }
                Spacer()
            }
            .padding(6)
        }
    }
}
