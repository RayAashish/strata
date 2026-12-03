# Strata Fuzzy Search Engine Specification

`FuzzySearchEngine` (`Sources/StrataCore/Search/FuzzySearchEngine.swift`) performs deterministic, accent-folded, single-pass scoring over precomputed `IndexedFile` metadata (`nameLower`, `pathLower`, `nameTokens`, `acronym`).

## 1. Pre-Indexing & Identifier Tokenization

When an `IndexedFile` is created, `IndexedFile.tokenizeIdentifier(_:)` splits the filename stem on:
- Non-alphanumeric separators (`_`, `-`, `.`, spaces)
- `lower -> Upper` transitions (`fileClassifier` → `["file", "classifier"]`)
- Acronym-to-word transitions (`XMLParser` → `["xml", "parser"]`)
- Letter-to-digit boundaries (`v2Report` → `["v", "2", "report"]`)

The `acronym` string concatenates the leading character of each token (e.g., `PharmacyManagementService.java` → tokens `["pharmacy", "management", "service"]`, acronym `"pms"`).

---

## 2. Multi-Strategy Scoring Hierarchy

### Single-Token Queries
For a normalized query token `q`, `FuzzySearchEngine` evaluates all matching strategies and retains the highest normalized score in `[0.0, 1.0]`:

1. **Exact Filename / Stem Match** (`0.98 – 1.00`, `.exactFilename`)
2. **Prefix Match** (`0.88 – 0.96`, `.prefix`): Scaled by query coverage ratio `|q| / |name|`.
3. **Substring Match** (`0.76 – 0.92`, `.substring`): Adds a `+0.06` bonus when the substring starts on a word/CamelCase boundary.
4. **Acronym Match** (`0.68 – 0.92`, `.acronym`): Matches `q` as exact, prefix, or subsequence of `file.acronym`, mapping hit indices back to exact UTF-16 character offsets in the filename.
5. **Subsequence Match** (`0.22 – 0.84`, `.subsequence`): Weighted combination of span compactness (`|q| / span`), consecutive-run ratio, boundary alignment ratio, and length coverage.
6. **Typo & Transposition Tolerance** (`0.30 – 0.84`, `.typoTolerant`): Restricted Damerau-Levenshtein distance treating adjacent transpositions (`ab` ↔ `ba`) as edit cost `1`, evaluated against both the filename stem and individual `nameTokens`.
7. **Path / Folder Fallback** (`up to 0.74`, `.pathMatch`): Evaluates substring and discounted (`0.80×`) subsequence matches against `relativePath`.

### Multi-Token & Slash-Separated Queries
Queries containing spaces or `/` split into component tokens. Each token must match either the filename (via `scoreSingleToken`) or a path folder component (including Damerau-Levenshtein tolerance). Final score averages per-token scores and adds a `+0.14` bonus if `relativePath` contains the raw contiguous query.

---

## 3. Sensitivity Thresholds

| Mode | Minimum Score Cutoff | Max Damerau-Levenshtein Edits |
| --- | --- | --- |
| **Strict** | `0.60` | `0` (for length `< 6`), `1` (length `>= 6`) |
| **Balanced** | `0.36` | `0` (length `<= 2`), `1` (length `3–6`), `2` (length `>= 7`) |
| **Forgiving** | `0.18` | `0` (length `<= 2`), `1` (length `3–5`), `2` (length `>= 6`) |

---

## 4. Highlighting & Deterministic Ordering

- Highlight offsets are returned as merged, sorted, non-overlapping UTF-16 `CharacterOffsetRange` values for both `nameHighlightRanges` and `pathHighlightRanges`.
- Equal-score ties break deterministically by localized standard filename order (`localizedStandardCompare`), then full path (`<`).
