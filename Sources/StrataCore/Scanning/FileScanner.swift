import Foundation
import UniformTypeIdentifiers

/// Live progress snapshot emitted during concurrent filesystem scans.
public struct ScanProgress: Sendable, Hashable {
    public let scannedFiles: Int
    public let classifiedFiles: Int
    public let totalBytes: Int64
    public let currentDirectory: String
    public let elapsedSeconds: TimeInterval

    public init(
        scannedFiles: Int,
        classifiedFiles: Int,
        totalBytes: Int64,
        currentDirectory: String,
        elapsedSeconds: TimeInterval
    ) {
        self.scannedFiles = scannedFiles
        self.classifiedFiles = classifiedFiles
        self.totalBytes = totalBytes
        self.currentDirectory = currentDirectory
        self.elapsedSeconds = elapsedSeconds
    }
}

/// Non-fatal permission or I/O warning encountered during scan.
public struct ScanWarning: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let path: String
    public let message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }
}

/// Result returned by a completed directory scan.
public struct ScanOutcome: Sendable {
    public let files: [IndexedFile]
    public let warnings: [ScanWarning]
    public let durationSeconds: TimeInterval
    public let wasCancelled: Bool
    public let reusedIncrementalCount: Int

    public init(
        files: [IndexedFile],
        warnings: [ScanWarning],
        durationSeconds: TimeInterval,
        wasCancelled: Bool,
        reusedIncrementalCount: Int
    ) {
        self.files = files
        self.warnings = warnings
        self.durationSeconds = durationSeconds
        self.wasCancelled = wasCancelled
        self.reusedIncrementalCount = reusedIncrementalCount
    }
}

/// High-throughput concurrent directory scanner powered by Swift Concurrency (`TaskGroup`)
/// with bounded parallelism, skip rules, package awareness, cancellation, and incremental reuse.
public actor FileScanner {
    private static let resourceKeys: [URLResourceKey] = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isPackageKey,
        .isSymbolicLinkKey,
        .isHiddenKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .creationDateKey,
        .contentTypeKey
    ]

    private static let bundlePackageDocumentExtensions: Set<String> = [
        "rtfd", "pages", "numbers", "key", "keynote"
    ]

    public init() {}

    public func scan(
        roots: [URL],
        classifier: FileClassifier,
        preferences: ScannerPreferences,
        previousFilesByPath: [String: IndexedFile] = [:],
        onProgress: (@Sendable (ScanProgress) -> Void)? = nil
    ) async -> ScanOutcome {
        let start = CFAbsoluteTimeGetCurrent()
        let coordinator = ScanStateCoordinator(
            roots: roots.map(\.standardizedFileURL),
            classifier: classifier,
            preferences: preferences,
            previousFilesByPath: previousFilesByPath,
            startTime: start,
            onProgress: onProgress
        )

        let workerCount = max(2, min(8, ProcessInfo.processInfo.activeProcessorCount))

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<workerCount {
                group.addTask {
                    await coordinator.runWorker()
                }
            }
            await group.waitForAll()
        }

        return await coordinator.finalizeOutcome()
    }
}

// MARK: - Internal Concurrent Work Queue Coordinator

