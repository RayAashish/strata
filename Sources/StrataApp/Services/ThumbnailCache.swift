import AppKit
import Foundation
import QuickLookThumbnailing

/// Asynchronous thumbnail generator and LRU memory cache for Gallery cards and the Inspector pane.
@MainActor
public final class ThumbnailCache {
    public static let shared = ThumbnailCache()

    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 400
    }

    public func cachedImage(for url: URL, maxPixelSize: CGFloat) -> NSImage? {
        let key = "\(url.path)#\(Int(maxPixelSize))" as NSString
        return cache.object(forKey: key)
    }

    public func loadThumbnail(for url: URL, size: CGSize = CGSize(width: 240, height: 180)) async -> NSImage {
        let key = "\(url.path)#\(Int(size.width))" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: NSScreen.main?.backingScaleFactor ?? 2.0,
            representationTypes: .thumbnail
        )

        if let image = await generate(request: request) {
            cache.setObject(image, forKey: key)
            return image
        }

        let fallbackIcon = NSWorkspace.shared.icon(forFile: url.path)
        fallbackIcon.size = size
        return fallbackIcon
    }

    private func generate(request: QLThumbnailGenerator.Request) async -> NSImage? {
        await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                if let rep = representation {
                    continuation.resume(returning: rep.nsImage)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
