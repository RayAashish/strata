import Foundation
import Testing
@testable import StrataCore

@Suite("Config Persistence Store Tests")
struct ConfigStoreTests {
    @Test("Saves and loads StrataAppConfiguration atomically")
    func saveAndLoadRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("StrataConfigTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = ConfigStore(configDirectoryURL: tmpDir)
        var config = StrataAppConfiguration()
        config.rootFolderPaths = ["/Users/test/Projects", "/Users/test/Music"]
        config.appearanceMode = .dark
        config.defaultSensitivity = .forgiving
        config.pinnedFilePaths.insert("/Users/test/Projects/README.md")
        config.fileTagsByPath["/Users/test/Projects/README.md"] = ["Important", "Docs"]
        config.sortPreferencesByScope[FileCategory.audio.rawValue] = CategorySortPreference(field: .size, ascending: false)
        config.codeConfiguration.upsertCustomRule(pattern: "sql", groupName: "DB", isEnabled: true)

        try store.save(config)
        let loaded = store.load()

        #expect(loaded == config)
        #expect(loaded.sortPreferencesByScope[FileCategory.audio.rawValue]?.field == .size)
        #expect(loaded.pinnedFilePaths.contains("/Users/test/Projects/README.md"))
    }

    @Test("Decodes legacy v1 config JSON gracefully with schemaVersion 1")
    func decodesLegacyV1Config() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("StrataLegacyConfig_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = ConfigStore(configDirectoryURL: tmpDir)
        let legacyJSON = """
        {
          "appearanceMode": "dark",
          "rootFolderPaths": ["/Users/test/Documents"]
        }
        """
        try Data(legacyJSON.utf8).write(to: store.configFileURL)

        let loaded = store.load()
        #expect(loaded.schemaVersion == 1)
        #expect(loaded.appearanceMode == .dark)
        #expect(loaded.rootFolderPaths == ["/Users/test/Documents"])
    }
}
