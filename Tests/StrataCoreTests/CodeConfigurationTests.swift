import Foundation
import Testing
@testable import StrataCore

@Suite("Code Extension Configuration & Presets Tests")
struct CodeConfigurationTests {
    @Test("Default configuration has exact Top 10 enabled and starter custom rules disabled")
    func defaultConfiguration() {
        let config = CodeExtensionConfiguration.default
        #expect(config.topLanguages.count == 10)
        #expect(config.topLanguages.allSatisfy { $0.isEnabled })
        #expect(config.customRules.allSatisfy { !$0.isEnabled })

        // Verify disabled custom extensions are NOT classified as Code by default
        let classifier = FileClassifier(codeConfiguration: config)
        #expect(classifier.classify(fileName: "deploy.sh").category != .code)
        #expect(classifier.classify(fileName: "schema.sql").category != .code)
        #expect(classifier.classify(fileName: "Dockerfile").category != .code)
    }

    @Test("Disabling a Top 10 language excludes its files from Code")
    func disableTopLanguage() {
        var config = CodeExtensionConfiguration.default
        if let idx = config.topLanguages.firstIndex(where: { $0.id == "python" }) {
            config.topLanguages[idx].isEnabled = false
        }
        if let rustIdx = config.topLanguages.firstIndex(where: { $0.id == "rust" }) {
            config.topLanguages[rustIdx].isEnabled = false
        }

        let classifier = FileClassifier(codeConfiguration: config)
        #expect(classifier.classify(fileName: "train.py").category == nil)
        // Rust's Cargo.toml gracefully falls back to Documents structured config when Rust is disabled
        #expect(classifier.classify(fileName: "Cargo.toml").category == .documents)
    }

    @Test("Supports adding, toggling, grouping, removing custom extensions & Dockerfile exact matches")
    func customExtensionsManagement() {
        var config = CodeExtensionConfiguration.default
        config.setGroup("Shell & DevOps", enabled: true)
        config.upsertCustomRule(pattern: ".blade.php", groupName: "Web Templates", isEnabled: true)
        config.upsertCustomRule(pattern: "zig", groupName: "Systems", isEnabled: true)

        let classifier = FileClassifier(codeConfiguration: config)
        #expect(classifier.classify(fileName: "run.sh").category == .code)
        #expect(classifier.classify(fileName: "init.zsh").category == .code)
        #expect(classifier.classify(fileName: "main.tf").category == .code)
        #expect(classifier.classify(fileName: "Dockerfile").category == .code)
        #expect(classifier.classify(fileName: "Dockerfile.prod").category == .code)
        #expect(classifier.classify(fileName: "dashboard.blade.php").category == .code)
        #expect(classifier.classify(fileName: "dashboard.blade.php").matchedExtension == "blade.php")
        #expect(classifier.classify(fileName: "allocator.zig").category == .code)

        // Remove zig rule
        config.customRules.removeAll { $0.pattern == "zig" }
        let afterRemove = FileClassifier(codeConfiguration: config)
        #expect(afterRemove.classify(fileName: "allocator.zig").category != .code)
    }

    @Test("Applies presets and round-trips configuration via JSON import/export")
    func presetsAndJSONRoundTrip() throws {
        var config = CodeExtensionConfiguration.default
        let fullStackPreset = try #require(config.savedPresets.first { $0.name == "Full-Stack Web + DevOps" })
        config.applyPreset(fullStackPreset)

        let classifier = FileClassifier(codeConfiguration: config)
        #expect(classifier.classify(fileName: "index.html").category == .code)
        #expect(classifier.classify(fileName: "styles.scss").category == .code)
        #expect(classifier.classify(fileName: "query.sql").category == .code)
        #expect(classifier.classify(fileName: "Dockerfile").category == .code)
        #expect(classifier.classify(fileName: "main.rb").category != .code)

        let jsonData = try config.exportJSONData()
        let imported = try CodeExtensionConfiguration.importJSONData(jsonData)
        #expect(imported == config)
    }
}
