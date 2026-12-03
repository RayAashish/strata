import CryptoKit
import Foundation

/// Exact duplicate finder using a 3-stage pipeline:
/// 1. Size bucketing (`O(N)`)
/// 2. Fast head+tail partial SHA-256 fingerprint (8 KB + 8 KB)
/// 3. Streaming full-file SHA-256 verification (256 KB chunks)
public struct DuplicateDetector: Sendable {
    private static let partialWindowBytes = 8_192
    private static let streamChunkBytes = 262_144

    public init() {}

    public func findDuplicates(
        in files: [IndexedFile],
        minimumSizeBytes: Int64 = 1,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async -> [DuplicateGroup] {
        var sizeBuckets: [Int64: [IndexedFile]] = [:]
        for file in files where file.size >= minimumSizeBytes && !file.isPackage {
            sizeBuckets[file.size, default: []].append(file)
        }

        let candidateBuckets = sizeBuckets.values.filter { $0.count >= 2 }
        guard !candidateBuckets.isEmpty else {
            onProgress?(1.0)
            return []
        }

        var groups: [DuplicateGroup] = []
        let totalCandidates = candidateBuckets.reduce(0) { $0 + $1.count }
        var processed = 0

        for bucket in candidateBuckets {
            if Task.isCancelled { break }

            // Stage 2: Partial hash check
            var partialBuckets: [String: [IndexedFile]] = [:]
            for file in bucket {
                if Task.isCancelled { break }
                if let partial = partialSHA256(url: file.url, fileSize: file.size) {
                    partialBuckets[partial, default: []].append(file)
                }
                processed += 1
            }

            // Stage 3: Full streaming hash only for partial collisions
            for (_, collisionGroup) in partialBuckets where collisionGroup.count >= 2 {
                if Task.isCancelled { break }
                var fullBuckets: [String: [IndexedFile]] = [:]
                for file in collisionGroup {
                    if Task.isCancelled { break }
                    if let full = fullSHA256(url: file.url) {
                        fullBuckets[full, default: []].append(file)
                    }
                }
                for (digest, matches) in fullBuckets where matches.count >= 2 {
                    let ordered = matches.sorted {
                        if $0.dateModified != $1.dateModified {
                            return $0.dateModified < $1.dateModified
                        }
                        return $0.path < $1.path
                    }
                    groups.append(DuplicateGroup(
                        sha256: digest,
                        fileSize: ordered[0].size,
                        files: ordered
                    ))
                }
            }

            onProgress?(min(1.0, Double(processed) / Double(max(1, totalCandidates))))
        }

        onProgress?(1.0)
        return groups.sorted {
            if $0.wastedBytes != $1.wastedBytes {
                return $0.wastedBytes > $1.wastedBytes
            }
            return $0.files.count > $1.files.count
        }
    }

    private func partialSHA256(url: URL, fileSize: Int64) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        do {
            if let headData = try handle.read(upToCount: Self.partialWindowBytes) {
                hasher.update(data: headData)
            }

            if fileSize > Int64(Self.partialWindowBytes * 2) {
                let tailOffset = UInt64(fileSize - Int64(Self.partialWindowBytes))
                try handle.seek(toOffset: tailOffset)
                if let tailData = try handle.read(upToCount: Self.partialWindowBytes) {
                    hasher.update(data: tailData)
                }
            } else if fileSize > Int64(Self.partialWindowBytes) {
                if let rest = try handle.readToEnd() {
                    hasher.update(data: rest)
                }
            }
        } catch {
            return nil
        }

        return hexString(hasher.finalize())
    }

    private func fullSHA256(url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        do {
            while true {
                if Task.isCancelled { return nil }
                // FileHandle.read(upToCount:) returns nil at EOF.
                guard let chunk = try handle.read(upToCount: Self.streamChunkBytes), !chunk.isEmpty else {
                    break
                }
                hasher.update(data: chunk)
            }
        } catch {
            return nil
        }
        return hexString(hasher.finalize())
    }

    private func hexString(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