private actor ScanStateCoordinator {
    private struct QueueEntry: Sendable {
        let directory: URL
        let root: URL
    }

    private var queue: [QueueEntry] = []
    private var visitedRealPaths: Set<String> = []
    private var activeWorkers = 0
    private var waiters: [CheckedContinuation<QueueEntry?, Never>] = []

    private var collectedFiles: [IndexedFile] = []
    private var warnings: [ScanWarning] = []
    private var totalBytes: Int64 = 0
    private var classifiedCount = 0
    private var reusedCount = 0
    private var lastProgressReportTime: CFAbsoluteTime = 0

    private let classifier: FileClassifier
    private let preferences: ScannerPreferences
    private let previousFilesByPath: [String: IndexedFile]
    private let startTime: CFAbsoluteTime
    private let onProgress: (@Sendable (ScanProgress) -> Void)?

    private static let resourceKeys: [URLResourceKey] = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isPackageKey,
        .isSymbolicLinkKey,
        .isHiddenKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .creationDateKey,
        .contentTypeKey
    ]

    private static let documentPackageExtensions: Set<String> = [
        "rtfd", "pages", "numbers", "key", "keynote"
    ]

    init(
        roots: [URL],
        classifier: FileClassifier,
        preferences: ScannerPreferences,
        previousFilesByPath: [String: IndexedFile],
        startTime: CFAbsoluteTime,
        onProgress: (@Sendable (ScanProgress) -> Void)?
    ) {
        self.classifier = classifier
        self.preferences = preferences
        self.previousFilesByPath = previousFilesByPath
        self.startTime = startTime
        self.onProgress = onProgress

        for root in roots {
            let resolved = root.resolvingSymlinksInPath().standardizedFileURL
            if visitedRealPaths.insert(resolved.path).inserted {
                queue.append(QueueEntry(directory: root, root: root))
            }
        }
    }

    nonisolated func runWorker() async {
        while !Task.isCancelled {
            guard let entry = await nextDirectory() else {
                return
            }

            let batch = scanSingleDirectory(entry: entry)
            if Task.isCancelled {
                await finishWorkItem(newDirectories: [], files: [], warnings: batch.warnings, currentDir: entry.directory.path, reused: 0)
                return
            }

            await finishWorkItem(
                newDirectories: batch.subdirectories,
                files: batch.files,
                warnings: batch.warnings,
                currentDir: entry.directory.path,
                reused: batch.reusedCount
            )
        }
    }

    private func nextDirectory() async -> QueueEntry? {
        if Task.isCancelled { return nil }
        if !queue.isEmpty {
            activeWorkers += 1
            return queue.removeFirst()
        }
        if activeWorkers == 0 {
            return nil
        }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    private func finishWorkItem(
        newDirectories: [QueueEntry],
        files: [IndexedFile],
        warnings newWarnings: [ScanWarning],
        currentDir: String,
        reused: Int
    ) {
        activeWorkers = max(0, activeWorkers - 1)

        if !Task.isCancelled {
            for entry in newDirectories {
                let realPath = entry.directory.resolvingSymlinksInPath().standardizedFileURL.path
                if visitedRealPaths.insert(realPath).inserted {
                    queue.append(entry)
                }
            }
            if !files.isEmpty {
                collectedFiles.append(contentsOf: files)
                for f in files {
                    totalBytes += f.size
                    if f.category != nil {
                        classifiedCount += 1
                    }
                }
                reusedCount += reused
            }
            if !newWarnings.isEmpty {
                warnings.append(contentsOf: newWarnings)
            }
        }

        // Wake waiting workers if new directories arrived, or signal completion if all work drained.
        while !waiters.isEmpty && !queue.isEmpty && !Task.isCancelled {
            let cont = waiters.removeFirst()
            let next = queue.removeFirst()
            activeWorkers += 1
            cont.resume(returning: next)
        }
        if (queue.isEmpty && activeWorkers == 0) || Task.isCancelled {
            while !waiters.isEmpty {
                let cont = waiters.removeFirst()
                cont.resume(returning: nil)
            }
        }

        let now = CFAbsoluteTimeGetCurrent()
        if let onProgress, (now - lastProgressReportTime >= 0.12 || (queue.isEmpty && activeWorkers == 0)) {
            lastProgressReportTime = now
            let snapshot = ScanProgress(
                scannedFiles: collectedFiles.count,
                classifiedFiles: classifiedCount,
                totalBytes: totalBytes,
                currentDirectory: currentDir,
                elapsedSeconds: now - startTime
            )
            onProgress(snapshot)
        }
    }

    private nonisolated func scanSingleDirectory(entry: QueueEntry) -> (
        subdirectories: [QueueEntry],
        files: [IndexedFile],
        warnings: [ScanWarning],
        reusedCount: Int
    ) {
        let fm = FileManager.default
        let dir = entry.directory
        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: Self.resourceKeys,
                options: []
            )
        } catch {
            return ([], [], [ScanWarning(path: dir.path, message: error.localizedDescription)], 0)
        }

        var subdirs: [QueueEntry] = []
        var files: [IndexedFile] = []
        var reused = 0
        files.reserveCapacity(contents.count)

        for itemURL in contents {
            if Task.isCancelled { break }
            let name = itemURL.lastPathComponent
            if name == "." || name == ".." { continue }

            guard let values = try? itemURL.resourceValues(forKeys: Set(Self.resourceKeys)) else {
                continue
            }

            let isSymlink = values.isSymbolicLink ?? false
            if isSymlink && !preferences.followSymlinks {
                continue
            }

            let isDirectory = values.isDirectory ?? false
            let isPackage = values.isPackage ?? false
            let isHidden = (values.isHidden ?? false) || name.hasPrefix(".")

            if isDirectory {
                // Skip build/dependency folders when toggled
                if preferences.skipHeavyBuildDirectories && preferences.skippedDirectoryNames.contains(name) {
                    continue
                }
                // Treat document packages (`.rtfd`, `.pages`, `.numbers`, `.key`) as single classified items
                let ext = itemURL.pathExtension.lowercased()
                if isPackage && Self.documentPackageExtensions.contains(ext) {
                    let fileItem = buildOrReuseIndexedFile(
                        url: itemURL,
                        root: entry.root,
                        values: values,
                        isHidden: isHidden,
                        isPackage: true
                    )
                    if fileItem.reused { reused += 1 }
                    files.append(fileItem.file)
                    continue
                }
                // Skip other macOS bundles (`.app`, `.framework`, `.xcodeproj`) internals when skipping build dirs
                if isPackage && preferences.skipHeavyBuildDirectories {
                    continue
                }
                if isHidden && !preferences.scanHiddenDirectories && !preferences.skippedDirectoryNames.contains(name) {
                    // Allow scanning inside hidden folders only if configured (except `.git` etc. already skipped)
                    continue
                }
                subdirs.append(QueueEntry(directory: itemURL, root: entry.root))
                continue
            }

            if values.isRegularFile == true {
                let item = buildOrReuseIndexedFile(
                    url: itemURL,
                    root: entry.root,
                    values: values,
                    isHidden: isHidden,
                    isPackage: false
                )
                if item.reused { reused += 1 }
                files.append(item.file)
            }
        }

        return (subdirs, files, [], reused)
    }

    private nonisolated func buildOrReuseIndexedFile(
        url: URL,
        root: URL,
        values: URLResourceValues,
        isHidden: Bool,
        isPackage: Bool
    ) -> (file: IndexedFile, reused: Bool) {
        let size = Int64(values.fileSize ?? 0)
        let modDate = values.contentModificationDate ?? Date.distantPast
        let createdDate = values.creationDate ?? modDate
        let utType = values.contentType

        if let existing = previousFilesByPath[url.path],
           existing.size == size,
           abs(existing.dateModified.timeIntervalSince(modDate)) < 0.001,
           existing.isHidden == isHidden {
            // Re-classify cheaply in memory in case Code rules changed since last scan
            let updated = classifier.reclassify(existing)
            return (updated, true)
        }

        let classification = classifier.classify(
            fileName: url.lastPathComponent,
            utType: utType,
            fileURL: url,
            fileSize: size
        )

        let indexed = IndexedFile(
            url: url,
            rootFolderURL: root,
            size: size,
            dateModified: modDate,
            dateCreated: createdDate,
            isHidden: isHidden,
            isPackage: isPackage,
            utTypeIdentifier: utType?.identifier,
            classification: classification
        )
        return (indexed, false)
    }

    func finalizeOutcome() -> ScanOutcome {
        let duration = CFAbsoluteTimeGetCurrent() - startTime
        return ScanOutcome(
            files: collectedFiles,
            warnings: warnings,
            durationSeconds: duration,
            wasCancelled: Task.isCancelled,
            reusedIncrementalCount: reusedCount
        )
    }
}
