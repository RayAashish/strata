import Foundation
import UniformTypeIdentifiers

/// Classification metadata computed for a file.
public struct ClassificationResult: Codable, Hashable, Sendable {
    /// Primary category (`nil` if unclassified binary/archive/system artifact).
    public var category: FileCategory?
    /// Primary matched extension or compound suffix (e.g., `"d.ts"`, `"swift"`, `"flac"`).
    public var matchedExtension: String
    /// Sub-type format group for Audio, Video, Images, Documents.
    public var formatGroup: MediaFormatGroup?
    /// Primary display label for Code files (e.g. `"TypeScript"`, `"Swift"`, `"Shell"`).
    public var codeLanguage: String?
    /// All matching Code language/group labels (e.g. `["Kotlin", "Java"]` for `.kts`).
    public var codeTags: [String]
    /// Human-readable classification method for transparency in the inspector.
    public var reason: String

    public init(
        category: FileCategory?,
        matchedExtension: String,
        formatGroup: MediaFormatGroup? = nil,
        codeLanguage: String? = nil,
        codeTags: [String] = [],
        reason: String
    ) {
        self.category = category
        self.matchedExtension = matchedExtension
        self.formatGroup = formatGroup
        self.codeLanguage = codeLanguage
        self.codeTags = codeTags
        self.reason = reason
    }
}

/// Represents a single indexed file stored in memory for fast classification, search, and filtering.
public struct IndexedFile: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public let nameLower: String
    public let pathLower: String
    /// Precomputed CamelCase / separator initials (e.g. `"pms"` for `PharmacyManagementService.java`).
    public let acronym: String
    /// Tokenized words from filename and relative path for fast token/acronym matching.
    public let nameTokens: [String]
    public let fileExtension: String
    public let parentDirectory: String
    public let parentName: String
    public let rootFolderPath: String
    public let relativePath: String
    public let size: Int64
    public let dateModified: Date
    public let dateCreated: Date
    public let isHidden: Bool
    public let isPackage: Bool
    public let utTypeIdentifier: String?
    public var classification: ClassificationResult

    public var category: FileCategory? { classification.category }
    public var effectiveExtension: String {
        classification.matchedExtension.isEmpty ? fileExtension : classification.matchedExtension
    }

    public init(
        id: UUID = UUID(),
        url: URL,
        rootFolderURL: URL,
        size: Int64,
        dateModified: Date,
        dateCreated: Date,
        isHidden: Bool,
        isPackage: Bool = false,
        utTypeIdentifier: String?,
        classification: ClassificationResult
    ) {
        self.id = id
        self.url = url
        self.path = url.path
        let fileName = url.lastPathComponent
        self.name = fileName
        self.nameLower = fileName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).lowercased()
        let rootPath = rootFolderURL.standardizedFileURL.path
        self.rootFolderPath = rootPath
        let stdPath = url.standardizedFileURL.path
        let rel: String
        if stdPath.hasPrefix(rootPath + "/") {
            rel = String(stdPath.dropFirst(rootPath.count + 1))
        } else {
            rel = fileName
        }
        self.relativePath = rel
        self.pathLower = rel.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).lowercased()
        let parentURL = url.deletingLastPathComponent()
        self.parentDirectory = parentURL.path
        self.parentName = parentURL.lastPathComponent
        self.fileExtension = url.pathExtension.lowercased()
        self.size = size
        self.dateModified = dateModified
        self.dateCreated = dateCreated
        self.isHidden = isHidden
        self.isPackage = isPackage
        self.utTypeIdentifier = utTypeIdentifier
        self.classification = classification

        let stem = Self.stemForTokenization(fileName: fileName)
        let tokens = Self.tokenizeIdentifier(stem)
        self.nameTokens = tokens
        self.acronym = tokens.compactMap { $0.first }.map(String.init).joined()
    }

    private static func stemForTokenization(fileName: String) -> String {
        if let dotIdx = fileName.lastIndex(of: "."), dotIdx != fileName.startIndex {
            return String(fileName[..<dotIdx])
        }
        return fileName
    }

    /// Splits CamelCase, PascalCase, snake_case, kebab-case, dot.case, and numbers into lowercase word tokens.
    public static func tokenizeIdentifier(_ input: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        let scalars = Array(input.unicodeScalars)

        for i in scalars.indices {
            let s = scalars[i]
            if CharacterSet.alphanumerics.contains(s) == false {
                if !current.isEmpty {
                    tokens.append(current.lowercased())
                    current = ""
                }
                continue
            }

            let ch = Character(s)
            let isUpper = CharacterSet.uppercaseLetters.contains(s)
            let isDigit = CharacterSet.decimalDigits.contains(s)

            if !current.isEmpty {
                let prev = scalars[i - 1]
                let prevLower = CharacterSet.lowercaseLetters.contains(prev)
                let prevUpper = CharacterSet.uppercaseLetters.contains(prev)
                let prevDigit = CharacterSet.decimalDigits.contains(prev)
                let nextIsLower = (i + 1 < scalars.count) && CharacterSet.lowercaseLetters.contains(scalars[i + 1])

                // Boundary on lower->Upper (e.g. "fileName"), acronym->Word ("XMLParser"), letter<->digit
                if (isUpper && prevLower) ||
                   (isUpper && prevUpper && nextIsLower) ||
                   (isDigit != prevDigit && !prevUpper) {
                    tokens.append(current.lowercased())
                    current = ""
                }
            }
            current.append(ch)
        }
        if !current.isEmpty {
            tokens.append(current.lowercased())
        }
        return tokens
    }
}
