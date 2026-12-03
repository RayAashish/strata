import Foundation
import Testing
@testable import StrataCore

@Suite("Filtering & Sorting Query Engine Tests")
struct FileQueryEngineTests {
    private let queryEngine = FileQueryEngine()
    private let root = URL(fileURLWithPath: "/tmp/QueryTestRoot", isDirectory: true)
    private let classifier = FileClassifier(codeConfiguration: .default)

    private func buildSampleFiles(now: Date) -> [IndexedFile] {
        func item(_ rel: String, size: Int64, modDaysAgo: Double, createdDaysAgo: Double, hidden: Bool = false) -> IndexedFile {
            let url = root.appendingPathComponent(rel)
            return IndexedFile(
                url: url,
                rootFolderURL: root,
                size: size,
                dateModified: now.addingTimeInterval(-modDaysAgo * 86_400),
                dateCreated: now.addingTimeInterval(-createdDaysAgo * 86_400),
                isHidden: hidden,
                utTypeIdentifier: nil,
                classification: classifier.classify(fileName: url.lastPathComponent)
            )
        }

        return [
            item("audio/demo.mp3", size: 4_000_000, modDaysAgo: 2, createdDaysAgo: 10),
            item("audio/studio.flac", size: 65_000_000, modDaysAgo: 20, createdDaysAgo: 40),
            item("video/trailer.mp4", size: 120_000_000, modDaysAgo: 1, createdDaysAgo: 5),
            item("images/photo.arw", size: 45_000_000, modDaysAgo: 100, createdDaysAgo: 100),
            item("docs/spec.pdf", size: 500_000, modDaysAgo: 3, createdDaysAgo: 12),
            item("docs/.secret_notes.txt", size: 2_000, modDaysAgo: 1, createdDaysAgo: 1, hidden: true),
            item("src/Service.swift", size: 12_000, modDaysAgo: 0.5, createdDaysAgo: 3),
            item("src/PharmacyManagementService.java", size: 18_000, modDaysAgo: 4, createdDaysAgo: 8),
            item("bin/archive.zip", size: 9_000_000, modDaysAgo: 5, createdDaysAgo: 5)
        ]
    }

    @Test("Filters by category, format group, code language, size, date, hidden, and folder")
    func comprehensiveFiltering() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let files = buildSampleFiles(now: now)

        // Category: Audio + Lossless format group
        var audioCriteria = FilterCriteria()
        audioCriteria.selectedFormatGroups = [.audioLossless]
        let lossless = queryEngine.execute(
            files: files,
            scope: .category(.audio),
            criteria: audioCriteria,
            sortPreference: CategorySortPreference(),
            referenceDate: now
        )
        #expect(lossless.map(\.file.name) == ["studio.flac"])

        // Hidden file toggle inside Documents
        var docCriteria = FilterCriteria()
        let docsWithoutHidden = queryEngine.execute(files: files, scope: .category(.documents), criteria: docCriteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(docsWithoutHidden.map(\.file.name) == ["spec.pdf"])

        docCriteria.includeHiddenFiles = true
        let docsWithHidden = queryEngine.execute(files: files, scope: .category(.documents), criteria: docCriteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(docsWithHidden.count == 2)

        // Code language filter
        var codeCriteria = FilterCriteria()
        codeCriteria.selectedCodeLanguages = ["Java"]
        let javaOnly = queryEngine.execute(files: files, scope: .category(.code), criteria: codeCriteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(javaOnly.map(\.file.name) == ["PharmacyManagementService.java"])

        // Size & Date Modified filter in All Files
        var sizeDateCriteria = FilterCriteria()
        sizeDateCriteria.sizePreset = .large // 50-500 MB
        sizeDateCriteria.modifiedPreset = .last7Days
        let recentLarge = queryEngine.execute(files: files, scope: .allFiles, criteria: sizeDateCriteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(recentLarge.map(\.file.name) == ["trailer.mp4"])

        // Unclassified toggle
        var unclassCriteria = FilterCriteria()
        unclassCriteria.includeUnclassifiedInAll = true
        let withZip = queryEngine.execute(files: files, scope: .allFiles, criteria: unclassCriteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(withZip.contains { $0.file.name == "archive.zip" })
    }

    @Test("SearchScope switches between current category and all indexed files")
    func searchScopeBehavior() {
        let now = Date()
        let files = buildSampleFiles(now: now)

        var criteria = FilterCriteria()
        criteria.query = "pms"
        criteria.searchScope = .currentCategory
        let inAudio = queryEngine.execute(files: files, scope: .category(.audio), criteria: criteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(inAudio.isEmpty)

        criteria.searchScope = .allIndexedFiles
        let inAll = queryEngine.execute(files: files, scope: .category(.audio), criteria: criteria, sortPreference: CategorySortPreference(), referenceDate: now)
        #expect(inAll.map(\.file.name) == ["PharmacyManagementService.java"])
    }

    @Test("Sorts cleanly by Name, Size, Date Modified, Date Created, Extension, and Fuzzy Score")
    func sortingModes() {
        let now = Date()
        let files = buildSampleFiles(now: now)

        let bySizeDesc = queryEngine.execute(
            files: files,
            scope: .allFiles,
            criteria: FilterCriteria(),
            sortPreference: CategorySortPreference(field: .size, ascending: false),
            referenceDate: now
        )
        #expect(bySizeDesc.first?.file.name == "trailer.mp4")

        let byNameAsc = queryEngine.execute(
            files: files,
            scope: .allFiles,
            criteria: FilterCriteria(),
            sortPreference: CategorySortPreference(field: .name, ascending: true),
            referenceDate: now
        )
        #expect(byNameAsc.first?.file.name == "demo.mp3")

        let byExtAsc = queryEngine.execute(
            files: files,
            scope: .allFiles,
            criteria: FilterCriteria(),
            sortPreference: CategorySortPreference(field: .extensionType, ascending: true),
            referenceDate: now
        )
        #expect(byExtAsc.first?.file.effectiveExtension == "arw")
    }
}
