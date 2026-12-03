import Foundation

/// The five primary classification categories supported by Strata.
public enum FileCategory: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case audio
    case video
    case images
    case documents
    case code

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .audio: return "Audio"
        case .video: return "Video"
        case .images: return "Images"
        case .documents: return "Documents"
        case .code: return "Code"
        }
    }

    public var systemImage: String {
        switch self {
        case .audio: return "waveform"
        case .video: return "film.stack"
        case .images: return "photo.on.rectangle.angled"
        case .documents: return "doc.richtext"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }

    public var shortcutKey: Character {
        switch self {
        case .audio: return "1"
        case .video: return "2"
        case .images: return "3"
        case .documents: return "4"
        case .code: return "5"
        }
    }

    public var accentHex: String {
        switch self {
        case .audio: return "#06B6D4"
        case .video: return "#8B5CF6"
        case .images: return "#F97316"
        case .documents: return "#10B981"
        case .code: return "#3B82F6"
        }
    }

    /// Available sub-type format groups for non-code categories.
    public var formatGroups: [MediaFormatGroup] {
        MediaFormatGroup.groups(for: self)
    }
}

/// Sub-type groups inside Audio, Video, Images, and Documents for granular filtering.
public enum MediaFormatGroup: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    // Audio
    case audioLossless
    case audioLossy
    case audioMidiTracker
    case audioOther

    // Video
    case videoModern
    case videoBroadcastStream
    case videoLegacyOther

    // Images
    case imageRaster
    case imageVectorDesign
    case imageCameraRaw

    // Documents
    case docPdfEbook
    case docWordText
    case docSpreadsheet
    case docPresentation
    case docStructuredConfig

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .audioLossless: return "Lossless Audio"
        case .audioLossy: return "Lossy & Compressed"
        case .audioMidiTracker: return "MIDI & Tracker"
        case .audioOther: return "Other Audio"
        case .videoModern: return "Modern Containers"
        case .videoBroadcastStream: return "Broadcast & Streams"
        case .videoLegacyOther: return "Legacy & Other Video"
        case .imageRaster: return "Raster Photos & Web"
        case .imageVectorDesign: return "Vector & Design"
        case .imageCameraRaw: return "Camera RAW"
        case .docPdfEbook: return "PDF & eBooks"
        case .docWordText: return "Text & Word Processing"
        case .docSpreadsheet: return "Spreadsheets & Data"
        case .docPresentation: return "Presentations"
        case .docStructuredConfig: return "Structured Config & Markup"
        }
    }

    public static func groups(for category: FileCategory) -> [MediaFormatGroup] {
        switch category {
        case .audio:
            return [.audioLossless, .audioLossy, .audioMidiTracker, .audioOther]
        case .video:
            return [.videoModern, .videoBroadcastStream, .videoLegacyOther]
        case .images:
            return [.imageRaster, .imageVectorDesign, .imageCameraRaw]
        case .documents:
            return [.docPdfEbook, .docWordText, .docSpreadsheet, .docPresentation, .docStructuredConfig]
        case .code:
            return []
        }
    }
}

/// Navigation scope selected in the primary sidebar.
public enum SidebarScope: Hashable, Identifiable, Sendable {
    case allFiles
    case category(FileCategory)
    case pinned
    case smartFilter(UUID)

    public var id: String {
        switch self {
        case .allFiles: return "scope.all"
        case .category(let cat): return "scope.cat.\(cat.rawValue)"
        case .pinned: return "scope.pinned"
        case .smartFilter(let uuid): return "scope.smart.\(uuid.uuidString)"
        }
    }

    /// Stable persistence key used for per-category sort preferences.
    public var sortPreferenceKey: String {
        switch self {
        case .allFiles: return "all"
        case .category(let cat): return cat.rawValue
        case .pinned: return "pinned"
        case .smartFilter(let uuid): return "smart.\(uuid.uuidString)"
        }
    }

    public var category: FileCategory? {
        if case .category(let cat) = self { return cat }
        return nil
    }
}
