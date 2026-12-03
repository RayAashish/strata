<p align="center">
  <img src="assets/brand/strata-wordmark.svg" alt="Strata — Native macOS File Classifier & Fuzzy Finder" width="640" />
</p>

<p align="center">
  <strong>Native macOS File Classification, Tunable Fuzzy Search &amp; Storage Triage Application built with Swift 6 &amp; SwiftUI</strong>
</p>

---

## Overview

**Strata** is a fast, local-first native macOS application (`macOS 14+`) built with Swift 6, SwiftUI (`NavigationSplitView`), AppKit/Quick Look integration, `UniformTypeIdentifiers`, and bounded multi-core Swift Concurrency. It classifies folders into five clean, inspectable strata — **Audio**, **Video**, **Images**, **Documents**, and **Code** — paired with a deterministic fuzzy finder, per-category filters & persisted sorting, live FSEvents monitoring, SHA-256 duplicate detection, and safe Move-to-Trash workflows.

<p align="center">
  <img src="assets/brand/strata-logo-512.png" alt="Strata App Icon" width="160" />
</p>

---

## Core Capabilities

### 1. Five Primary Classification Categories

| Category | Inspection Strategy | Supported Format Families |
| --- | --- | --- |
| **Audio** | Comprehensive extension catalog + `UTType.audio` + `audio/*` MIME conformance | Lossless (`flac`, `wav`, `alac`, `aiff`, `ape`, `wv`, `dsf`, `caf`), Lossy (`mp3`, `aac`, `m4a`, `ogg`, `opus`, `wma`, `amr`), MIDI & Trackers (`mid`, `midi`, `xm`, `it`, `mod`), plus any system-registered audio UTType |
| **Video** | Comprehensive extension catalog + `UTType.movie` / `UTType.video` + MPEG-TS binary sync sniff | Modern (`mp4`, `mov`, `mkv`, `webm`, `m4v`), Broadcast/Streams (`ts`, `m2ts`, `mts`, `mxf`), Legacy & Cinema (`avi`, `flv`, `wmv`, `3gp`, `ogv`, `braw`, `r3d`), plus any video UTType |
| **Images** | Comprehensive extension catalog + `UTType.image` + `image/*` MIME conformance | Raster (`png`, `jpg`, `jpeg`, `webp`, `heic`, `heif`, `avif`, `gif`, `tiff`, `bmp`, `ico`, `jxl`), Vector & Design (`svg`, `psd`, `ai`, `eps`, `xcf`, `kra`), Camera RAW (`raw`, `cr2`, `cr3`, `nef`, `arw`, `dng`, `orf`, `rw2`, `raf`) |
| **Documents** | Comprehensive extension catalog + `UTType.compositeContent`, `.pdf`, `.plainText`, `.spreadsheet`, `.presentation`, `.epub`, package bundles (`.rtfd`, `.pages`, `.numbers`, `.key`) + extensionless docs (`README`, `LICENSE`) | PDF & eBooks (`pdf`, `epub`, `mobi`, `djvu`), Word & Text (`doc`, `docx`, `txt`, `rtf`, `md`, `markdown`, `pages`, `odt`, `tex`), Spreadsheets (`xls`, `xlsx`, `csv`, `numbers`, `ods`), Presentations (`ppt`, `pptx`, `keynote`, `odp`), Structured Config (`json`, `xml`, `yaml`, `yml`, `plist`) |
| **Code** | User-configurable Top 10 languages + custom grouped extensions + compound suffix & exact filename matching | Configurable Top 10 enabled by default + grouped custom rules & presets |

#### Default Top 10 Programming Languages (Enabled by Default)

| Language | Default Extensions |
| --- | --- |
| **Java** | `.java`, `.class`, `.jar`, `.gradle`, `.kts` |
| **Python** | `.py`, `.pyw`, `.pyi` |
| **C** | `.c`, `.h` |
| **C++** | `.cpp`, `.cc`, `.cxx`, `.hpp`, `.hh`, `.hxx` |
| **JavaScript** | `.js`, `.mjs`, `.cjs`, `.jsx` |
| **TypeScript** | `.ts`, `.tsx`, `.d.ts` (compound suffix matched before `.ts`; MPEG-TS binary streams auto-disambiguated) |
| **Swift** | `.swift` |
| **Rust** | `.rs`, `.toml` |
| **Go** | `.go` |
| **Kotlin** | `.kt`, `.kts` (dual-tagged with Java/Kotlin when `.kts`) |

#### Custom Code Extensions, Groups, Presets & JSON Import/Export
- Starter custom packs (`Shell & DevOps`: `sh`, `bash`, `zsh`, `tf`, `dockerfile`; `Web Frontend`: `html`, `css`, `scss`; `Data & Query`: `sql`; `Scripting & Functional`: `dart`, `php`, `rb`, `lua`, `r`, `scala`, `hs`, `ex`, `exs`) are ready for one-click toggling.
- Supports exact filename matching for extensionless build definitions (`Dockerfile`, `Dockerfile.prod`, `Makefile`) and multi-dot suffixes (`blade.php`, `d.ts`).
- Save named presets, import/export rules as JSON, and reclassify all indexed files instantaneously in memory without re-walking disk.

