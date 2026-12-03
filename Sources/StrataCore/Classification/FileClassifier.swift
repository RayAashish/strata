import Foundation
import UniformTypeIdentifiers

/// Deterministic, UTType-aware file classifier across Audio, Video, Images, Documents, and configurable Code rules.
public struct FileClassifier: Sendable {
    public let codeConfiguration: CodeExtensionConfiguration

    // Pre-indexed lookup tables built at init for O(1) classification throughput.
    private let compoundCodeMap: [String: [(label: String, isTopTen: Bool)]]
    private let singleCodeMap: [String: [(label: String, isTopTen: Bool)]]
    private let exactFilenameCodeMap: [String: String]
    private let disabledTopTenOnlyExtensions: Set<String>

    public init(codeConfiguration: CodeExtensionConfiguration = .default) {
        self.codeConfiguration = codeConfiguration

        var compound: [String: [(String, Bool)]] = [:]
        var single: [String: [(String, Bool)]] = [:]
        var exactNames: [String: String] = [:]
        var enabledAll = Set<String>()
        var disabledTop = Set<String>()

        for lang in codeConfiguration.topLanguages {
            if lang.isEnabled {
                for ext in lang.extensions {
                    enabledAll.insert(ext)
                    if ext.contains(".") {
                        compound[ext, default: []].append((lang.displayName, true))
                    } else {
                        single[ext, default: []].append((lang.displayName, true))
                    }
                }
            } else {
                for ext in lang.extensions {
                    disabledTop.insert(ext)
                }
            }
        }

        for rule in codeConfiguration.customRules where rule.isEnabled {
            let pattern = rule.pattern
            guard !pattern.isEmpty else { continue }
            enabledAll.insert(pattern)
            if rule.matchesExactFilename {
                exactNames[pattern] = rule.groupName
            }
            if pattern.contains(".") {
                compound[pattern, default: []].append((rule.groupName, false))
            } else {
                single[pattern, default: []].append((rule.groupName, false))
            }
        }

        // Remove any extension that is enabled elsewhere or dual-purpose (e.g., toml, ts)
        self.disabledTopTenOnlyExtensions = disabledTop
            .subtracting(enabledAll)
            .subtracting(ExtensionCatalog.dualPurposeExtensions)

        self.compoundCodeMap = compound
        self.singleCodeMap = single
        self.exactFilenameCodeMap = exactNames
    }

