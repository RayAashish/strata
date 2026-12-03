import AppKit
import Foundation
import UniformTypeIdentifiers

/// O(1) memory-cached file type icon resolver avoiding per-row disk hits on the main thread.
@MainActor
public final class IconCache {
    public static let shared = IconCache()

    private let cache = NSCache<NSString, NSImage>()
    private let genericFileIcon: NSImage
    private let genericFolderIcon: NSImage

    private init() {
        cache.countLimit = 512
        self.genericFileIcon = NSWorkspace.shared.icon(for: .data)
        self.genericFolderIcon = NSWorkspace.shared.icon(for: .folder)
    }

    public func icon(forExtension ext: String, utTypeIdentifier: String?, isPackage: Bool) -> NSImage {
        let keyString: String
        if let utTypeIdentifier, !utTypeIdentifier.isEmpty {
            keyString = "ut:\(utTypeIdentifier)"
        } else if !ext.isEmpty {
            keyString = "ext:\(ext)"
        } else if isPackage {
            return genericFolderIcon
        } else {
            return genericFileIcon
        }

        let key = keyString as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let resolvedType: UTType
        if let utTypeIdentifier, let ut = UTType(utTypeIdentifier) {
            resolvedType = ut
        } else if !ext.isEmpty, let ut = UTType(filenameExtension: ext) {
            resolvedType = ut
        } else {
            resolvedType = isPackage ? .package : .data
        }

        let image = NSWorkspace.shared.icon(for: resolvedType)
        cache.setObject(image, forKey: key)
        return image
    }
}
