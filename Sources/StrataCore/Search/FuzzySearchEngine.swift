import Foundation

/// Deterministic, tunable fuzzy search engine supporting:
/// - Exact, prefix, and substring matching
/// - CamelCase / snake_case / kebab-case acronym matching (`pms` -> `PharmacyManagementService.java`)
/// - Adjacent transpositions and typos via bounded Damerau-Levenshtein distance (`swfit` -> `swift`)
/// - Out-of-order subsequence matching with word-boundary and contiguous run bonuses
/// - Multi-token and path/folder matching (`services/auth` or `src model swift`)
public struct FuzzySearchEngine: Sendable {
    public init() {}

    public func match(
        file: IndexedFile,
        query rawQuery: String,
        sensitivity: FuzzySensitivity
    ) -> FuzzyMatchResult? {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let foldedQuery = trimmed
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()

        // Split multi-token queries on spaces or path separators (`/`).
        let tokens = foldedQuery
            .components(separatedBy: CharacterSet(charactersIn: " /\t"))
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else { return nil }

        if tokens.count == 1 && !foldedQuery.contains("/") {
            return scoreSingleToken(tokens[0], file: file, sensitivity: sensitivity)
        } else {
            return scoreMultiToken(tokens, rawFoldedQuery: foldedQuery, file: file, sensitivity: sensitivity)
        }
    }

    // MARK: - Single Token Scoring

    private func scoreSingleToken(
        _ token: String,
        file: IndexedFile,
        sensitivity: FuzzySensitivity
    ) -> FuzzyMatchResult? {
        let name = file.nameLower
        let path = file.pathLower
        let stem = Self.stemLower(name)
        var best: FuzzyMatchResult?

        func consider(_ candidate: FuzzyMatchResult?) {
            guard let candidate else { return }
            if best == nil || candidate.score > best!.score {
                best = candidate
            }
        }

        // 1. Exact filename or exact stem match
        if name == token || stem == token {
            let len = name == token ? name.utf16.count : stem.utf16.count
            consider(FuzzyMatchResult(
                score: name == token ? 1.0 : 0.98,
                kind: .exactFilename,
                nameHighlightRanges: [CharacterOffsetRange(location: 0, length: len)]
            ))
        }

        // 2. Prefix match on filename
        if name.hasPrefix(token) {
            consider(FuzzyMatchResult(
                score: min(0.96, 0.88 + 0.08 * (Double(token.count) / Double(max(1, name.count)))),
                kind: .prefix,
                nameHighlightRanges: [CharacterOffsetRange(location: 0, length: token.utf16.count)]
            ))
        }

        // 3. Substring match inside filename
        if let range = name.range(of: token) {
            let loc = name.utf16.distance(from: name.startIndex, to: range.lowerBound)
            let len = name.utf16.distance(from: range.lowerBound, to: range.upperBound)
            let boundaryBonus = (loc == 0 || Self.isWordBoundary(in: file.name, utf16Offset: loc)) ? 0.06 : 0.0
            let coverage = Double(token.count) / Double(max(1, name.count))
            let score = min(0.92, 0.76 + boundaryBonus + coverage * 0.10)
            consider(FuzzyMatchResult(
                score: score,
                kind: .substring,
                nameHighlightRanges: [CharacterOffsetRange(location: loc, length: len)]
            ))
        }

        // 4. Acronym / Initial matching (e.g. `pms` -> `PharmacyManagementService.java`)
        if let acronymResult = matchAcronym(token: token, file: file) {
            consider(acronymResult)
        }

        // 5. Subsequence matching in filename (with word-boundary & consecutive-run scoring)
        if let subseqResult = matchSubsequence(token: token, target: name, originalTarget: file.name, isPath: false) {
            consider(subseqResult)
        }

        // 6. Typo / transposition matching (Damerau-Levenshtein) against filename tokens and stem
        if let typoResult = matchTypoTolerant(token: token, file: file, sensitivity: sensitivity) {
            consider(typoResult)
        }

        // 7. Path / folder token fallback (matches relative folder path even if filename doesn't match)
        if let pathRange = path.range(of: token) {
            let loc = path.utf16.distance(from: path.startIndex, to: pathRange.lowerBound)
            let len = path.utf16.distance(from: pathRange.lowerBound, to: pathRange.upperBound)
            let score = min(0.74, 0.56 + 0.14 * (Double(token.count) / Double(max(1, path.count))))
            consider(FuzzyMatchResult(
                score: score,
                kind: .pathMatch,
                pathHighlightRanges: [CharacterOffsetRange(location: loc, length: len)]
            ))
        } else if let pathSubseq = matchSubsequence(token: token, target: path, originalTarget: file.relativePath, isPath: true) {
            // Path subsequence receives a mild discount relative to filename matches
            consider(FuzzyMatchResult(
                score: pathSubseq.score * 0.80,
                kind: .pathMatch,
                pathHighlightRanges: pathSubseq.pathHighlightRanges
            ))
        }

        guard let finalBest = best, finalBest.score >= sensitivity.minimumScore else {
            return nil
        }
        return finalBest
    }

