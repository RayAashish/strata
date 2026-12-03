import AppKit
import Foundation
import Observation
import StrataCore

public struct ToastMessage: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let title: String
    public let systemImage: String
    public let isError: Bool

    public init(title: String, systemImage: String = "checkmark.circle.fill", isError: Bool = false) {
        self.title = title
        self.systemImage = systemImage
        self.isError = isError
    }
}

@Observable
@MainActor
public final class StrataViewModel {
    // MARK: - Persisted Configuration
    public var config: StrataAppConfiguration

    // MARK: - Indexed File Store
    public private(set) var allIndexedFiles: [IndexedFile] = []
    public private(set) var filesByID: [UUID: IndexedFile] = [:]
    public private(set) var filteredResults: [SearchResultItem] = []

    // MARK: - Navigation & Filter State
    public var selectedScope: SidebarScope = .allFiles {
        didSet {
            if case .smartFilter(let id) = selectedScope,
               let preset = config.smartFilters.first(where: { $0.id == id }) {
                var merged = preset.criteria
                merged.query = filterCriteria.query
                merged.sensitivity = filterCriteria.sensitivity
                merged.searchScope = filterCriteria.searchScope
                filterCriteria = merged
            } else if oldValue != selectedScope {
                // Keep search text, reset ephemeral category-only filters when switching categories
                filterCriteria.selectedExtensions.removeAll()
                filterCriteria.selectedFormatGroups.removeAll()
                filterCriteria.selectedCodeLanguages.removeAll()
                filterCriteria.allowedCategoriesInAll.removeAll()
            }
            recomputeResults()
        }
    }

    public var filterCriteria: FilterCriteria = FilterCriteria() {
        didSet {
            scheduleRecomputeResults()
        }
    }

    public var autoPrioritizeFuzzyScore: Bool = true {
        didSet { recomputeResults() }
    }

    // MARK: - Selection & Inspector
    public var selectedFileIDs: Set<UUID> = [] {
        didSet {
            let urls = selectedFiles.map(\.url)
            QuickLookCoordinator.shared.updateSelection(urls)
        }
    }

    public var showInspector: Bool = true

    // MARK: - Scanning & Live Watching
    public private(set) var isScanning: Bool = false
    public private(set) var scanProgress: ScanProgress?
    public private(set) var scanWarnings: [ScanWarning] = []
    public private(set) var lastScanSummary: String?

    // MARK: - Trash & Undo
    public var pendingTrashFiles: [IndexedFile] = []
    public var showTrashConfirmation: Bool = false
    public private(set) var undoTrashStack: [[TrashedFileRecord]] = []

    // MARK: - Insights & Duplicates
    public private(set) var insightsSummary: StorageInsightsSummary?
    public private(set) var duplicateGroups: [DuplicateGroup] = []
    public private(set) var isScanningDuplicates: Bool = false
    public private(set) var duplicateScanProgress: Double = 0

    // MARK: - UI Sheets & Focus Triggers
    public var showCodeLanguagesSheet: Bool = false
    public var showInsightsSheet: Bool = false
    public var showSmartFilterSheet: Bool = false
    public var focusSearchNonce: Int = 0
    public var toast: ToastMessage?

    // MARK: - Aggregates for Sidebar & Filter Pickers
    public private(set) var categoryCounts: [FileCategory: Int] = [:]
    public private(set) var categoryBytes: [FileCategory: Int64] = [:]
    public private(set) var totalClassifiedCount: Int = 0
    public private(set) var totalClassifiedBytes: Int64 = 0
    public private(set) var availableExtensionsInScope: [(ext: String, count: Int)] = []
    public private(set) var availableCodeTagsInScope: [(tag: String, count: Int)] = []
    public private(set) var availableFoldersInScope: [String] = []
    public private(set) var allKnownTags: [String] = []

    // MARK: - Services
    private let configStore: ConfigStore
    private let scanner = FileScanner()
    private let queryEngine = FileQueryEngine()
    private let insightsEngine = StorageInsightsEngine()
    private let duplicateDetector = DuplicateDetector()
    private let folderWatcher = FolderWatcher()

