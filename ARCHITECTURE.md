# Strata Architecture Specification

## 1. Module Structure

Strata strictly separates pure domain/filesystem logic (`StrataCore`) from macOS UI presentation (`StrataApp`) so core engines are deterministic, `Sendable`, and fully testable without launching UI windows.

```
Sources/
├── StrataCore/
│   ├── Models/            # Sendable, Codable value models (FileCategory, IndexedFile, CodeExtensionConfiguration, etc.)
│   ├── Classification/    # ExtensionCatalog & FileClassifier (UTType + extension + MPEG-TS sniff + Code rules)
│   ├── Search/            # FuzzySearchEngine (exact, prefix, substring, acronym, Damerau-Levenshtein, subsequence, path)
│   ├── Filtering/         # FileQueryEngine (scope, facet filtering, deterministic sorting)
│   ├── Scanning/          # FileScanner (bounded TaskGroup traversal + incremental cache) & FolderWatcher (FSEvents)
│   ├── Analysis/          # DuplicateDetector (3-stage SHA-256) & StorageInsightsEngine
│   └── Persistence/       # ConfigStore (atomic JSON configuration storage)
└── StrataApp/
    ├── State/             # @Observable @MainActor StrataViewModel
    ├── Services/          # FileActionsService (NSWorkspace/Trash/Undo), QuickLookCoordinator, ThumbnailCache
    └── Views/             # NavigationSplitView, Sidebar, Filter/Sort Bar, List/Gallery, Inspector, Sheets, Settings
```

---

## 2. End-to-End Data Flow

```mermaid
flowchart LR
    FS["macOS Filesystem"] -->|"TaskGroup Directory Traversal"| SCAN["FileScanner"]
    FS -->|"CoreServices FSEvents (450ms debounce)"| WATCH["FolderWatcher"]
    WATCH -->|"Incremental Rescan"| SCAN
    CFG["CodeExtensionConfiguration"] -->|"In-Memory Lookup Tables"| CLS["FileClassifier"]
    SCAN -->|"URLResourceValues + UTType"| CLS
    CLS -->|"IndexedFile + Acronyms + Tokens"| INDEX["In-Memory Index (StrataViewModel)"]
    INDEX -->|"Scope + Filters + FuzzySearchEngine"| QUERY["FileQueryEngine"]
    QUERY -->|"SearchResultItem[] + Highlight Ranges"| UI["SwiftUI Views (List / Gallery / Inspector)"]
    INDEX -->|"Size -> Partial Hash -> Full SHA-256"| DUP["DuplicateDetector"]
    INDEX -->|"Aggregations"| INS["StorageInsightsEngine"]
```

---

## 3. Classification Pipeline & Precedence (`FileClassifier`)

At initialization, `FileClassifier` compiles `CodeExtensionConfiguration` into O(1) lookup tables (`compoundCodeMap`, `singleCodeMap`, `exactFilenameCodeMap`, `disabledTopTenOnlyExtensions`).

Evaluation proceeds deterministically for every file:
1. **Compound Code Suffixes (Longest First)**: Splits multi-dot filenames (e.g., `api.types.d.ts` → `["types.d.ts", "d.ts"]`, `dashboard.blade.php` → `["blade.php"]`) against active compound rules.
2. **Exact & Prefix Code Filenames**: Matches extensionless build/container manifests (`Dockerfile`, `Dockerfile.prod`, `Makefile`) when enabled via custom rules.
3. **`.ts` Disambiguation**:
   - If `TypeScript` (`ts`) is enabled and the file on disk begins with MPEG-2 Transport Stream sync packets (`0x47` at byte offsets `0` and `188`), classifies as **Video** (`videoBroadcastStream`).
   - Otherwise classifies as **Code** (`TypeScript`).
   - If `TypeScript` is disabled, `.ts` falls through to **Video**.
