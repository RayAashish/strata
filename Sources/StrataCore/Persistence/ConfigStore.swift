import Foundation

/// Atomic JSON configuration persistence backed by `~/Library/Application Support/Strata/`.
public struct ConfigStore: Sendable {
    public let configFileURL: URL

    public init(configDirectoryURL: URL? = nil) {
        let baseDir: URL
        if let configDirectoryURL {
            baseDir = configDirectoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            baseDir = appSupport.appendingPathComponent("Strata", isDirectory: true)
        }
        self.configFileURL = baseDir.appendingPathComponent("strata-config.json", isDirectory: false)
    }

    public func load() -> StrataAppConfiguration {
        guard FileManager.default.fileExists(atPath: configFileURL.path),
              let data = try? Data(contentsOf: configFileURL) else {
            return StrataAppConfiguration()
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(StrataAppConfiguration.self, from: data) {
            return decoded
        }
        return StrataAppConfiguration()
    }

    public func save(_ config: StrataAppConfiguration) throws {
        let dir = configFileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(config)
        try data.write(to: configFileURL, options: .atomic)
    }
}
