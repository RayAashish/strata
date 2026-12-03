import Foundation

/// Appearance theme preference for the native macOS UI.
public enum AppAppearanceMode: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

/// View layout mode in the results pane.
public enum ResultDisplayMode: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case list
    case gallery

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .list: return "List"
        case .gallery: return "Gallery"
        }
    }
}

/// Scanner exclusion & traversal configuration.
public struct ScannerPreferences: Codable, Hashable, Sendable {
    public var skipHeavyBuildDirectories: Bool
    public var skippedDirectoryNames: Set<String>
    public var watchFolderLiveUpdates: Bool
    public var followSymlinks: Bool
    public var scanHiddenDirectories: Bool

    public init(
        skipHeavyBuildDirectories: Bool = true,
        skippedDirectoryNames: Set<String> = Self.defaultSkippedDirectoryNames,
        watchFolderLiveUpdates: Bool = true,
        followSymlinks: Bool = false,
        scanHiddenDirectories: Bool = false
    ) {
        self.skipHeavyBuildDirectories = skipHeavyBuildDirectories
        self.skippedDirectoryNames = skippedDirectoryNames
        self.watchFolderLiveUpdates = watchFolderLiveUpdates
        self.followSymlinks = followSymlinks
        self.scanHiddenDirectories = scanHiddenDirectories
    }

    public static let defaultSkippedDirectoryNames: Set<String> = [
        "Library", "Applications", "Virtual Machines.localized", ".Trash",
        "node_modules", ".git", "DerivedData", ".build", "target", "build",
        "dist", ".venv", "venv", "__pycache__", ".next", ".gradle", "Pods",
        ".cache", ".swiftpm", ".idea", ".DS_Store", ".cargo", ".rustup",
        ".m2", ".npm", ".yarn", ".android", ".local"
    ]
}

/// Complete application persisted configuration.
public struct StrataAppConfiguration: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var rootFolderPaths: [String]
    public var codeConfiguration: CodeExtensionConfiguration
    public var scannerPreferences: ScannerPreferences
    public var sortPreferencesByScope: [String: CategorySortPreference]
    public var smartFilters: [SmartFilterPreset]
    public var pinnedFilePaths: Set<String>
    public var fileTagsByPath: [String: [String]]
    public var appearanceMode: AppAppearanceMode
    public var defaultSensitivity: FuzzySensitivity
    public var resultDisplayMode: ResultDisplayMode

    public init(
        schemaVersion: Int = 2,
        rootFolderPaths: [String] = [],
        codeConfiguration: CodeExtensionConfiguration = .default,
        scannerPreferences: ScannerPreferences = ScannerPreferences(),
        sortPreferencesByScope: [String: CategorySortPreference] = Self.defaultSortPreferences,
        smartFilters: [SmartFilterPreset] = Self.defaultSmartFilters,
        pinnedFilePaths: Set<String> = [],
        fileTagsByPath: [String: [String]] = [:],
        appearanceMode: AppAppearanceMode = .system,
        defaultSensitivity: FuzzySensitivity = .balanced,
        resultDisplayMode: ResultDisplayMode = .list
    ) {
        self.schemaVersion = schemaVersion
        self.rootFolderPaths = rootFolderPaths
        self.codeConfiguration = codeConfiguration
        self.scannerPreferences = scannerPreferences
        self.sortPreferencesByScope = sortPreferencesByScope
        self.smartFilters = smartFilters
        self.pinnedFilePaths = pinnedFilePaths
        self.fileTagsByPath = fileTagsByPath
        self.appearanceMode = appearanceMode
        self.defaultSensitivity = defaultSensitivity
        self.resultDisplayMode = resultDisplayMode
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, rootFolderPaths, codeConfiguration, scannerPreferences
        case sortPreferencesByScope, smartFilters, pinnedFilePaths, fileTagsByPath
        case appearanceMode, defaultSensitivity, resultDisplayMode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.rootFolderPaths = try c.decodeIfPresent([String].self, forKey: .rootFolderPaths) ?? []
        self.codeConfiguration = try c.decodeIfPresent(CodeExtensionConfiguration.self, forKey: .codeConfiguration) ?? .default
        self.scannerPreferences = try c.decodeIfPresent(ScannerPreferences.self, forKey: .scannerPreferences) ?? ScannerPreferences()
        self.sortPreferencesByScope = try c.decodeIfPresent([String: CategorySortPreference].self, forKey: .sortPreferencesByScope) ?? Self.defaultSortPreferences
        self.smartFilters = try c.decodeIfPresent([SmartFilterPreset].self, forKey: .smartFilters) ?? Self.defaultSmartFilters
        self.pinnedFilePaths = try c.decodeIfPresent(Set<String>.self, forKey: .pinnedFilePaths) ?? []
        self.fileTagsByPath = try c.decodeIfPresent([String: [String]].self, forKey: .fileTagsByPath) ?? [:]
        self.appearanceMode = try c.decodeIfPresent(AppAppearanceMode.self, forKey: .appearanceMode) ?? .system
        self.defaultSensitivity = try c.decodeIfPresent(FuzzySensitivity.self, forKey: .defaultSensitivity) ?? .balanced
        self.resultDisplayMode = try c.decodeIfPresent(ResultDisplayMode.self, forKey: .resultDisplayMode) ?? .list
    }

    public static let defaultSortPreferences: [String: CategorySortPreference] = [
        SidebarScope.allFiles.sortPreferenceKey: CategorySortPreference(field: .dateModified, ascending: false),
        FileCategory.audio.rawValue: CategorySortPreference(field: .name, ascending: true),
        FileCategory.video.rawValue: CategorySortPreference(field: .size, ascending: false),
        FileCategory.images.rawValue: CategorySortPreference(field: .dateCreated, ascending: false),
        FileCategory.documents.rawValue: CategorySortPreference(field: .dateModified, ascending: false),
        FileCategory.code.rawValue: CategorySortPreference(field: .dateModified, ascending: false),
    ]

    public static var defaultSmartFilters: [SmartFilterPreset] {
        var largeMedia = FilterCriteria()
        largeMedia.sizePreset = .large
        var recentDocs = FilterCriteria()
        recentDocs.modifiedPreset = .last7Days
        var swiftCode = FilterCriteria()
        swiftCode.selectedCodeLanguages = ["Swift"]

        return [
            SmartFilterPreset(
                name: "Large Videos (50–500 MB)",
                iconName: "film.circle",
                targetCategory: .video,
                criteria: largeMedia,
                sortPreference: CategorySortPreference(field: .size, ascending: false)
            ),
            SmartFilterPreset(
                name: "Recent Documents (7d)",
                iconName: "clock.arrow.circlepath",
                targetCategory: .documents,
                criteria: recentDocs,
                sortPreference: CategorySortPreference(field: .dateModified, ascending: false)
            ),
            SmartFilterPreset(
                name: "Swift Source Files",
                iconName: "swift",
                targetCategory: .code,
                criteria: swiftCode,
                sortPreference: CategorySortPreference(field: .name, ascending: true)
            )
        ]
    }
}
