import Foundation

/// Pure filtering and sorting engine operating over indexed files.
public struct FileQueryEngine: Sendable {
    private let fuzzyEngine = FuzzySearchEngine()

    public init() {}

    public func execute(
        files: [IndexedFile],
        scope: SidebarScope,
        criteria: FilterCriteria,
        sortPreference: CategorySortPreference,
        pinnedPaths: Set<String> = [],
        tagsByPath: [String: [String]] = [:],
        smartFilters: [SmartFilterPreset] = [],
        autoPrioritizeFuzzyScore: Bool = true,
        referenceDate: Date = Date()
    ) -> [SearchResultItem] {
        // Resolve effective criteria & target category if viewing a Smart Filter preset.
        let effectiveCriteria: FilterCriteria
        let effectiveCategoryFilter: FileCategory?

        if case .smartFilter(let id) = scope,
           let preset = smartFilters.first(where: { $0.id == id }) {
            var merged = preset.criteria
            if !criteria.query.isEmpty {
                merged.query = criteria.query
                merged.sensitivity = criteria.sensitivity
                merged.searchScope = criteria.searchScope
            }
            effectiveCriteria = merged
            effectiveCategoryFilter = preset.targetCategory
        } else {
            effectiveCriteria = criteria
            effectiveCategoryFilter = scope.category
        }

        let trimmedQuery = effectiveCriteria.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasQuery = !trimmedQuery.isEmpty
        let trimmedPathFilter = effectiveCriteria.pathFilter
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let sizeBounds = resolvedSizeBounds(criteria: effectiveCriteria)
        let modBounds = effectiveCriteria.modifiedPreset.resolvedBounds(
            referenceDate: referenceDate,
            customStart: effectiveCriteria.modifiedStartDate,
            customEnd: effectiveCriteria.modifiedEndDate
        )
        let createdBounds = effectiveCriteria.createdPreset.resolvedBounds(
            referenceDate: referenceDate,
            customStart: effectiveCriteria.createdStartDate,
            customEnd: effectiveCriteria.createdEndDate
        )

        var results: [SearchResultItem] = []
        results.reserveCapacity(min(files.count, 512))

        for file in files {
            // 1. Scope & category gate
            if !(hasQuery && effectiveCriteria.searchScope == .allIndexedFiles) {
                switch scope {
                case .allFiles:
                    if file.category == nil && !effectiveCriteria.includeUnclassifiedInAll {
                        continue
                    }
                    if !effectiveCriteria.allowedCategoriesInAll.isEmpty {
                        guard let cat = file.category,
                              effectiveCriteria.allowedCategoriesInAll.contains(cat) else {
                            continue
                        }
                    }
                case .category(let cat):
                    if file.category != cat {
                        continue
                    }
                case .pinned:
                    if !pinnedPaths.contains(file.path) {
                        continue
                    }
                case .smartFilter:
                    if let targetCat = effectiveCategoryFilter {
                        if file.category != targetCat { continue }
                    } else if file.category == nil && !effectiveCriteria.includeUnclassifiedInAll {
                        continue
                    }
                }
            } else {
                // When searching across all indexed files, still obey unclassified preference unless exact search
                if file.category == nil && !effectiveCriteria.includeUnclassifiedInAll {
                    continue
                }
            }

            // 2. Hidden / dotfile toggle
            if !effectiveCriteria.includeHiddenFiles && file.isHidden {
                continue
            }

            // 3. Pinned & Tag filters
            if effectiveCriteria.pinnedOnly && !pinnedPaths.contains(file.path) {
                continue
            }
            if let reqTag = effectiveCriteria.requiredTag, !reqTag.isEmpty {
                let tags = tagsByPath[file.path] ?? []
                if !tags.contains(where: { $0.caseInsensitiveCompare(reqTag) == .orderedSame }) {
                    continue
                }
            }

            // 4. Folder scope & parent path filter
            if let folderScope = effectiveCriteria.selectedFolderPath, !folderScope.isEmpty {
                if !isFile(file, insideFolder: folderScope) {
                    continue
                }
            }
            if !trimmedPathFilter.isEmpty {
                let parentLower = file.parentDirectory.lowercased()
                if !file.pathLower.contains(trimmedPathFilter) && !parentLower.contains(trimmedPathFilter) {
                    continue
                }
            }

            // 5. Extension filter
            if !effectiveCriteria.selectedExtensions.isEmpty {
                let ext = file.effectiveExtension
                if !effectiveCriteria.selectedExtensions.contains(ext) {
                    continue
                }
            }

            // 6. Category-specific filters
            if !effectiveCriteria.selectedFormatGroups.isEmpty {
                guard let group = file.classification.formatGroup,
                      effectiveCriteria.selectedFormatGroups.contains(group) else {
                    continue
                }
            }
            if !effectiveCriteria.selectedCodeLanguages.isEmpty {
                let fileTags = Set(file.classification.codeTags)
                if fileTags.isDisjoint(with: effectiveCriteria.selectedCodeLanguages) {
                    continue
                }
            }

            // 7. File size range filter
            if let minB = sizeBounds.min, file.size < minB { continue }
            if let maxB = sizeBounds.max, file.size > maxB { continue }

            // 8. Modified date range filter
            if let start = modBounds.start, file.dateModified < start { continue }
            if let end = modBounds.end, file.dateModified > end { continue }

            // 9. Created date range filter
            if let start = createdBounds.start, file.dateCreated < start { continue }
            if let end = createdBounds.end, file.dateCreated > end { continue }

            // 10. Fuzzy query scoring
            if hasQuery {
                guard let fuzzyMatch = fuzzyEngine.match(
                    file: file,
                    query: trimmedQuery,
                    sensitivity: effectiveCriteria.sensitivity
                ) else {
                    continue
                }
                results.append(SearchResultItem(file: file, fuzzyMatch: fuzzyMatch))
            } else {
                results.append(SearchResultItem(file: file, fuzzyMatch: nil))
            }
        }

        // Sort output deterministically
        let effectiveSortField: SortField
        let effectiveAscending: Bool
        if hasQuery && autoPrioritizeFuzzyScore && sortPreference.field != .fuzzyScore {
            // Keep explicit user sort if they intentionally picked fuzzyScore, or prioritize fuzzyScore while query active
            effectiveSortField = .fuzzyScore
            effectiveAscending = false
        } else {
            effectiveSortField = sortPreference.field
            effectiveAscending = sortPreference.ascending
        }

        return sort(results, field: effectiveSortField, ascending: effectiveAscending)
    }

