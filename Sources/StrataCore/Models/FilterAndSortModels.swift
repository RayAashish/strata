import Foundation

/// Presets for file size filtering.
public enum FileSizePreset: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case any
    case tiny       // < 100 KB
    case small      // 100 KB - 1 MB
    case medium     // 1 MB - 50 MB
    case large      // 50 MB - 500 MB
    case huge       // > 500 MB
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .any: return "Any Size"
        case .tiny: return "Tiny (< 100 KB)"
        case .small: return "Small (100 KB – 1 MB)"
        case .medium: return "Medium (1 – 50 MB)"
        case .large: return "Large (50 – 500 MB)"
        case .huge: return "Huge (> 500 MB)"
        case .custom: return "Custom Range"
        }
    }

    public var byteBounds: (min: Int64?, max: Int64?) {
        switch self {
        case .any, .custom: return (nil, nil)
        case .tiny: return (nil, 100 * 1_024)
        case .small: return (100 * 1_024, 1_048_576)
        case .medium: return (1_048_576, 50 * 1_048_576)
        case .large: return (50 * 1_048_576, 500 * 1_048_576)
        case .huge: return (500 * 1_048_576, nil)
        }
    }
}

/// Presets for date modified / created filtering.
public enum DateRangePreset: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case any
    case today
    case last7Days
    case last30Days
    case lastYear
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .any: return "Any Time"
        case .today: return "Today"
        case .last7Days: return "Last 7 Days"
        case .last30Days: return "Last 30 Days"
        case .lastYear: return "Last Year"
        case .custom: return "Custom Range"
        }
    }

    public func resolvedBounds(referenceDate: Date = Date(), customStart: Date? = nil, customEnd: Date? = nil) -> (start: Date?, end: Date?) {
        let cal = Calendar.current
        switch self {
        case .any:
            return (nil, nil)
        case .today:
            return (cal.startOfDay(for: referenceDate), nil)
        case .last7Days:
            return (cal.date(byAdding: .day, value: -7, to: referenceDate), nil)
        case .last30Days:
            return (cal.date(byAdding: .day, value: -30, to: referenceDate), nil)
        case .lastYear:
            return (cal.date(byAdding: .year, value: -1, to: referenceDate), nil)
        case .custom:
            return (customStart, customEnd)
        }
    }
}

/// Sort fields available in every category and overview view.
public enum SortField: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case name
    case size
    case dateModified
    case dateCreated
    case extensionType
    case fuzzyScore

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .name: return "Name"
        case .size: return "File Size"
        case .dateModified: return "Date Modified"
        case .dateCreated: return "Date Created"
        case .extensionType: return "Extension / Type"
        case .fuzzyScore: return "Fuzzy Relevance"
        }
    }

    public var defaultAscending: Bool {
        switch self {
        case .name, .extensionType: return true
        case .size, .dateModified, .dateCreated, .fuzzyScore: return false
        }
    }
}

/// Persisted sort preference per category/view.
public struct CategorySortPreference: Codable, Hashable, Sendable {
    public var field: SortField
    public var ascending: Bool

    public init(field: SortField = .dateModified, ascending: Bool = false) {
        self.field = field
        self.ascending = ascending
    }
}

/// Comprehensive filter criteria applied to the current view.
public struct FilterCriteria: Codable, Hashable, Sendable {
    public var query: String = ""
    public var sensitivity: FuzzySensitivity = .balanced
    public var searchScope: SearchScope = .currentCategory
    /// Selected extensions (empty means all extensions).
    public var selectedExtensions: Set<String> = []
    /// Size filter
    public var sizePreset: FileSizePreset = .any
    public var customMinBytes: Int64?
    public var customMaxBytes: Int64?
    /// Modified date filter
    public var modifiedPreset: DateRangePreset = .any
    public var modifiedStartDate: Date?
    public var modifiedEndDate: Date?
    /// Created date filter
    public var createdPreset: DateRangePreset = .any
    public var createdStartDate: Date?
    public var createdEndDate: Date?
    /// Parent folder or relative path substring filter (e.g. `"Sources/Models"`).
    public var pathFilter: String = ""
    /// Selected subfolder scope when using `SearchScope.selectedFolder` or folder dropdown.
    public var selectedFolderPath: String?
    /// Hidden / dotfiles filter (`false` hides dotfiles by default unless toggled on).
    public var includeHiddenFiles: Bool = false
    /// Include unclassified binary/archive files when viewing All Files.
    public var includeUnclassifiedInAll: Bool = false
    /// Category filter inside All Files (empty means all 5 categories).
    public var allowedCategoriesInAll: Set<FileCategory> = []
    /// Category-specific sub-type format groups (Audio/Video/Images/Documents).
    public var selectedFormatGroups: Set<MediaFormatGroup> = []
    /// Category-specific Code language / custom group names (e.g. `"Swift"`, `"Shell & DevOps"`).
    public var selectedCodeLanguages: Set<String> = []
    /// Bookmarked / pinned filter.
    public var pinnedOnly: Bool = false
    /// Custom user tag filter.
    public var requiredTag: String?

    public init() {}

    public var isActiveNonQueryFilter: Bool {
        !selectedExtensions.isEmpty ||
        sizePreset != .any ||
        modifiedPreset != .any ||
        createdPreset != .any ||
        !pathFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        selectedFolderPath != nil ||
        includeHiddenFiles ||
        includeUnclassifiedInAll ||
        !allowedCategoriesInAll.isEmpty ||
        !selectedFormatGroups.isEmpty ||
        !selectedCodeLanguages.isEmpty ||
        pinnedOnly ||
        requiredTag != nil
    }

    public mutating func resetFiltersKeepingQuery() {
        let currentQuery = query
        let sens = sensitivity
        let scope = searchScope
        self = FilterCriteria()
        self.query = currentQuery
        self.sensitivity = sens
        self.searchScope = scope
    }
}

/// Output row combining an indexed file with optional fuzzy match telemetry.
public struct SearchResultItem: Identifiable, Hashable, Sendable {
    public var id: UUID { file.id }
    public let file: IndexedFile
    public let fuzzyMatch: FuzzyMatchResult?

    public init(file: IndexedFile, fuzzyMatch: FuzzyMatchResult? = nil) {
        self.file = file
        self.fuzzyMatch = fuzzyMatch
    }
}

/// Reusable saved Smart Filter preset.
public struct SmartFilterPreset: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var iconName: String
    public var targetCategory: FileCategory?
    public var criteria: FilterCriteria
    public var sortPreference: CategorySortPreference

    public init(
        id: UUID = UUID(),
        name: String,
        iconName: String = "line.3.horizontal.decrease.circle",
        targetCategory: FileCategory? = nil,
        criteria: FilterCriteria,
        sortPreference: CategorySortPreference = CategorySortPreference()
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.targetCategory = targetCategory
        self.criteria = criteria
        self.sortPreference = sortPreference
    }
}
