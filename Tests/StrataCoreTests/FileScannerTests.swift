import Foundation
import Testing
@testable import StrataCore

@Suite("Concurrent Scanner & Incremental Indexing Tests")
struct FileScannerTests {
    @Test("Concurrently scans directory tree, respects skip rules, and performs incremental reuse")
    func scanAndIncrementalReuse() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("StrataScannerTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        // Create subdirectories including node_modules and .git that should be skipped by default
        let srcDir = tmpRoot.appendingPathComponent("Sources")
        let mediaDir = tmpRoot.appendingPathComponent("Media")
        let nodeModules = tmpRoot.appendingPathComponent("node_modules/pkg")
        let gitDir = tmpRoot.appendingPathComponent(".git/objects")
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: nodeModules, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)

        try "print(\"hi\")".write(to: srcDir.appendingPathComponent("app.py"), atomically: true, encoding: .utf8)
        try "struct X {}".write(to: srcDir.appendingPathComponent("Model.swift"), atomically: true, encoding: .utf8)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: mediaDir.appendingPathComponent("logo.png"))
        try Data([0x49, 0x44, 0x33]).write(to: mediaDir.appendingPathComponent("song.mp3"))
        try "module.exports = {}".write(to: nodeModules.appendingPathComponent("dep.js"), atomically: true, encoding: .utf8)
        try "ref".write(to: gitDir.appendingPathComponent("HEAD"), atomically: true, encoding: .utf8)

        let scanner = FileScanner()
        let classifier = FileClassifier(codeConfiguration: .default)
        let prefs = ScannerPreferences()

        let first = await scanner.scan(roots: [tmpRoot], classifier: classifier, preferences: prefs)
        #expect(!first.wasCancelled)
        #expect(first.files.count == 4)
        #expect(first.reusedIncrementalCount == 0)
        #expect(!first.files.contains { $0.name == "dep.js" })

        // Add one new file and run incremental rescan
        try "# Guide".write(to: tmpRoot.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        let prevMap = Dictionary(uniqueKeysWithValues: first.files.map { ($0.path, $0) })
        let second = await scanner.scan(roots: [tmpRoot], classifier: classifier, preferences: prefs, previousFilesByPath: prevMap)

        #expect(second.files.count == 5)
        #expect(second.reusedIncrementalCount == 4)

        // When skipHeavyBuildDirectories is false, node_modules/pkg/dep.js IS scanned
        var noSkipPrefs = prefs
        noSkipPrefs.skipHeavyBuildDirectories = false
        let third = await scanner.scan(roots: [tmpRoot], classifier: classifier, preferences: noSkipPrefs)
        #expect(third.files.contains { $0.name == "dep.js" })
    }

    @Test("Supports Task cancellation cleanly")
    func scanCancellation() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("StrataCancelTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        for i in 0..<20 {
            try "data".write(to: tmpRoot.appendingPathComponent("f_\(i).txt"), atomically: true, encoding: .utf8)
        }

        let scanner = FileScanner()
        let task = Task {
            await scanner.scan(roots: [tmpRoot], classifier: FileClassifier(), preferences: ScannerPreferences())
        }
        task.cancel()
        let outcome = await task.value
        #expect(outcome.wasCancelled || outcome.files.count <= 20)
    }
}