    private var activeScanTask: Task<Void, Never>?
    private var activeDuplicateTask: Task<Void, Never>?
    private var filterDebounceTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?

    public init(configStore: ConfigStore = ConfigStore()) {
        self.configStore = configStore
        let loaded = configStore.load()
        self.config = loaded
        self.filterCriteria.sensitivity = loaded.defaultSensitivity
        refreshGlobalTagIndex()
        startWatcherIfNeeded()
        if !loaded.rootFolderPaths.isEmpty {
            rescan(incremental: false)
        }
    }

    // MARK: - Computed Properties

    public var currentSortPreference: CategorySortPreference {
        if case .smartFilter(let id) = selectedScope,
           let preset = config.smartFilters.first(where: { $0.id == id }) {
            return config.sortPreferencesByScope[selectedScope.sortPreferenceKey] ?? preset.sortPreference
        }
        return config.sortPreferencesByScope[selectedScope.sortPreferenceKey] ?? CategorySortPreference()
    }

    public var selectedFiles: [IndexedFile] {
        filteredResults.compactMap { selectedFileIDs.contains($0.file.id) ? $0.file : nil }
    }

    public var primarySelectedResult: SearchResultItem? {
        guard let firstID = selectedFileIDs.first else { return nil }
        return filteredResults.first(where: { $0.file.id == firstID })
    }