    // MARK: - Multi-Token / Path Query Scoring

    private func scoreMultiToken(
        _ tokens: [String],
        rawFoldedQuery: String,
        file: IndexedFile,
        sensitivity: FuzzySensitivity
    ) -> FuzzyMatchResult? {
        var combinedScore = 0.0
        var nameRanges: [CharacterOffsetRange] = []
        var pathRanges: [CharacterOffsetRange] = []
        var primaryKind: FuzzyMatchKind = .pathMatch

        // Evaluate each token against filename OR relative path
        for token in tokens {
            if let singleMatch = scoreSingleToken(token, file: file, sensitivity: .forgiving) {
                combinedScore += singleMatch.score
                nameRanges.append(contentsOf: singleMatch.nameHighlightRanges)
                pathRanges.append(contentsOf: singleMatch.pathHighlightRanges)
                if singleMatch.kind != .pathMatch {
                    primaryKind = singleMatch.kind
                }
            } else {
                // Allow typo-tolerant match against folder components too
                let folderComponents = file.pathLower.split(separator: "/").map(String.init)
                let maxDist = sensitivity.maxEditsAllowed(forTokenLength: token.count)
                var matchedFolder = false
                if maxDist > 0 {
                    for comp in folderComponents {
                        let dist = Self.damerauLevenshtein(token, comp, maxDistance: maxDist)
                        if dist <= maxDist {
                            let sim = 1.0 - (Double(dist) / Double(max(token.count, comp.count)))
                            combinedScore += max(0.35, sim * 0.72)
                            if let r = file.pathLower.range(of: comp) {
                                let loc = file.pathLower.utf16.distance(from: file.pathLower.startIndex, to: r.lowerBound)
                                let len = file.pathLower.utf16.distance(from: r.lowerBound, to: r.upperBound)
                                pathRanges.append(CharacterOffsetRange(location: loc, length: len))
                            }
                            matchedFolder = true
                            break
                        }
                    }
                }
                if !matchedFolder {
                    return nil
                }
            }
        }

        var avgScore = combinedScore / Double(tokens.count)
        // Bonus if the full relative path contains the contiguous slash query
        if file.pathLower.contains(rawFoldedQuery) {
            avgScore = min(1.0, avgScore + 0.14)
        }

        guard avgScore >= sensitivity.minimumScore else { return nil }
        return FuzzyMatchResult(
            score: min(1.0, avgScore),
            kind: primaryKind,
            nameHighlightRanges: Self.mergeRanges(nameRanges),
            pathHighlightRanges: Self.mergeRanges(pathRanges)
        )
    }

    // MARK: - Acronym / Initials Matching

    private func matchAcronym(token: String, file: IndexedFile) -> FuzzyMatchResult? {
        guard token.count >= 2, !file.acronym.isEmpty else { return nil }

        // Check exact/prefix/subsequence against the file's word-initial acronym (`pms` vs `pms` or `pm`)
        let acronym = file.acronym
        guard let subRange = Self.subsequenceIndices(needle: token, haystack: acronym) else {
            return nil
        }

        // Map matched acronym token positions back to UTF-16 character offsets in `file.name`.
        let ranges = Self.highlightOffsetsForTokenInitials(tokenIndices: subRange, fileName: file.name)
        let exactAcronym = (acronym == token)
        let prefixAcronym = acronym.hasPrefix(token)
        let baseScore: Double
        if exactAcronym {
            baseScore = 0.89
        } else if prefixAcronym {
            baseScore = 0.80 + 0.07 * (Double(token.count) / Double(acronym.count))
        } else {
            baseScore = 0.68 + 0.08 * (Double(token.count) / Double(acronym.count))
        }

        return FuzzyMatchResult(
            score: min(0.92, baseScore),
            kind: .acronym,
            nameHighlightRanges: ranges
        )
    }

    // MARK: - Subsequence Matching

