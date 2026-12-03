import Foundation
import Testing
@testable import StrataCore

@Suite("Fuzzy Search Engine Tests")
struct FuzzySearchEngineTests {
    private let engine = FuzzySearchEngine()
    private let root = URL(fileURLWithPath: "/tmp/Workspace", isDirectory: true)
    private let classifier = FileClassifier(codeConfiguration: .default)

    private func makeFile(relativePath: String) -> IndexedFile {
        let url = root.appendingPathComponent(relativePath)
        return IndexedFile(
            url: url,
            rootFolderURL: root,
            size: 1024,
            dateModified: Date(),
            dateCreated: Date(),
            isHidden: false,
            utTypeIdentifier: nil,
            classification: classifier.classify(fileName: url.lastPathComponent)
        )
    }

    @Test("Matches exact, prefix, and substring queries with ranked scores and highlights")
    func exactPrefixSubstring() {
        let file = makeFile(relativePath: "src/FileClassifier.swift")

        let exact = engine.match(file: file, query: "FileClassifier.swift", sensitivity: .strict)
        let prefix = engine.match(file: file, query: "FileClass", sensitivity: .strict)
        let substring = engine.match(file: file, query: "Classifier", sensitivity: .strict)

        #expect(exact != nil && prefix != nil && substring != nil)
        #expect(exact!.score > prefix!.score)
        #expect(prefix!.score >= substring!.score)
        #expect(!substring!.nameHighlightRanges.isEmpty)
        #expect(substring!.nameHighlightRanges[0] == CharacterOffsetRange(location: 4, length: 10))
    }

    @Test("Matches CamelCase and snake_case acronyms like pms -> PharmacyManagementService.java")
    func acronymMatching() {
        let javaFile = makeFile(relativePath: "backend/services/PharmacyManagementService.java")
        let snakeFile = makeFile(relativePath: "core/file_classification_model.swift")

        let javaMatch = engine.match(file: javaFile, query: "pms", sensitivity: .balanced)
        let snakeMatch = engine.match(file: snakeFile, query: "fcm", sensitivity: .balanced)

        #expect(javaMatch != nil)
        #expect(javaMatch?.kind == .acronym)
        #expect((javaMatch?.score ?? 0) > 0.80)
        // Highlight offsets point to P (0), M (8), S (18)
        #expect(javaMatch?.nameHighlightRanges.map(\.location) == [0, 8, 18])

        #expect(snakeMatch != nil)
        #expect(snakeMatch?.kind == .acronym)
    }

    @Test("Handles adjacent transpositions and typos")
    func typoAndTranspositionTolerance() {
        let swiftFile = makeFile(relativePath: "Sources/SwiftParser.swift")
        let javaFile = makeFile(relativePath: "services/PharmacyManagementService.java")

        let transposed = engine.match(file: swiftFile, query: "swfitparser", sensitivity: .balanced)
        let typoToken = engine.match(file: javaFile, query: "pharamcy", sensitivity: .balanced)

        #expect(transposed != nil)
        #expect(typoToken != nil)
        #expect(typoToken?.kind == .typoTolerant)
    }

    @Test("Handles out-of-order subsequence and path/folder token matching")
    func subsequenceAndPathMatching() {
        let file = makeFile(relativePath: "backend/auth/TokenService.go")

        let subseq = engine.match(file: file, query: "tknsvc", sensitivity: .balanced)
        let pathQuery = engine.match(file: file, query: "auth/token", sensitivity: .balanced)
        let multiToken = engine.match(file: file, query: "backend token go", sensitivity: .balanced)

        #expect(subseq != nil)
        #expect(pathQuery != nil)
        #expect(!pathQuery!.pathHighlightRanges.isEmpty)
        #expect(multiToken != nil)
    }

    @Test("Sensitivity levels control precision vs recall deterministically")
    func sensitivityThresholds() {
        let file = makeFile(relativePath: "QuarterlyFinancialReport2026.pdf")

        // Loose out-of-order characters that pass Forgiving but fail Strict
        let strictResult = engine.match(file: file, query: "qtrp", sensitivity: .strict)
        let forgivingResult = engine.match(file: file, query: "qtrp", sensitivity: .forgiving)

        #expect(strictResult == nil)
        #expect(forgivingResult != nil)
    }

    @Test("Folds diacritics and ignores blank queries")
    func diacriticFoldingAndBlankQueries() {
        let cafeFile = makeFile(relativePath: "menus/CaféMenu2026.pdf")
        #expect(engine.match(file: cafeFile, query: "   ", sensitivity: .balanced) == nil)
        let matched = engine.match(file: cafeFile, query: "cafemenu", sensitivity: .balanced)
        #expect(matched != nil)
    }
}
