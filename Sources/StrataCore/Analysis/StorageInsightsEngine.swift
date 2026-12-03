import Foundation

/// Aggregates storage metrics, per-category counts, top extensions, and largest files.
public struct StorageInsightsEngine: Sendable {
    public init() {}

    public func summarize(files: [IndexedFile], largestLimit: Int = 25) -> StorageInsightsSummary {
        var totalBytes: Int64 = 0
        var classifiedCount = 0
        var unclassifiedCount = 0

        var countsByCategory: [FileCategory: Int] = [:]
        var bytesByCategory: [FileCategory: Int64] = [:]
        var extStatsByCategory: [FileCategory: [String: (count: Int, bytes: Int64)]] = [:]

        for file in files {
            totalBytes += file.size
            guard let category = file.category else {
                unclassifiedCount += 1
                continue
            }
            classifiedCount += 1
            countsByCategory[category, default: 0] += 1
            bytesByCategory[category, default: 0] += file.size

            let extKey = file.effectiveExtension.isEmpty ? "(no ext)" : file.effectiveExtension
            var current = extStatsByCategory[category, default: [:]][extKey] ?? (0, 0)
            current.count += 1
            current.bytes += file.size
            extStatsByCategory[category, default: [:]][extKey] = current
        }

        let breakdown: [CategoryStorageSummary] = FileCategory.allCases.map { category in
            let rawExtMap = extStatsByCategory[category] ?? [:]
            let sortedExts = rawExtMap
                .map { ExtensionUsageStat(ext: $0.key, fileCount: $0.value.count, totalBytes: $0.value.bytes) }
                .sorted {
                    if $0.totalBytes != $1.totalBytes { return $0.totalBytes > $1.totalBytes }
                    return $0.fileCount > $1.fileCount
                }
            return CategoryStorageSummary(
                category: category,
                fileCount: countsByCategory[category] ?? 0,
                totalBytes: bytesByCategory[category] ?? 0,
                topExtensions: Array(sortedExts.prefix(12))
            )
        }

        let largest = files
            .sorted {
                if $0.size != $1.size { return $0.size > $1.size }
                return $0.name < $1.name
            }
            .prefix(largestLimit)

        return StorageInsightsSummary(
            totalFiles: files.count,
            classifiedFiles: classifiedCount,
            unclassifiedFiles: unclassifiedCount,
            totalBytes: totalBytes,
            categoryBreakdown: breakdown,
            largestFiles: Array(largest)
        )
    }
}
