import Foundation

/// Built-in or user-configured programming language definition.
public struct CodeLanguageRule: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var displayName: String
    public var extensions: [String]
    public var isEnabled: Bool
    public let isBuiltInTopTen: Bool
    public var colorHex: String

    public init(
        id: String,
        displayName: String,
        extensions: [String],
        isEnabled: Bool = true,
        isBuiltInTopTen: Bool = true,
        colorHex: String = "#3B82F6"
    ) {
        self.id = id
        self.displayName = displayName
        self.extensions = extensions.map { Self.normalizePattern($0) }.filter { !$0.isEmpty }
        self.isEnabled = isEnabled
        self.isBuiltInTopTen = isBuiltInTopTen
        self.colorHex = colorHex
    }

    public static func normalizePattern(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        return cleaned
    }
}

/// User-defined or grouped custom code extension/filename rule.
public struct CustomCodeExtensionRule: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    /// Extension or compound suffix (e.g. `"sql"`, `"sh"`, `"blade.php"`, `"dockerfile"`).
    public var pattern: String
    /// Logical group name (e.g. `"Shell & DevOps"`, `"Web Frontend"`, `"Data & Query"`, `"Scripting & Functional"`).
    public var groupName: String
    public var isEnabled: Bool
    /// When true (auto-set for tokens like `"dockerfile"`, `"makefile"`, etc.), matches extensionless exact filenames or `<pattern>.*` prefixes too.
    public var matchesExactFilename: Bool

    public init(
        id: UUID = UUID(),
        pattern: String,
        groupName: String = "Custom",
        isEnabled: Bool = true,
        matchesExactFilename: Bool? = nil
    ) {
        let normalized = CodeLanguageRule.normalizePattern(pattern)
        self.id = id
        self.pattern = normalized
        self.groupName = groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Custom" : groupName
        self.isEnabled = isEnabled
        if let matchesExactFilename {
            self.matchesExactFilename = matchesExactFilename
        } else {
            self.matchesExactFilename = Self.knownExactFilenames.contains(normalized)
        }
    }

    public static let knownExactFilenames: Set<String> = [
        "dockerfile", "makefile", "rakefile", "gemfile", "procfile",
        "jenkinsfile", "vagrantfile", "justfile", "cmakelists.txt",
        "podfile", "fastfile", "appfile", "brewfile"
    ]
}

/// Named snapshot of enabled top-10 languages + custom code extension rules.
public struct CodeExtensionPreset: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var createdAt: Date
    public var enabledTopTenIDs: Set<String>
    public var customRules: [CustomCodeExtensionRule]

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        enabledTopTenIDs: Set<String>,
        customRules: [CustomCodeExtensionRule]
    ) {
        self.id = id
        self.name = name
        // Truncate to whole seconds so ISO-8601 JSON round-trips preserve exact equality.
        self.createdAt = Date(timeIntervalSince1970: floor(createdAt.timeIntervalSince1970))
        self.enabledTopTenIDs = enabledTopTenIDs
        self.customRules = customRules
    }
}

/// Complete code extension configuration persisted and shared across the classifier & UI.
public struct CodeExtensionConfiguration: Codable, Hashable, Sendable {
    public var topLanguages: [CodeLanguageRule]
    public var customRules: [CustomCodeExtensionRule]
    public var savedPresets: [CodeExtensionPreset]

    public init(
        topLanguages: [CodeLanguageRule] = Self.defaultTopTenLanguages,
        customRules: [CustomCodeExtensionRule] = Self.defaultStarterCustomRules,
        savedPresets: [CodeExtensionPreset] = Self.defaultPresets
    ) {
        self.topLanguages = topLanguages
        self.customRules = customRules
        self.savedPresets = savedPresets
    }

    public static let `default` = CodeExtensionConfiguration()

    /// Exact Top 10 programming languages enabled by default per specification.
    public static let defaultTopTenLanguages: [CodeLanguageRule] = [
        CodeLanguageRule(id: "java", displayName: "Java", extensions: ["java", "class", "jar", "gradle", "kts"], isEnabled: true, colorHex: "#EA580C"),
        CodeLanguageRule(id: "python", displayName: "Python", extensions: ["py", "pyw", "pyi"], isEnabled: true, colorHex: "#3B82F6"),
        CodeLanguageRule(id: "c", displayName: "C", extensions: ["c", "h"], isEnabled: true, colorHex: "#64748B"),
        CodeLanguageRule(id: "cpp", displayName: "C++", extensions: ["cpp", "cc", "cxx", "hpp", "hh", "hxx"], isEnabled: true, colorHex: "#0284C7"),
        CodeLanguageRule(id: "javascript", displayName: "JavaScript", extensions: ["js", "mjs", "cjs", "jsx"], isEnabled: true, colorHex: "#EAB308"),
        CodeLanguageRule(id: "typescript", displayName: "TypeScript", extensions: ["ts", "tsx", "d.ts"], isEnabled: true, colorHex: "#2563EB"),
        CodeLanguageRule(id: "swift", displayName: "Swift", extensions: ["swift"], isEnabled: true, colorHex: "#F97316"),
        CodeLanguageRule(id: "rust", displayName: "Rust", extensions: ["rs", "toml"], isEnabled: true, colorHex: "#DC2626"),
        CodeLanguageRule(id: "go", displayName: "Go", extensions: ["go"], isEnabled: true, colorHex: "#06B6D4"),
        CodeLanguageRule(id: "kotlin", displayName: "Kotlin", extensions: ["kt", "kts"], isEnabled: true, colorHex: "#8B5CF6"),
    ]