    private func matchSubsequence(
        token: String,
        target: String,
        originalTarget: String,
        isPath: Bool
    ) -> FuzzyMatchResult? {
        let qChars = Array(token)
        let tChars = Array(target)
        guard !qChars.isEmpty, qChars.count <= tChars.count else { return nil }

        var matchedPositions: [Int] = []
        matchedPositions.reserveCapacity(qChars.count)

        var qi = 0
        var ti = 0
        while qi < qChars.count && ti < tChars.count {
            if qChars[qi] == tChars[ti] {
                matchedPositions.append(ti)
                qi += 1
            }
            ti += 1
        }

        guard qi == qChars.count else { return nil }

        // Compute quality score based on contiguity, span tightness, and boundary alignment
        var consecutiveCount = 0
        var boundaryCount = 0
        let origChars = Array(originalTarget)

        for idx in matchedPositions.indices {
            let pos = matchedPositions[idx]
            if idx > 0 && pos == matchedPositions[idx - 1] + 1 {
                consecutiveCount += 1
            }
            if pos == 0 || (pos < origChars.count && Self.isBoundaryChar(origChars[pos], prev: origChars[pos - 1])) {
                boundaryCount += 1
            }
        }

        let span = Double((matchedPositions.last ?? 0) - (matchedPositions.first ?? 0) + 1)
        let compactness = Double(qChars.count) / max(1.0, span)
        let contiguityRatio = Double(consecutiveCount) / Double(max(1, qChars.count - 1))
        let boundaryRatio = Double(boundaryCount) / Double(qChars.count)
        let lengthCoverage = Double(qChars.count) / Double(max(1, tChars.count))

        // Penalize wide gaps across long names
        let rawScore = 0.22
            + 0.28 * compactness
            + 0.22 * contiguityRatio
            + 0.14 * boundaryRatio
            + 0.10 * lengthCoverage

        let ranges = Self.utf16Ranges(fromCharacterIndices: matchedPositions, in: target)
        return FuzzyMatchResult(
            score: min(0.84, rawScore),
            kind: isPath ? .pathMatch : .subsequence,
            nameHighlightRanges: isPath ? [] : ranges,
            pathHighlightRanges: isPath ? ranges : []
        )
    }

    // MARK: - Damerau-Levenshtein Typo & Transposition Matching

    private func matchTypoTolerant(
        token: String,
        file: IndexedFile,
        sensitivity: FuzzySensitivity
    ) -> FuzzyMatchResult? {
        let maxDist = sensitivity.maxEditsAllowed(forTokenLength: token.count)
        guard maxDist > 0 else { return nil }

        let stem = Self.stemLower(file.nameLower)
        var bestScore = 0.0
        var bestRanges: [CharacterOffsetRange] = []

        // Check whole filename stem
        let stemDist = Self.damerauLevenshtein(token, stem, maxDistance: maxDist)
        if stemDist <= maxDist {
            let sim = 1.0 - (Double(stemDist) / Double(max(token.count, stem.count)))
            let score = max(0.30, sim * 0.82)
            if score > bestScore {
                bestScore = score
                bestRanges = [CharacterOffsetRange(location: 0, length: stem.utf16.count)]
            }
        }

        // Check individual word tokens in filename (e.g., `pharamcy` matching `Pharmacy` in `PharmacyManagementService.java`)
        for word in file.nameTokens where abs(word.count - token.count) <= maxDist {
            let d = Self.damerauLevenshtein(token, word, maxDistance: maxDist)
            if d <= maxDist {
                let sim = 1.0 - (Double(d) / Double(max(token.count, word.count)))
                let score = max(0.32, sim * 0.78)
                if score > bestScore {
                    bestScore = score
                    if let r = file.nameLower.range(of: word) {
                        let loc = file.nameLower.utf16.distance(from: file.nameLower.startIndex, to: r.lowerBound)
                        let len = file.nameLower.utf16.distance(from: r.lowerBound, to: r.upperBound)
                        bestRanges = [CharacterOffsetRange(location: loc, length: len)]
                    }
                }
            }
        }

        guard bestScore > 0 else { return nil }
        return FuzzyMatchResult(
            score: min(0.84, bestScore),
            kind: .typoTolerant,
            nameHighlightRanges: bestRanges
        )
    }

    /// Optimal string alignment (restricted Damerau-Levenshtein) treating adjacent transpositions as cost 1.
    public static func damerauLevenshtein(_ a: String, _ b: String, maxDistance: Int = .max) -> Int {
        let s1 = Array(a)
        let s2 = Array(b)
        let n = s1.count
        let m = s2.count

        if abs(n - m) > maxDistance { return maxDistance + 1 }
        if n == 0 { return m }
        if m == 0 { return n }

        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in 0...n { dp[i][0] = i }
        for j in 0...m { dp[0][j] = j }

        for i in 1...n {
            var rowMin = Int.max
            for j in 1...m {
                let cost = (s1[i - 1] == s2[j - 1]) ? 0 : 1
                var val = min(
                    dp[i - 1][j] + 1,      // deletion
                    dp[i][j - 1] + 1,      // insertion
                    dp[i - 1][j - 1] + cost // substitution
                )
                if i > 1 && j > 1 && s1[i - 1] == s2[j - 2] && s1[i - 2] == s2[j - 1] {
                    val = min(val, dp[i - 2][j - 2] + 1) // adjacent transposition
                }
                dp[i][j] = val
                if val < rowMin { rowMin = val }
            }
            if rowMin > maxDistance && i < n - 1 {
                return maxDistance + 1
            }
        }
        return dp[n][m]
    }