    public var rootFolderURLs: [URL] {
        config.rootFolderPaths.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    public var canUndoTrash: Bool { !undoTrashStack.isEmpty }

    // MARK: - Root Folders & Scanning

    public func pickAndAddFolders() {
        let picked = FileActionsService.shared.pickFolders()
        addFolderURLs(picked)
    }

    public func addFolderURLs(_ urls: [URL]) {
        var added = false
        for url in urls {
            var isDir: ObjCBool = false
            let path = url.standardizedFileURL.path
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            if !config.rootFolderPaths.contains(path) {
                config.rootFolderPaths.append(path)
                added = true
            }
        }
        if added {
            persistConfig()
            startWatcherIfNeeded()
            rescan(incremental: true)
        }
    }

    public func removeRootFolder(_ path: String) {
        config.rootFolderPaths.removeAll { $0 == path }
        persistConfig()
        startWatcherIfNeeded()
        if config.rootFolderPaths.isEmpty {
            cancelScan()
            allIndexedFiles = []
            filesByID = [:]
            recomputeAggregates()
            recomputeResults()
        } else {
            rescan(incremental: false)
        }
    }

    public func rescan(incremental: Bool = true) {
        let roots = rootFolderURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !roots.isEmpty else {
            allIndexedFiles = []
            filesByID = [:]
            recomputeAggregates()
            recomputeResults()
            return
        }

        activeScanTask?.cancel()
        isScanning = true
        scanWarnings = []

        let previousMap: [String: IndexedFile]
        if incremental {
            previousMap = Dictionary(uniqueKeysWithValues: allIndexedFiles.map { ($0.path, $0) })
        } else {
            previousMap = [:]
        }

        let classifier = FileClassifier(codeConfiguration: config.codeConfiguration)
        let prefs = config.scannerPreferences

        activeScanTask = Task { [weak self] in
            guard let self else { return }
            let outcome = await self.scanner.scan(
                roots: roots,
                classifier: classifier,
                preferences: prefs,
                previousFilesByPath: previousMap
            ) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.scanProgress = progress
                }
            }

            guard !Task.isCancelled else { return }
            self.allIndexedFiles = outcome.files
            self.filesByID = Dictionary(uniqueKeysWithValues: outcome.files.map { ($0.id, $0) })
            self.scanWarnings = outcome.warnings
            self.isScanning = false
            self.scanProgress = nil
            self.duplicateGroups = []

            let formattedTime = String(format: "%.2fs", outcome.durationSeconds)
            if outcome.reusedIncrementalCount > 0 {
                self.lastScanSummary = "Indexed \(outcome.files.count) files in \(formattedTime) (\(outcome.reusedIncrementalCount) unchanged cached)"
            } else {
                self.lastScanSummary = "Indexed \(outcome.files.count) files in \(formattedTime)"
            }

            self.recomputeAggregates()
            self.recomputeResults()
            self.insightsSummary = self.insightsEngine.summarize(files: self.allIndexedFiles)
        }
    }

    public func cancelScan() {
        activeScanTask?.cancel()
        activeScanTask = nil
        isScanning = false
        scanProgress = nil
        showToast("Scan cancelled", systemImage: "stop.circle")
    }

    // MARK: - Live FSEvents Watching

    public func startWatcherIfNeeded() {
        guard config.scannerPreferences.watchFolderLiveUpdates, !rootFolderURLs.isEmpty else {
            folderWatcher.stop()
            return
        }
        folderWatcher.start(watching: rootFolderURLs, debounceInterval: 0.55) { [weak self] changedPaths in
            Task { @MainActor [weak self] in
                guard let self, !self.isScanning else { return }
                let ignoredNames = self.config.scannerPreferences.skippedDirectoryNames
                let shouldIgnore = self.config.scannerPreferences.skipHeavyBuildDirectories &&
                    changedPaths.allSatisfy { path in
                        let components = path.split(separator: "/").map(String.init)
                        return components.contains(where: { ignoredNames.contains($0) })
                    }
                if !shouldIgnore {
                    self.rescan(incremental: true)
                }
            }
        }
    }

    // MARK: - Code Rules & Reclassification

    public func updateCodeConfiguration(_ updated: CodeExtensionConfiguration) {
        config.codeConfiguration = updated
        persistConfig()
        reclassifyAllInMemory()
    }

    public func reclassifyAllInMemory() {
        let classifier = FileClassifier(codeConfiguration: config.codeConfiguration)
        allIndexedFiles = allIndexedFiles.map { classifier.reclassify($0) }
        filesByID = Dictionary(uniqueKeysWithValues: allIndexedFiles.map { ($0.id, $0) })
        recomputeAggregates()
        recomputeResults()
        insightsSummary = insightsEngine.summarize(files: allIndexedFiles)
    }

    // MARK: - Sorting & Filtering

    public func setSortField(_ field: SortField) {
        var pref = currentSortPreference
        if pref.field == field {
            pref.ascending.toggle()
        } else {
            pref.field = field
            pref.ascending = field.defaultAscending
        }
        config.sortPreferencesByScope[selectedScope.sortPreferenceKey] = pref
        persistConfig()
        recomputeResults()
    }

    public func toggleSortDirection() {
        var pref = currentSortPreference
        pref.ascending.toggle()
        config.sortPreferencesByScope[selectedScope.sortPreferenceKey] = pref
        persistConfig()
        recomputeResults()
    }

    public func resetFilters() {
        filterCriteria.resetFiltersKeepingQuery()
    }

    public func triggerSearchFocus() {
        focusSearchNonce += 1
    }

    // MARK: - Pinning & Tagging

    public func isPinned(_ file: IndexedFile) -> Bool {
        config.pinnedFilePaths.contains(file.path)
    }

    public func togglePin(_ file: IndexedFile) {
        if config.pinnedFilePaths.contains(file.path) {
            config.pinnedFilePaths.remove(file.path)
        } else {
            config.pinnedFilePaths.insert(file.path)
        }
        persistConfig()
        recomputeResults()
    }

    public func batchPin(_ files: [IndexedFile], pin: Bool) {
        for file in files {
            if pin {
                config.pinnedFilePaths.insert(file.path)
            } else {
                config.pinnedFilePaths.remove(file.path)
            }
        }
        persistConfig()
        recomputeResults()
    }

    public func tags(for file: IndexedFile) -> [String] {
        config.fileTagsByPath[file.path] ?? []
    }

    public func addTag(_ rawTag: String, to files: [IndexedFile]) {
        let tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return }
        for file in files {
            var current = config.fileTagsByPath[file.path] ?? []
            if !current.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
                current.append(tag)
                config.fileTagsByPath[file.path] = current
            }
        }
        refreshGlobalTagIndex()
        persistConfig()
        recomputeResults()
    }

    public func removeTag(_ tag: String, from file: IndexedFile) {
        guard var current = config.fileTagsByPath[file.path] else { return }
        current.removeAll { $0 == tag }
        if current.isEmpty {
            config.fileTagsByPath.removeValue(forKey: file.path)
        } else {
            config.fileTagsByPath[file.path] = current
        }
        refreshGlobalTagIndex()
        persistConfig()
        recomputeResults()
    }

    // MARK: - Smart Filters

    public func saveCurrentAsSmartFilter(name: String, iconName: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var criteriaCopy = filterCriteria
        criteriaCopy.query = ""
        let preset = SmartFilterPreset(
            name: trimmed,
            iconName: iconName,
            targetCategory: selectedScope.category,
            criteria: criteriaCopy,
            sortPreference: currentSortPreference
        )
        config.smartFilters.append(preset)
        persistConfig()
        selectedScope = .smartFilter(preset.id)
        showToast("Saved Smart Filter \"\(trimmed)\"", systemImage: "bookmark.fill")
    }

    public func deleteSmartFilter(_ id: UUID) {
        config.smartFilters.removeAll { $0.id == id }
        if case .smartFilter(let current) = selectedScope, current == id {
            selectedScope = .allFiles
        }
        persistConfig()
    }

    // MARK: - Safe File Operations & Trash + Undo

    public func requestTrash(_ files: [IndexedFile]) {
        guard !files.isEmpty else { return }
        pendingTrashFiles = files
        showTrashConfirmation = true
    }

    public func confirmMoveToTrash() {
        let targets = pendingTrashFiles
        pendingTrashFiles = []
        showTrashConfirmation = false
        guard !targets.isEmpty else { return }

        do {
            let records = try FileActionsService.shared.moveToTrash(targets)
            if !records.isEmpty {
                undoTrashStack.append(records)
                let trashedPaths = Set(records.map(\.originalURL.path))
                allIndexedFiles.removeAll { trashedPaths.contains($0.path) }
                filesByID = Dictionary(uniqueKeysWithValues: allIndexedFiles.map { ($0.id, $0) })
                selectedFileIDs.subtract(targets.map(\.id))
                recomputeAggregates()
                recomputeResults()
                insightsSummary = insightsEngine.summarize(files: allIndexedFiles)
                duplicateGroups = duplicateGroups.compactMap { group in
                    let remaining = group.files.filter { !trashedPaths.contains($0.path) }
                    return remaining.count >= 2 ? DuplicateGroup(sha256: group.sha256, fileSize: group.fileSize, files: remaining) : nil
                }
                showToast("Moved \(records.count) item(s) to Trash (⌘Z to Undo)", systemImage: "trash")
            }
        } catch {
            showToast("Move to Trash failed: \(error.localizedDescription)", systemImage: "exclamationmark.triangle", isError: true)
        }
    }

    public func undoLastTrash() {
        guard let latestBatch = undoTrashStack.popLast() else { return }
        do {
            let restored = try FileActionsService.shared.restoreFromTrash(latestBatch)
            showToast("Restored \(restored) item(s) from Trash", systemImage: "arrow.uturn.backward.circle.fill")
            rescan(incremental: true)
        } catch {
            showToast("Restore failed: \(error.localizedDescription)", systemImage: "exclamationmark.triangle", isError: true)
        }
    }

    public func quickLookSelected() {
        let urls = selectedFiles.map(\.url)
        QuickLookCoordinator.shared.togglePreview(for: urls)
    }

    public func selectAllVisible() {
        selectedFileIDs = Set(filteredResults.map(\.file.id))
    }

    // MARK: - Duplicate Scanner

    public func runDuplicateScan() {
        activeDuplicateTask?.cancel()
        isScanningDuplicates = true
        duplicateScanProgress = 0
        let snapshot = allIndexedFiles

        activeDuplicateTask = Task { [weak self] in
            guard let self else { return }
            let groups = await self.duplicateDetector.findDuplicates(in: snapshot) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.duplicateScanProgress = progress
                }
            }
            guard !Task.isCancelled else { return }
            self.duplicateGroups = groups
            self.isScanningDuplicates = false
            self.duplicateScanProgress = 1.0
        }
    }

    // MARK: - Preferences

    public func updateAppearance(_ mode: AppAppearanceMode) {
        config.appearanceMode = mode
        persistConfig()
    }

    public func updateResultDisplayMode(_ mode: ResultDisplayMode) {
        config.resultDisplayMode = mode
        persistConfig()
    }

    public func updateScannerPreferences(_ prefs: ScannerPreferences) {
        let needsWatcherRestart = prefs.watchFolderLiveUpdates != config.scannerPreferences.watchFolderLiveUpdates
        config.scannerPreferences = prefs
        persistConfig()
        if needsWatcherRestart {
            startWatcherIfNeeded()
        }
    }

    public func persistConfig() {
        try? configStore.save(config)
    }

    public func showToast(_ title: String, systemImage: String = "checkmark.circle.fill", isError: Bool = false) {
        toastDismissTask?.cancel()
        toast = ToastMessage(title: title, systemImage: systemImage, isError: isError)
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: - Internal Recomputation

    private func scheduleRecomputeResults() {
        filterDebounceTask?.cancel()
        if allIndexedFiles.count > 8_000 && !filterCriteria.query.isEmpty {
            filterDebounceTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(45))
                guard !Task.isCancelled else { return }
                self?.recomputeResults()
            }
        } else {
            recomputeResults()
        }
    }

    private func recomputeResults() {
        filteredResults = queryEngine.execute(
            files: allIndexedFiles,
            scope: selectedScope,
            criteria: filterCriteria,
            sortPreference: currentSortPreference,
            pinnedPaths: config.pinnedFilePaths,
            tagsByPath: config.fileTagsByPath,
            smartFilters: config.smartFilters,
            autoPrioritizeFuzzyScore: autoPrioritizeFuzzyScore
        )
        recomputeScopeFacets()
    }

    private func recomputeAggregates() {
        var counts: [FileCategory: Int] = [:]
        var bytes: [FileCategory: Int64] = [:]
        var totalCount = 0
        var totalSize: Int64 = 0

        for file in allIndexedFiles {
            guard let cat = file.category else { continue }
            counts[cat, default: 0] += 1
            bytes[cat, default: 0] += file.size
            totalCount += 1
            totalSize += file.size
        }

        categoryCounts = counts
        categoryBytes = bytes
        totalClassifiedCount = totalCount
        totalClassifiedBytes = totalSize
    }

    private func recomputeScopeFacets() {
        var extCounts: [String: Int] = [:]
        var codeTagCounts: [String: Int] = [:]
        var folderSet: Set<String> = []

        for file in allIndexedFiles {
            switch selectedScope {
            case .category(let cat) where file.category != cat:
                continue
            case .pinned where !config.pinnedFilePaths.contains(file.path):
                continue
            case .allFiles where file.category == nil && !filterCriteria.includeUnclassifiedInAll:
                continue
            default:
                break
            }

            if !file.effectiveExtension.isEmpty {
                extCounts[file.effectiveExtension, default: 0] += 1
            }
            for tag in file.classification.codeTags {
                codeTagCounts[tag, default: 0] += 1
            }
            folderSet.insert(file.parentDirectory)
        }

        availableExtensionsInScope = extCounts
            .map { ($0.key, $0.value) }
            .sorted {
                if $0.1 != $1.1 { return $0.1 > $1.1 }
                return $0.0 < $1.0
            }

        availableCodeTagsInScope = codeTagCounts
            .map { ($0.key, $0.value) }
            .sorted {
                if $0.1 != $1.1 { return $0.1 > $1.1 }
                return $0.0 < $1.0
            }

        availableFoldersInScope = Array(folderSet).sorted()
    }

    private func refreshGlobalTagIndex() {
        let tags = Set(config.fileTagsByPath.values.flatMap { $0 })
        allKnownTags = Array(tags).sorted()
    }
}