    /// Starter custom extensions grouped logically (disabled by default so only Top 10 start enabled, ready for 1-click toggle).
    public static let defaultStarterCustomRules: [CustomCodeExtensionRule] = [
        // Shell & DevOps
        CustomCodeExtensionRule(pattern: "sh", groupName: "Shell & DevOps", isEnabled: false),
        CustomCodeExtensionRule(pattern: "bash", groupName: "Shell & DevOps", isEnabled: false),
        CustomCodeExtensionRule(pattern: "zsh", groupName: "Shell & DevOps", isEnabled: false),
        CustomCodeExtensionRule(pattern: "tf", groupName: "Shell & DevOps", isEnabled: false),
        CustomCodeExtensionRule(pattern: "dockerfile", groupName: "Shell & DevOps", isEnabled: false, matchesExactFilename: true),
        // Web Frontend
        CustomCodeExtensionRule(pattern: "html", groupName: "Web Frontend", isEnabled: false),
        CustomCodeExtensionRule(pattern: "css", groupName: "Web Frontend", isEnabled: false),
        CustomCodeExtensionRule(pattern: "scss", groupName: "Web Frontend", isEnabled: false),
        // Data & Query
        CustomCodeExtensionRule(pattern: "sql", groupName: "Data & Query", isEnabled: false),
        // Scripting & Functional
        CustomCodeExtensionRule(pattern: "dart", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "php", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "rb", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "lua", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "r", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "scala", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "hs", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "ex", groupName: "Scripting & Functional", isEnabled: false),
        CustomCodeExtensionRule(pattern: "exs", groupName: "Scripting & Functional", isEnabled: false),
    ]

    public static var defaultPresets: [CodeExtensionPreset] {
        let topIDs = Set(defaultTopTenLanguages.map(\.id))
        return [
            CodeExtensionPreset(
                name: "Top 10 Default",
                enabledTopTenIDs: topIDs,
                customRules: defaultStarterCustomRules.map { var r = $0; r.isEnabled = false; return r }
            ),
            CodeExtensionPreset(
                name: "Full-Stack Web + DevOps",
                enabledTopTenIDs: topIDs,
                customRules: defaultStarterCustomRules.map { rule in
                    var updated = rule
                    if rule.groupName == "Web Frontend" || rule.groupName == "Shell & DevOps" || rule.pattern == "sql" {
                        updated.isEnabled = true
                    }
                    return updated
                }
            ),
            CodeExtensionPreset(
                name: "All Languages + All Custom",
                enabledTopTenIDs: topIDs,
                customRules: defaultStarterCustomRules.map { var r = $0; r.isEnabled = true; return r }
            ),
        ]
    }

    /// All patterns belonging to Top 10 languages (whether currently enabled or disabled).
    public var allBuiltInTopTenExtensions: Set<String> {
        Set(topLanguages.flatMap(\.extensions))
    }

    /// All distinct custom group names sorted alphabetically.
    public var customGroupNames: [String] {
        Array(Set(customRules.map(\.groupName))).sorted()
    }

    /// Adds or updates a custom rule cleanly without creating duplicates.
    public mutating func upsertCustomRule(pattern: String, groupName: String, isEnabled: Bool = true) {
        let normalized = CodeLanguageRule.normalizePattern(pattern)
        guard !normalized.isEmpty else { return }
        if let idx = customRules.firstIndex(where: { $0.pattern == normalized }) {
            customRules[idx].groupName = groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Custom" : groupName
            customRules[idx].isEnabled = isEnabled
        } else {
            customRules.append(CustomCodeExtensionRule(pattern: normalized, groupName: groupName, isEnabled: isEnabled))
        }
    }

    /// Toggles all custom rules belonging to a specific group.
    public mutating func setGroup(_ groupName: String, enabled: Bool) {
        for idx in customRules.indices where customRules[idx].groupName == groupName {
            customRules[idx].isEnabled = enabled
        }
    }

    /// Applies a saved preset while keeping any unknown user custom rules intact unless overwritten.
    public mutating func applyPreset(_ preset: CodeExtensionPreset) {
        for idx in topLanguages.indices {
            topLanguages[idx].isEnabled = preset.enabledTopTenIDs.contains(topLanguages[idx].id)
        }
        for presetRule in preset.customRules {
            if let existing = customRules.firstIndex(where: { $0.pattern == presetRule.pattern }) {
                customRules[existing].isEnabled = presetRule.isEnabled
                customRules[existing].groupName = presetRule.groupName
            } else {
                customRules.append(presetRule)
            }
        }
    }

    /// Exports current configuration (top languages + custom rules) as formatted JSON data.
    public func exportJSONData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// Imports configuration from JSON data, validating schema.
    public static func importJSONData(_ data: Data) throws -> CodeExtensionConfiguration {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CodeExtensionConfiguration.self, from: data)
    }
}
