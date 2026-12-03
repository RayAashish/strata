import AppKit
import QuickLookUI

/// Native Quick Look (`QLPreviewPanel`) bridge for instant Spacebar & toolbar file previews.
@MainActor
public final class QuickLookCoordinator: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    public static let shared = QuickLookCoordinator()

    public private(set) var previewURLs: [URL] = []

    private override init() {
        super.init()
    }

    public func updateSelection(_ urls: [URL]) {
        self.previewURLs = urls
        if let panel = QLPreviewPanel.shared(), panel.isVisible {
            panel.reloadData()
        }
    }

    public func togglePreview(for urls: [URL]) {
        guard !urls.isEmpty else { return }
        self.previewURLs = urls
        guard let panel = QLPreviewPanel.shared() else { return }

        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.dataSource = self
            panel.delegate = self
            panel.makeKeyAndOrderFront(nil)
            panel.reloadData()
        }
    }

    nonisolated public func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated {
            previewURLs.count
        }
    }

    nonisolated public func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let url: URL? = MainActor.assumeIsolated {
            guard index >= 0 && index < previewURLs.count else { return nil }
            return previewURLs[index]
        }
        return url as NSURL?
    }
}