---

### 2. Tunable Fuzzy Search Engine
- **Exact, Prefix & Substring**: Highest precision ranking with boundary bonuses.
- **Acronym / Initial Matching**: Automatically tokenizes `CamelCase`, `PascalCase`, `snake_case`, `kebab-case`, and dot separators (`pms` matches `PharmacyManagementService.java`, `fcm` matches `file_classification_model.swift`).
- **Typo & Transposition Tolerance**: Restricted Damerau-Levenshtein distance treats adjacent character swaps (`swfit` → `swift`) and typos (`pharamcy` → `PharmacyManagementService.java`) cleanly.
- **Path & Multi-Token Matching**: Queries like `services/auth` or `backend token go` match across folder hierarchies and filenames.
- **Sensitivity Controls**: Switch live between **Strict**, **Balanced**, and **Forgiving**.
- **Search Scopes**: **Current View**, **Selected Folder**, or **All Indexed Files**.
- **Transparent Telemetry**: Every search hit exposes a normalized match score (`0–100%`), match strategy badge (`Exact`, `Prefix`, `Substring`, `Acronym`, `Typo Fix`, `Fuzzy`, `Path`), and character-level highlights.

---

### 3. Per-Category Filtering, Sorting & High-Value Ergonomics
- **Rich Filters**: Extension multi-select, category-specific sub-filters (Code languages/custom groups; Audio/Video/Images/Documents format groups), size presets & custom MB bounds, modified/created date presets & custom `DatePicker`s, relative folder/path filter, hidden files toggle, unclassified toggle, and pinned/tag filters.
- **Persisted Per-Category Sorting**: Sort by Name, File Size, Date Modified, Date Created, Extension/Type, or Fuzzy Relevance Score (Ascending/Descending), remembered independently per category.
- **List & Gallery Views**: Switch between high-density list rows and async `QLThumbnailGenerator` gallery cards.
- **Inspector & Quick Actions**: Inline thumbnail & text/code snippet preview, Quick Look (`Space`), Open, dynamic Open With..., Reveal in Finder, Copy Path, Pinning, Custom Tags, and safe Move to Trash (`FileManager.trashItem`) with single-click/keyboard Undo (`⌘Z`).
- **Storage Insights & SHA-256 Duplicate Finder**: Proportional category storage breakdown, largest files list, and 3-stage duplicate detection (size bucket → 8 KB head+tail partial SHA-256 → streaming full SHA-256) with a guard preserving at least 1 copy.
- **Smart Filters & Live FSEvents Watching**: Save reusable filter + sort presets and keep indexes automatically synced via CoreServices `FSEvents`.

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘O` | Target a Specific Folder |
| `⇧⌘H` | Scan Everything (Home `~`) |
| `⌘R` | Incremental Rescan |
| `⌘F` | Focus Fuzzy Search |
| `⇧⌘F` | Toggle Filters Drawer |
| `⌘I` | Toggle Inspector Drawer |
| `⌘0` | Switch to All Files |
| `⌘1` – `⌘5` | Switch to Audio (`1`), Video (`2`), Images (`3`), Documents (`4`), Code (`5`) |
| `Space` | Toggle Quick Look Preview (`QLPreviewPanel`) |
| `Return` | Open Selected File with Default App |
| `⇧⌘R` | Reveal Selected File(s) in Finder |
| `⇧⌘C` | Copy Selected File Path(s) |
| `⌘A` | Select All Visible Files |
| `⌘⌫` | Move Selected File(s) to Trash (with confirmation) |
| `⌘Z` | Undo Last Move to Trash |
| `⌘,` | Open Settings (Appearance, Skip Rules, Live Watcher) |

---

## Build, Test & Package

### Prerequisites
- macOS 14.0+ (Sonoma or newer)
- Xcode 16+ or Apple Command Line Tools (`Swift 6.0+`)

### Run Unit Tests
```bash
./scripts/test.sh
```
*(Automatically detects Xcode vs Command Line Tools `TestingMacros` plugin and runs all 25 Swift Testing cases across 7 suites.)*

### Build & Run
```bash
./scripts/build.sh debug
# Or run via SwiftPM:
swift run Strata
```

### Package Signed `.app`, `.zip`, and `.dmg`
```bash
./scripts/package-app.sh 1.0.0
open dist/Strata.app
```
Outputs `dist/Strata.app`, `dist/Strata-v1.0.0-macOS.zip`, `dist/Strata-v1.0.0-macOS.dmg`, and `dist/SHA256SUMS.txt`.

---

## Documentation
- [System Architecture Specification](ARCHITECTURE.md)
- [User Guide](docs/USER_GUIDE.md)
- [Fuzzy Search Scoring Specification](docs/FUZZY_SEARCH_SPEC.md)
