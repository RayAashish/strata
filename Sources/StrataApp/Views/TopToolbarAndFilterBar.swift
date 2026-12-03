import SwiftUI
import StrataCore

public struct TopToolbarAndFilterBar: View {
    @Bindable var viewModel: StrataViewModel
    @FocusState private var searchFocused: Bool

    @State private var showSizePopover = false
    @State private var showDatePopover = false
    @State private var showPathPopover = false
    @State private var minSizeMBText = ""
    @State private var maxSizeMBText = ""

    public init(viewModel: StrataViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 8) {
            // Primary Fuzzy Search + Sensitivity + Scope Bar
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Fuzzy search files, acronyms (pms), typos, or paths (src/auth)...", text: $viewModel.filterCriteria.query)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .onExitCommand {
                            if !viewModel.filterCriteria.query.isEmpty {
                                viewModel.filterCriteria.query = ""
                            }
                        }

                    if !viewModel.filterCriteria.query.isEmpty {
                        Button {
                            viewModel.filterCriteria.query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(searchFocused ? Color.accentColor.opacity(0.65) : Color.secondary.opacity(0.18), lineWidth: 1)
                )

                Picker("Sensitivity", selection: $viewModel.filterCriteria.sensitivity) {
                    ForEach(FuzzySensitivity.allCases) { sens in
                        Text(sens.displayName).tag(sens)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 215)
                .help(viewModel.filterCriteria.sensitivity.description)

                Picker("Scope", selection: $viewModel.filterCriteria.searchScope) {
                    ForEach(SearchScope.allCases) { scope in
                        Text(scope.displayName).tag(scope)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 150)
            }

            // Secondary Rich Filtering + Sorting Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    extensionFilterMenu
                    categorySpecificFilterMenu
                    sizeFilterButton
                    dateFilterButton
                    pathFilterButton

                    Toggle(isOn: $viewModel.filterCriteria.includeHiddenFiles) {
                        Label("Hidden", systemImage: "eye")
                            .font(.caption)
                    }
                    .toggleStyle(.button)
                    .controlSize(.small)

                    if viewModel.selectedScope == .allFiles {
                        Toggle(isOn: $viewModel.filterCriteria.includeUnclassifiedInAll) {
                            Label("Unclassified", systemImage: "questionmark.folder")
                                .font(.caption)
                        }
                        .toggleStyle(.button)
                        .controlSize(.small)
                    }

                    if !viewModel.allKnownTags.isEmpty {
                        tagFilterMenu
                    }

                    if viewModel.filterCriteria.isActiveNonQueryFilter {
                        Button {
                            viewModel.resetFilters()
                        } label: {
                            Label("Reset", systemImage: "xmark.circle")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(.red)
                    }

                    Divider()
                        .frame(height: 18)
                        .padding(.horizontal, 2)

                    sortMenu

                    Button {
                        viewModel.toggleSortDirection()
                    } label: {
                        Image(systemName: viewModel.currentSortPreference.ascending ? "arrow.up" : "arrow.down")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help(viewModel.currentSortPreference.ascending ? "Ascending" : "Descending")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
        .onChange(of: viewModel.focusSearchNonce) { _, _ in
            searchFocused = true
        }
    }

    // MARK: - Sub-Menus

    @ViewBuilder
    private var extensionFilterMenu: some View {
        Menu {
            if !viewModel.filterCriteria.selectedExtensions.isEmpty {
                Button("Clear Extension Selection") {
                    viewModel.filterCriteria.selectedExtensions.removeAll()
                }
                Divider()
            }
            ForEach(viewModel.availableExtensionsInScope.prefix(35), id: \.ext) { item in
                let isSelected = viewModel.filterCriteria.selectedExtensions.contains(item.ext)
                Button {
                    if isSelected {
                        viewModel.filterCriteria.selectedExtensions.remove(item.ext)
                    } else {
                        viewModel.filterCriteria.selectedExtensions.insert(item.ext)
                    }
                } label: {
                    HStack {
                        Text(".\(item.ext) (\(item.count))")
                        if isSelected {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            let count = viewModel.filterCriteria.selectedExtensions.count
            Label(count == 0 ? "Extension" : "Ext (\(count))", systemImage: "doc.badge.gearshape")
                .font(.caption)
        }
        .menuStyle(.borderlessButton)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(viewModel.filterCriteria.selectedExtensions.isEmpty ? Color.secondary.opacity(0.10) : Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private var categorySpecificFilterMenu: some View {
        if let cat = viewModel.selectedScope.category {
            if cat == .code {
                Menu {
                    if !viewModel.filterCriteria.selectedCodeLanguages.isEmpty {
                        Button("All Languages") {
                            viewModel.filterCriteria.selectedCodeLanguages.removeAll()
                        }
                        Divider()
                    }
                    ForEach(viewModel.availableCodeTagsInScope, id: \.tag) { item in
                        let selected = viewModel.filterCriteria.selectedCodeLanguages.contains(item.tag)
                        Button {
                            if selected {
                                viewModel.filterCriteria.selectedCodeLanguages.remove(item.tag)
                            } else {
                                viewModel.filterCriteria.selectedCodeLanguages.insert(item.tag)
                            }
                        } label: {
                            HStack {
                                Text("\(item.tag) (\(item.count))")
                                if selected { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    Divider()
                    Button("Configure Code Languages & Custom Rules...") {
                        viewModel.showCodeLanguagesSheet = true
                    }
                } label: {
                    let count = viewModel.filterCriteria.selectedCodeLanguages.count
                    Label(count == 0 ? "Language" : "Lang (\(count))", systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(viewModel.filterCriteria.selectedCodeLanguages.isEmpty ? Color.secondary.opacity(0.10) : Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
            } else {
                Menu {
                    if !viewModel.filterCriteria.selectedFormatGroups.isEmpty {
                        Button("All \(cat.displayName) Formats") {
                            viewModel.filterCriteria.selectedFormatGroups.removeAll()
                        }
                        Divider()
                    }
                    ForEach(cat.formatGroups) { group in
                        let selected = viewModel.filterCriteria.selectedFormatGroups.contains(group)
                        Button {
                            if selected {
                                viewModel.filterCriteria.selectedFormatGroups.remove(group)
                            } else {
                                viewModel.filterCriteria.selectedFormatGroups.insert(group)
                            }
                        } label: {
                            HStack {
                                Text(group.displayName)
                                if selected { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    let count = viewModel.filterCriteria.selectedFormatGroups.count
                    Label(count == 0 ? "Format Group" : "Group (\(count))", systemImage: "square.grid.2x2")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(viewModel.filterCriteria.selectedFormatGroups.isEmpty ? Color.secondary.opacity(0.10) : Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
            }
        } else if viewModel.selectedScope == .allFiles {
            Menu {
                if !viewModel.filterCriteria.allowedCategoriesInAll.isEmpty {
                    Button("All Categories") {
                        viewModel.filterCriteria.allowedCategoriesInAll.removeAll()
                    }
                    Divider()
                }
                ForEach(FileCategory.allCases) { cat in
                    let selected = viewModel.filterCriteria.allowedCategoriesInAll.contains(cat)
                    Button {
                        if selected {
                            viewModel.filterCriteria.allowedCategoriesInAll.remove(cat)
                        } else {
                            viewModel.filterCriteria.allowedCategoriesInAll.insert(cat)
                        }
                    } label: {
                        HStack {
                            Text(cat.displayName)
                            if selected { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                let count = viewModel.filterCriteria.allowedCategoriesInAll.count
                Label(count == 0 ? "Categories" : "Categories (\(count))", systemImage: "tray.full")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(viewModel.filterCriteria.allowedCategoriesInAll.isEmpty ? Color.secondary.opacity(0.10) : Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    @ViewBuilder
    private var sizeFilterButton: some View {
        Button {
            if let minB = viewModel.filterCriteria.customMinBytes {
                minSizeMBText = String(format: "%.2f", Double(minB) / 1_048_576.0)
            }
            if let maxB = viewModel.filterCriteria.customMaxBytes {
                maxSizeMBText = String(format: "%.2f", Double(maxB) / 1_048_576.0)
            }
            showSizePopover.toggle()
        } label: {
            Label(viewModel.filterCriteria.sizePreset == .any ? "Size" : viewModel.filterCriteria.sizePreset.displayName, systemImage: "internaldrive")
                .font(.caption)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(viewModel.filterCriteria.sizePreset == .any ? nil : .accentColor)
        .popover(isPresented: $showSizePopover) {
            VStack(alignment: .leading, spacing: 10) {
                Text("File Size Filter")
                    .font(.headline)
                Picker("Preset", selection: $viewModel.filterCriteria.sizePreset) {
                    ForEach(FileSizePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .labelsHidden()

                if viewModel.filterCriteria.sizePreset == .custom {
                    HStack {
                        TextField("Min MB", text: $minSizeMBText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                        Text("to")
                        TextField("Max MB", text: $maxSizeMBText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 90)
                        Button("Apply") {
                            let minVal = Double(minSizeMBText).map { Int64($0 * 1_048_576.0) }
                            let maxVal = Double(maxSizeMBText).map { Int64($0 * 1_048_576.0) }
                            viewModel.filterCriteria.customMinBytes = minVal
                            viewModel.filterCriteria.customMaxBytes = maxVal
                        }
                    }
                }
            }
            .padding()
            .frame(width: 280)
        }
    }

    @ViewBuilder
    private var dateFilterButton: some View {
        let isActive = viewModel.filterCriteria.modifiedPreset != .any || viewModel.filterCriteria.createdPreset != .any
        Button {
            showDatePopover.toggle()
        } label: {
            Label(isActive ? "Dates Active" : "Date", systemImage: "calendar")
                .font(.caption)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(isActive ? .accentColor : nil)
        .popover(isPresented: $showDatePopover) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Date Modified")
                    .font(.headline)
                Picker("Modified", selection: $viewModel.filterCriteria.modifiedPreset) {
                    ForEach(DateRangePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .labelsHidden()
                if viewModel.filterCriteria.modifiedPreset == .custom {
                    DatePicker("From", selection: Binding(
                        get: { viewModel.filterCriteria.modifiedStartDate ?? Date().addingTimeInterval(-86_400 * 30) },
                        set: { viewModel.filterCriteria.modifiedStartDate = $0 }
                    ), displayedComponents: .date)
                    DatePicker("To", selection: Binding(
                        get: { viewModel.filterCriteria.modifiedEndDate ?? Date() },
                        set: { viewModel.filterCriteria.modifiedEndDate = $0 }
                    ), displayedComponents: .date)
                }

                Divider()
                Text("Date Created")
                    .font(.headline)
                Picker("Created", selection: $viewModel.filterCriteria.createdPreset) {
                    ForEach(DateRangePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .labelsHidden()
                if viewModel.filterCriteria.createdPreset == .custom {
                    DatePicker("From", selection: Binding(
                        get: { viewModel.filterCriteria.createdStartDate ?? Date().addingTimeInterval(-86_400 * 30) },
                        set: { viewModel.filterCriteria.createdStartDate = $0 }
                    ), displayedComponents: .date)
                    DatePicker("To", selection: Binding(
                        get: { viewModel.filterCriteria.createdEndDate ?? Date() },
                        set: { viewModel.filterCriteria.createdEndDate = $0 }
                    ), displayedComponents: .date)
                }
            }
            .padding()
            .frame(width: 280)
        }
    }

    @ViewBuilder
    private var pathFilterButton: some View {
        let active = !viewModel.filterCriteria.pathFilter.isEmpty || viewModel.filterCriteria.selectedFolderPath != nil
        Button {
            showPathPopover.toggle()
        } label: {
            Label(active ? "Folder Filtered" : "Folder / Path", systemImage: "folder")
                .font(.caption)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(active ? .accentColor : nil)
        .popover(isPresented: $showPathPopover) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Folder & Path Filter")
                    .font(.headline)
                TextField("Relative path contains (e.g. Sources/Models)", text: $viewModel.filterCriteria.pathFilter)
                    .textFieldStyle(.roundedBorder)

                Picker("Subfolder", selection: Binding<String?>(
                    get: { viewModel.filterCriteria.selectedFolderPath },
                    set: { viewModel.filterCriteria.selectedFolderPath = $0 }
                )) {
                    Text("All Indexed Folders").tag(String?.none)
                    ForEach(viewModel.availableFoldersInScope.prefix(60), id: \.self) { folder in
                        Text(URL(fileURLWithPath: folder).lastPathComponent + " — " + folder)
                            .tag(Optional(folder))
                    }
                }

                if active {
                    Button("Clear Folder Filter") {
                        viewModel.filterCriteria.pathFilter = ""
                        viewModel.filterCriteria.selectedFolderPath = nil
                    }
                    .controlSize(.small)
                }
            }
            .padding()
            .frame(width: 340)
        }
    }

    @ViewBuilder
    private var tagFilterMenu: some View {
        Menu {
            Button("All Tags") {
                viewModel.filterCriteria.requiredTag = nil
            }
            Divider()
            ForEach(viewModel.allKnownTags, id: \.self) { tag in
                Button {
                    viewModel.filterCriteria.requiredTag = tag
                } label: {
                    HStack {
                        Text(tag)
                        if viewModel.filterCriteria.requiredTag == tag {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Label(viewModel.filterCriteria.requiredTag ?? "Tags", systemImage: "tag")
                .font(.caption)
        }
        .menuStyle(.borderlessButton)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(viewModel.filterCriteria.requiredTag == nil ? Color.secondary.opacity(0.10) : Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private var sortMenu: some View {
        Menu {
            ForEach(SortField.allCases) { field in
                Button {
                    viewModel.setSortField(field)
                } label: {
                    HStack {
                        Text(field.displayName)
                        if viewModel.currentSortPreference.field == field {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
            Divider()
            Toggle("Auto-rank by Fuzzy Score while searching", isOn: $viewModel.autoPrioritizeFuzzyScore)
        } label: {
            Label("Sort: \(viewModel.currentSortPreference.field.displayName)", systemImage: "arrow.up.arrow.down")
                .font(.caption)
        }
        .menuStyle(.borderlessButton)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
    }
}
