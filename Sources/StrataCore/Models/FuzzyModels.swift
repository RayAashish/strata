import Foundation

/// Fuzzy search sensitivity tuning modes.
public enum FuzzySensitivity: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case strict
    case balanced
    case forgiving

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .strict: return "Strict"
        case .balanced: return "Balanced"
        case .forgiving: return "Forgiving"
        }
    }

    public var minimumScore: Double {
        switch self {
        case .strict: return 0.60
        case .balanced: return 0.36
        case .forgiving: return 0.18
        }
    }

    /// Maximum Damerau-Levenshtein edit distance tolerated per token (scaled for short tokens).
    public func maxEditsAllowed(forTokenLength length: Int) -> Int {
        switch self {
        case .strict:
            return length >= 6 ? 1 : 0
        case .balanced:
            if length <= 2 { return 0 }
            if length <= 6 { return 1 }
            return 2
        case .forgiving:
            if length <= 2 { return 0 }
            if length <= 5 { return 1 }
            return 2
        }
    }

    public var description: String {
        switch self {
        case .strict: return "High precision; favors exact, prefix, substring, and acronym matches."
        case .balanced: return "Default balance of typo/transposition tolerance, acronyms, and path matching."
        case .forgiving: return "Broad discovery across out-of-order chars, typos, and nested folder paths."
        }
    }
}

/// Scope evaluated by fuzzy search.
public enum SearchScope: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case currentCategory
    case selectedFolder
    case allIndexedFiles

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .currentCategory: return "Current View"
        case .selectedFolder: return "Selected Folder"
        case .allIndexedFiles: return "All Indexed Files"
        }
    }
}

/// Describes how a fuzzy query matched a file for transparent score diagnostics.
public enum FuzzyMatchKind: String, Codable, Hashable, Sendable {
    case exactFilename
    case prefix
    case substring
    case acronym
    case subsequence
    case typoTolerant
    case pathMatch

    public var badgeTitle: String {
        switch self {
        case .exactFilename: return "Exact"
        case .prefix: return "Prefix"
        case .substring: return "Substring"
        case .acronym: return "Acronym"
        case .subsequence: return "Fuzzy"
        case .typoTolerant: return "Typo Fix"
        case .pathMatch: return "Path"
        }
    }
}

///UTF-16 character range (safe across String transformations & SwiftUI AttributedString highlighting).
public struct CharacterOffsetRange: Codable, Hashable, Sendable {
    public let location: Int
    public let length: Int

    public init(location: Int, length: Int) {
        self.location = location
        self.length = length
    }
}

/// Complete fuzzy match score + highlighted offset ranges for a single file.
public struct FuzzyMatchResult: Hashable, Sendable {
    /// Normalized relevance score in `0.0...1.0`.
    public let score: Double
    public let kind: FuzzyMatchKind
    /// Matched UTF-16 ranges inside `IndexedFile.name`.
    public let nameHighlightRanges: [CharacterOffsetRange]
    /// Matched UTF-16 ranges inside `IndexedFile.relativePath`.
    public let pathHighlightRanges: [CharacterOffsetRange]

    public init(
        score: Double,
        kind: FuzzyMatchKind,
        nameHighlightRanges: [CharacterOffsetRange] = [],
        pathHighlightRanges: [CharacterOffsetRange] = []
    ) {
        self.score = score
        self.kind = kind
        self.nameHighlightRanges = nameHighlightRanges
        self.pathHighlightRanges = pathHighlightRanges
    }
}