4. **Single-Extension Code Match**: Matches enabled Top 10 languages and enabled custom rules. Shared extensions (`.kts` between Java and Kotlin) record primary display language plus `codeTags` (`["Kotlin", "Java"]` or `["Java", "Kotlin"]` for `*.gradle.kts`) so filtering by either language includes the file.
5. **Images**: `ExtensionCatalog.allImageExtensions` → `UTType.image` conformance → `image/*` MIME prefix.
6. **Audio**: `ExtensionCatalog.allAudioExtensions` → `UTType.audio` conformance → `audio/*` MIME prefix.
7. **Video**: `ExtensionCatalog.allVideoExtensions` → `UTType.movie` / `UTType.video` conformance → `video/*` MIME prefix. (Evaluated after Audio/Images so `.m4a` and `.gif` stay Audio/Images.)
8. **Documents**: `ExtensionCatalog.allDocumentExtensions` → extensionless standard doc names (`README`, `LICENSE`, `CHANGELOG`) → `UTType` conformance (`.compositeContent`, `.pdf`, `.epub`, `.spreadsheet`, `.presentation`, `.rtf`, `.rtfd`, `.plainText`, `.text` excluding `.sourceCode`). Built-in disabled Top 10 extensions (e.g., `.py` when Python is turned off) are excluded from the generic `.plainText` fallback unless they have dual-purpose non-code roles (`.toml`, `.ts`, `.html`, `.xml`, `.json`, `.yaml`).
9. **Unclassified (`nil`)**: Archives, compiled binaries, and disabled non-dual-purpose code languages remain excluded from the 5 category tabs and can optionally be revealed in **All Files** via the `Unclassified` toggle.

---

## 4. Concurrency, Scanning & Memory Strategy

### Bounded Multi-Core Traversal (`FileScanner`)
- `FileScanner` instantiates a `ScanStateCoordinator` actor managing a BFS directory queue and `visitedRealPaths` symlink-deduplicated set.
- Spawns `max(2, min(8, activeProcessorCount))` `nonisolated` worker tasks inside `withTaskGroup`. Workers read immediate directory entries with prefetched `URLResourceKey` batches (`fileSizeKey`, `contentModificationDateKey`, `creationDateKey`, `contentTypeKey`, `isRegularFileKey`, `isDirectoryKey`, `isPackageKey`, `isHiddenKey`, `isSymbolicLinkKey`).
- Document packages (`.rtfd`, `.pages`, `.numbers`, `.key`, `.keynote`) are classified as single document entries rather than descending into internal preview assets; heavy build/dependency directories (`node_modules`, `.git`, `DerivedData`, `.build`, `target`, `.venv`, etc.) are skipped early when enabled.
- **Incremental Rescan**: Passes `previousFilesByPath: [String: IndexedFile]`. Unchanged files (`size` and `dateModified` match within 1ms) reuse existing `IndexedFile` records (preserving UUIDs for UI selection) and re-run only fast in-memory classification.
- **Throttled Progress & Cancellation**: Progress snapshots emit at most every ~60ms, and every worker checks `Task.isCancelled` prior to enqueueing or scanning directories.

### Live Filesystem Watching (`FolderWatcher`)
- Wraps macOS `CoreServices` `FSEventStreamCreate` (`kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer`) on a `.utility` `DispatchQueue`.
- Incoming bursts are coalesced with a 450–550ms debounce window and ignore events originating solely inside skipped build directories before triggering an incremental rescan.

### 3-Stage Streaming Duplicate Detector (`DuplicateDetector`)
- Stage 1: Group files by exact byte size (`O(N)`, ignoring singletons and packages).
- Stage 2: Compute `CryptoKit.SHA256` over only the first 8 KB + last 8 KB (`16 KB` total read per candidate).
- Stage 3: Stream full-file `CryptoKit.SHA256` in `256 KB` fixed buffers *only* for Stage 2 partial collisions, keeping peak RAM constant even on multi-gigabyte video assets.

---

## 5. Persistence & Reclassification Model

- `ConfigStore` persists `StrataAppConfiguration` atomically (`.atomic` write) as ISO-8601 JSON at `~/Library/Application Support/Strata/strata-config.json`.
- Persisted state includes:
  - Indexed root folder paths
  - `CodeExtensionConfiguration` (Top 10 toggles, grouped custom extension rules, saved presets)
  - `ScannerPreferences` (skip rules, live watcher toggle, hidden/symlink flags)
  - `sortPreferencesByScope` (independent field + direction per sidebar scope)
  - `smartFilters` (saved reusable filter + sort definitions)
  - `pinnedFilePaths` and `fileTagsByPath`
  - `appearanceMode`, `defaultSensitivity`, `resultDisplayMode`
- Modifying any Top 10 language toggle or custom extension rule triggers `StrataViewModel.reclassifyAllInMemory()`, updating category counts, aggregates, and filtered results instantaneously without disk I/O.