    /// Classifies a file from its filename, optional UTType, and optional on-disk URL/size (used for ambiguous `.ts` inspection).
    public func classify(fileName: String, utType: UTType? = nil, fileURL: URL? = nil, fileSize: Int64? = nil) -> ClassificationResult {
        let lowerName = fileName.lowercased()
        let singleExt = (fileName as NSString).pathExtension.lowercased()
        let resolvedUTType = utType ?? (!singleExt.isEmpty ? UTType(filenameExtension: singleExt) : nil)

        // 1. Check compound Code suffixes longest-first (e.g. "d.ts", "blade.php", "gradle.kts").
        let compoundCandidates = Self.compoundSuffixCandidates(for: lowerName)
        for suffix in compoundCandidates {
            if let matches = compoundCodeMap[suffix], !matches.isEmpty {
                let orderedLabels = Self.orderedUniqueLabels(matches)
                return ClassificationResult(
                    category: .code,
                    matchedExtension: suffix,
                    codeLanguage: orderedLabels.first,
                    codeTags: orderedLabels,
                    reason: "Code compound suffix (.\(suffix))"
                )
            }
        }

        // 2. Check exact/prefix filename rules for extensionless or special Code files (e.g. "Dockerfile", "Dockerfile.prod", "Makefile").
        if let exactMatch = matchExactCodeFilename(lowerName: lowerName) {
            return ClassificationResult(
                category: .code,
                matchedExtension: exactMatch.pattern,
                codeLanguage: exactMatch.group,
                codeTags: [exactMatch.group],
                reason: "Code filename rule (\(exactMatch.pattern))"
            )
        }

        // 3. Disambiguate `.ts` (TypeScript source vs MPEG-2 Transport Stream binary).
        // Skip opening small files (< 64 KB) during bulk scans since real MPEG-TS streams exceed 64 KB.
        if singleExt == "ts", let matches = singleCodeMap["ts"], !matches.isEmpty {
            let shouldSniffBytes = (fileSize == nil || fileSize! >= 65_536)
            if shouldSniffBytes, let fileURL, Self.looksLikeMPEGTransportStream(url: fileURL) {
                return ClassificationResult(
                    category: .video,
                    matchedExtension: "ts",
                    formatGroup: .videoBroadcastStream,
                    reason: "MPEG-TS sync packet signature (0x47)"
                )
            }
            let orderedLabels = Self.orderedUniqueLabels(matches)
            return ClassificationResult(
                category: .code,
                matchedExtension: "ts",
                codeLanguage: orderedLabels.first,
                codeTags: orderedLabels,
                reason: "Code extension (.ts)"
            )
        }

        // 4. Standard single-extension Code match (Top 10 languages + enabled custom rules).
        if !singleExt.isEmpty, let matches = singleCodeMap[singleExt], !matches.isEmpty {
            let orderedLabels = Self.orderedUniqueLabels(matches, lowerFileName: lowerName, ext: singleExt)
            return ClassificationResult(
                category: .code,
                matchedExtension: singleExt,
                codeLanguage: orderedLabels.first,
                codeTags: orderedLabels,
                reason: "Code extension (.\(singleExt))"
            )
        }

        // 5. Images (extension catalog + UTType.image + MIME fallback).
        if ExtensionCatalog.allImageExtensions.contains(singleExt) {
            return ClassificationResult(
                category: .images,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.imageGroup(for: singleExt),
                reason: "Image format (.\(singleExt))"
            )
        }
        if let ut = resolvedUTType, ut.conforms(to: .image) || ut.preferredMIMEType?.hasPrefix("image/") == true {
            return ClassificationResult(
                category: .images,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.imageGroup(for: singleExt),
                reason: "UTType image conformance (\(ut.identifier))"
            )
        }

        // 6. Audio (extension catalog + UTType.audio + MIME fallback).
        if ExtensionCatalog.allAudioExtensions.contains(singleExt) {
            return ClassificationResult(
                category: .audio,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.audioGroup(for: singleExt),
                reason: "Audio format (.\(singleExt))"
            )
        }
        if let ut = resolvedUTType, ut.conforms(to: .audio) || ut.preferredMIMEType?.hasPrefix("audio/") == true {
            return ClassificationResult(
                category: .audio,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.audioGroup(for: singleExt),
                reason: "UTType audio conformance (\(ut.identifier))"
            )
        }

        // 7. Video (extension catalog + UTType.movie / UTType.video + MIME fallback).
        if ExtensionCatalog.allVideoExtensions.contains(singleExt) {
            return ClassificationResult(
                category: .video,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.videoGroup(for: singleExt),
                reason: "Video format (.\(singleExt))"
            )
        }
        if let ut = resolvedUTType,
           ut.conforms(to: .movie) || ut.conforms(to: .video) || ut.preferredMIMEType?.hasPrefix("video/") == true {
            return ClassificationResult(
                category: .video,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.videoGroup(for: singleExt),
                reason: "UTType video conformance (\(ut.identifier))"
            )
        }

        // 8. Documents (extension catalog + well-known extensionless doc files + UTType document/compositeContent fallback).
        if ExtensionCatalog.allDocumentExtensions.contains(singleExt) {
            return ClassificationResult(
                category: .documents,
                matchedExtension: singleExt,
                formatGroup: ExtensionCatalog.documentGroup(for: singleExt, utType: resolvedUTType),
                reason: "Document format (.\(singleExt))"
            )
        }
        if singleExt.isEmpty && ExtensionCatalog.extensionlessDocumentNames.contains(lowerName) {
            return ClassificationResult(
                category: .documents,
                matchedExtension: lowerName,
                formatGroup: .docWordText,
                reason: "Document filename (\(fileName))"
            )
        }
        if !disabledTopTenOnlyExtensions.contains(singleExt), let ut = resolvedUTType {
            let isDocumentUTType =
                ut.conforms(to: .compositeContent) ||
                ut.conforms(to: .pdf) ||
                ut.conforms(to: .epub) ||
                ut.conforms(to: .spreadsheet) ||
                ut.conforms(to: .presentation) ||
                ut.conforms(to: .rtf) ||
                ut.conforms(to: .rtfd) ||
                ut.conforms(to: .plainText) ||
                (ut.conforms(to: .text) && !ut.conforms(to: .sourceCode))
            if isDocumentUTType {
                return ClassificationResult(
                    category: .documents,
                    matchedExtension: singleExt,
                    formatGroup: ExtensionCatalog.documentGroup(for: singleExt, utType: ut),
                    reason: "UTType document conformance (\(ut.identifier))"
                )
            }
        }

        // 9. Unclassified binary, archive, or disabled code language file.
        return ClassificationResult(
            category: nil,
            matchedExtension: singleExt,
            reason: singleExt.isEmpty ? "Unclassified file" : "Unclassified (.\(singleExt))"
        )
    }

