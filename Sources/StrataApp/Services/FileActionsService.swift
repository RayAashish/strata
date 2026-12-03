import AppKit
import Foundation
import StrataCore

public struct InstalledAppChoice: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let name: String
    public let url: URL

    public init(name: String, url: URL) {
        self.name = name
        self.url = url
    }
}

/// Safe native macOS file system and workspace actions (Finder reveal, Open With, Pasteboard, Trash + Undo).
@MainActor
public final class FileActionsService {
    public static let shared = FileActionsService()

    private init() {}

    public func revealInFinder(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    public func openWithDefaultApp(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    public func open(_ urls: [URL], withApplicationAt appURL: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: config) { _, _ in }
    }

    public func compatibleApplications(for url: URL) -> [InstalledAppChoice] {
        let appURLs = NSWorkspace.shared.urlsForApplications(toOpen: url)
        var seen = Set<String>()
        var choices: [InstalledAppChoice] = []
        for appURL in appURLs {
            if seen.insert(appURL.path).inserted {
                let name = appURL.deletingPathExtension().lastPathComponent
                choices.append(InstalledAppChoice(name: name, url: appURL))
            }
        }
        return choices.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func copyPaths(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let joined = urls.map(\.path).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(joined, forType: .string)
    }

    public func copyFilenames(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let joined = urls.map(\.lastPathComponent).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(joined, forType: .string)
    }

    /// Moves files safely to macOS Trash using `FileManager.trashItem`, returning undoable records.
    public func moveToTrash(_ files: [IndexedFile]) throws -> [TrashedFileRecord] {
        var records: [TrashedFileRecord] = []
        let fm = FileManager.default
        for file in files {
            var resultingURL: NSURL?
            try fm.trashItem(at: file.url, resultingItemURL: &resultingURL)
            if let dest = resultingURL as URL? {
                records.append(TrashedFileRecord(originalURL: file.url, trashedURL: dest))
            }
        }
        return records
    }

    /// Restores previously trashed files back to their original directory.
    public func restoreFromTrash(_ records: [TrashedFileRecord]) throws -> Int {
        let fm = FileManager.default
        var restoredCount = 0
        for record in records {
            guard fm.fileExists(atPath: record.trashedURL.path) else { continue }
            let parentDir = record.originalURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: parentDir.path) {
                try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)
            }
            var targetURL = record.originalURL
            if fm.fileExists(atPath: targetURL.path) {
                // Avoid overwriting a newly created file at the same path
                let stem = targetURL.deletingPathExtension().lastPathComponent
                let ext = targetURL.pathExtension
                let suffix = " (restored)"
                let altName = ext.isEmpty ? "\(stem)\(suffix)" : "\(stem)\(suffix).\(ext)"
                targetURL = parentDir.appendingPathComponent(altName)
            }
            try fm.moveItem(at: record.trashedURL, to: targetURL)
            restoredCount += 1
        }
        return restoredCount
    }

    public func pickFolders() -> [URL] {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.prompt = "Index Folder"
        panel.message = "Select one or more folders to classify and index in Strata."
        return panel.runModal() == .OK ? panel.urls : []
    }

    public func exportCodeConfig(_ config: CodeExtensionConfiguration) throws -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "strata-code-extensions.json"
        panel.title = "Export Code Extension Rules"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let data = try config.exportJSONData()
        try data.write(to: url, options: .atomic)
        return url
    }

    public func importCodeConfig() throws -> CodeExtensionConfiguration? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = "Import Code Extension Rules"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let data = try Data(contentsOf: url)
        return try CodeExtensionConfiguration.importJSONData(data)
    }
}