    public func sort(_ items: [SearchResultItem], field: SortField, ascending: Bool) -> [SearchResultItem] {
        items.sorted { lhs, rhs in
            let comparison: ComparisonResult
            switch field {
            case .name:
                comparison = lhs.file.name.localizedStandardCompare(rhs.file.name)
            case .size:
                if lhs.file.size == rhs.file.size {
                    comparison = .orderedSame
                } else {
                    comparison = lhs.file.size < rhs.file.size ? .orderedAscending : .orderedDescending
                }
            case .dateModified:
                comparison = lhs.file.dateModified.compare(rhs.file.dateModified)
            case .dateCreated:
                comparison = lhs.file.dateCreated.compare(rhs.file.dateCreated)
            case .extensionType:
                let extCmp = lhs.file.effectiveExtension.localizedStandardCompare(rhs.file.effectiveExtension)
                comparison = extCmp == .orderedSame
                    ? lhs.file.name.localizedStandardCompare(rhs.file.name)
                    : extCmp
            case .fuzzyScore:
                let ls = lhs.fuzzyMatch?.score ?? 0
                let rs = rhs.fuzzyMatch?.score ?? 0
                if abs(ls - rs) < 1e-9 {
                    comparison = .orderedSame
                } else {
                    comparison = ls < rs ? .orderedAscending : .orderedDescending
                }
            }

            if comparison == .orderedSame {
                let nameTie = lhs.file.name.localizedStandardCompare(rhs.file.name)
                if nameTie != .orderedSame {
                    return nameTie == .orderedAscending
                }
                return lhs.file.path < rhs.file.path
            }

            return ascending ? (comparison == .orderedAscending) : (comparison == .orderedDescending)
        }
    }

    private func resolvedSizeBounds(criteria: FilterCriteria) -> (min: Int64?, max: Int64?) {
        if criteria.sizePreset == .custom {
            return (criteria.customMinBytes, criteria.customMaxBytes)
        }
        return criteria.sizePreset.byteBounds
    }

    private func isFile(_ file: IndexedFile, insideFolder folderPath: String) -> Bool {
        let normalizedFolder = folderPath.hasSuffix("/") ? String(folderPath.dropLast()) : folderPath
        return file.parentDirectory == normalizedFolder || file.parentDirectory.hasPrefix(normalizedFolder + "/")
    }
}