    // MARK: - String & Range Utilities

    private static func stemLower(_ fileNameLower: String) -> String {
        if let dot = fileNameLower.lastIndex(of: "."), dot != fileNameLower.startIndex {
            return String(fileNameLower[..<dot])
        }
        return fileNameLower
    }

    private static func isBoundaryChar(_ current: Character, prev: Character) -> Bool {
        if !prev.isLetter && !prev.isNumber { return true }
        if current.isUppercase && prev.isLowercase { return true }
        return false
    }

    private static func isWordBoundary(in original: String, utf16Offset: Int) -> Bool {
        guard utf16Offset > 0, utf16Offset < original.utf16.count else { return true }
        let idx = String.Index(utf16Offset: utf16Offset, in: original)
        guard idx > original.startIndex && idx < original.endIndex else { return true }
        let prevIdx = original.index(before: idx)
        return isBoundaryChar(original[idx], prev: original[prevIdx])
    }

    private static func subsequenceIndices(needle: String, haystack: String) -> [Int]? {
        let n = Array(needle)
        let h = Array(haystack)
        var indices: [Int] = []
        var ni = 0
        for hi in h.indices {
            if ni < n.count && n[ni] == h[hi] {
                indices.append(hi)
                ni += 1
            }
        }
        return ni == n.count ? indices : nil
    }

    private static func highlightOffsetsForTokenInitials(tokenIndices: [Int], fileName: String) -> [CharacterOffsetRange] {
        // Reconstruct token start UTF-16 offsets matching `IndexedFile.tokenizeIdentifier`.
        let stem: String
        if let dot = fileName.lastIndex(of: "."), dot != fileName.startIndex {
            stem = String(fileName[..<dot])
        } else {
            stem = fileName
        }

        var tokenStartUTF16: [Int] = []
        let scalars = Array(stem.unicodeScalars)
        var utf16Pos = 0
        var inToken = false

        for i in scalars.indices {
            let s = scalars[i]
            let isAlnum = CharacterSet.alphanumerics.contains(s)
            if !isAlnum {
                inToken = false
                utf16Pos += s.utf16.count
                continue
            }

            let isUpper = CharacterSet.uppercaseLetters.contains(s)
            let isDigit = CharacterSet.decimalDigits.contains(s)

            if !inToken {
                tokenStartUTF16.append(utf16Pos)
                inToken = true
            } else if i > 0 {
                let prev = scalars[i - 1]
                let prevLower = CharacterSet.lowercaseLetters.contains(prev)
                let prevUpper = CharacterSet.uppercaseLetters.contains(prev)
                let prevDigit = CharacterSet.decimalDigits.contains(prev)
                let nextIsLower = (i + 1 < scalars.count) && CharacterSet.lowercaseLetters.contains(scalars[i + 1])

                if (isUpper && prevLower) ||
                   (isUpper && prevUpper && nextIsLower) ||
                   (isDigit != prevDigit && !prevUpper) {
                    tokenStartUTF16.append(utf16Pos)
                }
            }
            utf16Pos += s.utf16.count
        }

        var ranges: [CharacterOffsetRange] = []
        for idx in tokenIndices where idx < tokenStartUTF16.count {
            ranges.append(CharacterOffsetRange(location: tokenStartUTF16[idx], length: 1))
        }
        return mergeRanges(ranges)
    }

    private static func utf16Ranges(fromCharacterIndices charIndices: [Int], in string: String) -> [CharacterOffsetRange] {
        guard !charIndices.isEmpty else { return [] }
        let wanted = Set(charIndices)
        var rawRanges: [CharacterOffsetRange] = []
        var charIdx = 0
        var utf16Offset = 0
        for ch in string {
            let len = ch.utf16.count
            if wanted.contains(charIdx) {
                rawRanges.append(CharacterOffsetRange(location: utf16Offset, length: len))
            }
            utf16Offset += len
            charIdx += 1
        }
        return mergeRanges(rawRanges)
    }

    public static func mergeRanges(_ ranges: [CharacterOffsetRange]) -> [CharacterOffsetRange] {
        guard !ranges.isEmpty else { return [] }
        let sorted = ranges.sorted {
            if $0.location != $1.location { return $0.location < $1.location }
            return $0.length < $1.length
        }
        var merged: [CharacterOffsetRange] = [sorted[0]]
        for r in sorted.dropFirst() {
            let last = merged[merged.count - 1]
            let lastEnd = last.location + last.length
            if r.location <= lastEnd {
                let newEnd = max(lastEnd, r.location + r.length)
                merged[merged.count - 1] = CharacterOffsetRange(location: last.location, length: newEnd - last.location)
            } else {
                merged.append(r)
            }
        }
        return merged
    }
}
