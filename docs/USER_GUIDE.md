# Strata User Guide

## Getting Started

1. **Launch Strata** (`Strata.app` or `swift run Strata`).
2. **Automatic Everything Scan**: On launch, Strata automatically scans all your user folders across Home (`~` — including `Desktop`, `Documents`, `Downloads`, `Music`, `Movies`, `Pictures`, and project directories) into **Audio**, **Video**, **Images**, **Documents**, and **Code**, while skipping heavy system/dependency directories (`Library`, `Applications`, `.Trash`, `node_modules`, `.git`, `DerivedData`, `.venv`, etc.).
3. **Target a Folder Anytime**: Click **Target Folder** (`⌘O`) or drag and drop folders onto the window to focus on a specific project or drive, and click **All Mac Files** (`⇧⌘H`) to return to scanning everything.
4. **Minimal Distraction-Free Layout**: Filters (`⇧⌘F`) and the Inspector drawer (`⌘I`) stay tucked away until needed, while `Space` opens macOS Quick Look and double-click opens files immediately.

---

## Navigating Categories & Search

- **Sidebar**: Switch between **All Files** (`⌘0`), **Pinned**, the 5 primary categories (`⌘1`–`⌘5`), **Smart Filters**, and **Indexed Folders**.
- **Fuzzy Search (`⌘F`)**:
  - **Acronyms**: Type `pms` to find `PharmacyManagementService.java`.
  - **Typos & Transpositions**: Type `swfit` or `pharamcy` to still find `SwiftParser.swift` or `PharmacyManagementService.java`.
  - **Path Queries**: Type `services/auth` or `src model swift` to match folder hierarchies plus filenames.
  - **Sensitivity**: Adjust between **Strict** (exact/prefix/clean acronyms), **Balanced** (default), and **Forgiving** (broad out-of-order & multi-edit matching).
  - **Scope**: Switch between **Current View**, **Selected Folder**, or **All Indexed Files** without losing your current sidebar selection.

---

## Configuring Code Languages & Custom Extensions

1. Click **Languages** in the toolbar or sidebar bottom bar.
2. **Top 10 Languages**: Toggle **Java**, **Python**, **C**, **C++**, **JavaScript**, **TypeScript**, **Swift**, **Rust**, **Go**, or **Kotlin** individually.
3. **Custom Extensions**:
   - Enter any extension or suffix (e.g., `sql`, `sh`, `blade.php`, `dockerfile`) and assign a **Group** (e.g., `Shell & DevOps`, `Data & Query`, `Web Frontend`).
   - Toggle individual extensions or entire groups with one click.
4. **Presets & JSON Backup**:
   - Apply built-in presets (*Top 10 Default*, *Full-Stack Web + DevOps*, *All Languages + All Custom*) or save your own.
   - Use **Export JSON...** / **Import JSON...** to back up or share team extension rules.

---

## Filtering, Sorting & Smart Filters

- Use the filter strip beneath the search bar to combine:
  - **Extensions** (multi-select with live counts)
  - **Format Group / Language** (e.g., *Lossless Audio*, *Camera RAW*, *PDF & eBooks*, or *Swift* / *Java*)
  - **Size** presets (*Tiny* through *Huge*) or custom min/max MB bounds
  - **Date Modified & Date Created** presets or custom date ranges
  - **Folder / Path** filter and **Hidden** dotfiles toggle
- Click **Sort** to change sort criteria (`Name`, `File Size`, `Date Modified`, `Date Created`, `Extension / Type`, `Fuzzy Relevance`) and toggle ascending/descending. Each category remembers its own sort preference.
- Click `+` next to **Smart Filters** in the sidebar to save your active filter & sort setup for one-click reuse.

---

## Safe File Actions, Storage Insights & Duplicate Cleanup

- **Quick Look (`Space`)**: Open macOS native Quick Look without leaving Strata.
- **Open / Open With / Reveal in Finder (`⇧⌘R`) / Copy Path (`⇧⌘C`)**: Available from the Inspector pane and right-click context menu (supports multi-select batches).
- **Pin & Tag**: Pin priority files or attach custom labels (`Review`, `Important`) in the Inspector pane.
- **Safe Move to Trash (`⌘⌫`) & Undo (`⌘Z`)**: Strata never silently deletes files permanently. Moving files to Trash always requires confirmation and supports Undo restore back to the original folder path.
- **Insights & Duplicates**: Click **Insights** to inspect per-category storage consumption, top extensions, largest files, and run exact SHA-256 duplicate scans with one-click *Keep Oldest* selection.
