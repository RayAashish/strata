import Foundation
import Testing
@testable import StrataCore

@Suite("Duplicate Detector & Storage Insights Tests")
struct DuplicateAndInsightsTests {
    @Test("Detects exact SHA-256 duplicates while distinguishing same-size different-middle files")
    func duplicateDetectionWithMiddleDiff() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("StrataDupTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // Create > 16 KB files so partial hash (head 8 KB + tail 8 KB) matches between A, B, C,
        // while C differs in the middle so full SHA-256 must separate C from (A, B).
        let dataA = Data(repeating: 0xAA, count: 32_768)
        let dataB = dataA
        var dataC = dataA
        dataC[16_384] = 0xFF // Differs strictly in the middle outside head/tail 8 KB windows

        let urlA = tmpDir.appendingPathComponent("copyA.png")
        let urlB = tmpDir.appendingPathComponent("copyB.png")
        let urlC = tmpDir.appendingPathComponent("different_middle.png")
        let urlD = tmpDir.appendingPathComponent("unique.txt")

        try dataA.write(to: urlA)
        try dataB.write(to: urlB)
        try dataC.write(to: urlC)
        try Data("unique".utf8).write(to: urlD)

        let scanner = FileScanner()
        let outcome = await scanner.scan(roots: [tmpDir], classifier: FileClassifier(), preferences: ScannerPreferences())

        let detector = DuplicateDetector()
        let groups = await detector.findDuplicates(in: outcome.files)

        try #require(groups.count == 1)
        #expect(groups[0].files.count == 2)
        #expect(groups[0].wastedBytes == 32_768)
        let names = Set(groups[0].files.map(\.name))
        #expect(names == ["copyA.png", "copyB.png"])

        // Verify StorageInsightsEngine aggregation
        let insights = StorageInsightsEngine().summarize(files: outcome.files)
        #expect(insights.totalFiles == 4)
        #expect(insights.classifiedFiles == 4)
        #expect(insights.totalBytes == Int64(32_768 * 3 + 6))
        let imgSummary = insights.categoryBreakdown.first { $0.category == .images }
        #expect(imgSummary?.fileCount == 3)
        #expect(insights.largestFiles.count == 4)
    }
}
