import SwiftUI
import StrataCore

/// Shared visual theme helpers across Strata views.
public enum StrataTheme {
    public static func color(for category: FileCategory) -> Color {
        switch category {
        case .audio: return Color(red: 0.02, green: 0.71, blue: 0.83)     // Cyan #06B6D4
        case .video: return Color(red: 0.55, green: 0.36, blue: 0.96)     // Violet #8B5CF6
        case .images: return Color(red: 0.98, green: 0.45, blue: 0.09)    // Coral/Amber #F97316
        case .documents: return Color(red: 0.06, green: 0.73, blue: 0.51) // Emerald #10B981
        case .code: return Color(red: 0.23, green: 0.51, blue: 0.96)      // Cobalt #3B82F6
        }
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    public static func loadBrandIcon() -> NSImage? {
        if let url = Bundle.module.url(forResource: "AppBrandIcon", withExtension: "png", subdirectory: "Resources")
            ?? Bundle.module.url(forResource: "AppBrandIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSImage(named: "AppIcon")
    }
}

/// Renders text with fuzzy-matched UTF-16 character ranges highlighted cleanly.
public struct HighlightedText: View {
    public let text: String
    public let ranges: [CharacterOffsetRange]
    public let highlightColor: Color
    public let baseFont: Font

    public init(
        text: String,
        ranges: [CharacterOffsetRange],
        highlightColor: Color = .accentColor,
        baseFont: Font = .body
    ) {
        self.text = text
        self.ranges = ranges
        self.highlightColor = highlightColor
        self.baseFont = baseFont
    }

    public var body: some View {
        Text(attributedText)
            .font(baseFont)
    }

    private var attributedText: AttributedString {
        var attributed = AttributedString(text)
        guard !ranges.isEmpty else { return attributed }

        let utf16Count = text.utf16.count
        for range in ranges {
            guard range.location >= 0,
                  range.length > 0,
                  range.location + range.length <= utf16Count else {
                continue
            }
            let startUTF16 = String.Index(utf16Offset: range.location, in: text)
            let endUTF16 = String.Index(utf16Offset: range.location + range.length, in: text)
            if let attrStart = AttributedString.Index(startUTF16, within: attributed),
               let attrEnd = AttributedString.Index(endUTF16, within: attributed) {
                attributed[attrStart..<attrEnd].backgroundColor = highlightColor.opacity(0.24)
                attributed[attrStart..<attrEnd].foregroundColor = highlightColor
                attributed[attrStart..<attrEnd].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return attributed
    }
}
