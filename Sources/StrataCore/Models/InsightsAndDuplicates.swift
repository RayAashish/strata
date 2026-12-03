import Foundation

/// Per-category count & total byte size summary.
public struct CategoryStorageSummary: Identifiable, Hashable, Sendable {
    public var id: FileCategory { category }
    public let category: FileCategory
    public let fileCount: Int
    public let totalBytes: Int64
    public let topExtensions: [ExtensionUsageStat]

    public init(
        category: FileCategory,
        fileCount: Int,
        totalBytes: Int64,
        topExtensions: [ExtensionUsageStat]
    ) {
        self.category = category
        self.fileCount = fileCount
        self.totalBytes = totalBytes
        self.topExtensions = topExtensions
    }
}

/// Usage counts & size per extension.
public struct ExtensionUsageStat: Identifiable, Hashable, Sendable {
    public var id: String { ext }
    public let ext: String
    public let fileCount: Int
    public let totalBytes: Int64

    public init(ext: String, fileCount: Int, totalBytes: Int64) {
        self.ext = ext
        self.fileCount = fileCount
        self.totalBytes = totalBytes
    }
}

/// Overall storage analytics snapshot for indexed files.
public struct StorageInsightsSummary: Hashable, Sendable {
    public let totalFiles: Int
    public let classifiedFiles: Int
    public let unclassifiedFiles: Int
    public let totalBytes: Int64
    public let categoryBreakdown: [CategoryStorageSummary]
    public let largestFiles: [IndexedFile]

    public init(
        totalFiles: Int,
        classifiedFiles: Int,
        unclassifiedFiles: Int,
        totalBytes: Int64,
        categoryBreakdown: [CategoryStorageSummary],
        largestFiles: [IndexedFile]
    ) {
        self.totalFiles = totalFiles
        self.classifiedFiles = classifiedFiles
        self.unclassifiedFiles = unclassifiedFiles
        self.totalBytes = totalBytes
        self.categoryBreakdown = categoryBreakdown
        self.largestFiles = largestFiles
    }
}

/// Exact content duplicate group verified by SHA-256 hashing.
public struct DuplicateGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let sha256: String
    public let fileSize: Int64
    public let files: [IndexedFile]

    public var wastedBytes: Int64 {
        guard files.count > 1 else { return 0 }
        return fileSize * Int64(files.count - 1)
    }

    public init(sha256: String, fileSize: Int64, files: [IndexedFile]) {
        self.id = sha256
        self.sha256 = sha256
        self.fileSize = fileSize
        self.files = files
    }
}

/// Record of a trashed file allowing single-click Undo Restore from Trash.
public struct TrashedFileRecord: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let originalURL: URL
    public let trashedURL: URL
    public let trashedAt: Date
    public let fileName: String

    public init(
        id: UUID = UUID(),
        originalURL: URL,
        trashedURL: URL,
        trashedAt: Date = Date()
    ) {
        self.id = id
        self.originalURL = originalURL
        self.trashedURL = trashedURL
        self.trashedAt = trashedAt
        self.fileName = originalURL.lastPathComponent
    }
}