    /// Reclassifies an existing `IndexedFile` using the current `CodeExtensionConfiguration`.
    public func reclassify(_ file: IndexedFile) -> IndexedFile {
        var copy = file
        let ut = file.utTypeIdentifier.flatMap { UTType($0) }
        copy.classification = classify(fileName: file.name, utType: ut, fileURL: file.url, fileSize: file.size)
        return copy
    }

    // MARK: - Helpers

    /// Extracts multi-dot suffixes longest-first (e.g. `"api.types.d.ts"` -> `["types.d.ts", "d.ts"]`).
    private static func compoundSuffixCandidates(for lowerFileName: String) -> [String] {
        let parts = lowerFileName.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3 else { return [] }
        // Ignore leading dot for dotfiles like `.eslintrc.json` unless >= 3 non-empty segments
        var candidates: [String] = []
        for startIdx in 1..<(parts.count - 1) {
            let candidate = parts[startIdx...].joined(separator: ".")
            if !candidate.isEmpty && !candidate.hasPrefix(".") {
                candidates.append(candidate)
            }
        }
        return candidates
    }

    private func matchExactCodeFilename(lowerName: String) -> (pattern: String, group: String)? {
        if let group = exactFilenameCodeMap[lowerName] {
            return (lowerName, group)
        }
        for (pattern, group) in exactFilenameCodeMap where lowerName.hasPrefix(pattern + ".") {
            return (pattern, group)
        }
        return nil
    }

    private static func orderedUniqueLabels(
        _ matches: [(label: String, isTopTen: Bool)],
        lowerFileName: String = "",
        ext: String = ""
    ) -> [String] {
        var result: [String] = []
        // For `.kts`, prioritize Kotlin unless it is a Gradle build script (`*.gradle.kts`), where Java/Gradle or Kotlin both apply.
        let sortedMatches: [(label: String, isTopTen: Bool)]
        if ext == "kts" {
            let preferJava = lowerFileName.hasSuffix("gradle.kts")
            sortedMatches = matches.sorted { lhs, rhs in
                if preferJava {
                    return lhs.label == "Java" && rhs.label != "Java"
                } else {
                    return lhs.label == "Kotlin" && rhs.label != "Kotlin"
                }
            }
        } else {
            sortedMatches = matches
        }
        for item in sortedMatches where !result.contains(item.label) {
            result.append(item.label)
        }
        return result
    }

    /// Reads up to 189 bytes to detect MPEG-2 Transport Stream sync packets (`0x47` at byte 0 and byte 188).
    private static func looksLikeMPEGTransportStream(url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 189), data.count == 189 else { return false }
        return data[0] == 0x47 && data[188] == 0x47
    }
}
