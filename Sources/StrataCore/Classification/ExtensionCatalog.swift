import Foundation
import UniformTypeIdentifiers

/// Comprehensive format catalogs and sub-type mappings for Audio, Video, Images, and Documents.
/// Note: `FileClassifier` ALSO performs `UTType` conformance checks so formats outside these
/// maps are still accepted seamlessly across all non-code categories.
public enum ExtensionCatalog {
    // MARK: - Audio
    public static let audioLossless: Set<String> = [
        "wav", "flac", "alac", "aiff", "aif", "aifc", "ape", "wv", "dsf", "dff",
        "dsd", "tak", "tta", "shn", "ofr", "ofs", "caf", "pcm", "lpcm", "rf64", "w64"
    ]
    public static let audioLossy: Set<String> = [
        "mp3", "aac", "m4a", "m4b", "m4p", "m4r", "ogg", "oga", "opus", "wma",
        "amr", "awb", "ac3", "eac3", "dts", "dtshd", "mp2", "mp1", "mpa", "spx",
        "mpc", "mpp", "mp+", "ra", "ram", "at3", "oma", "aa", "aax", "vox", "gsm"
    ]
    public static let audioMidiTracker: Set<String> = [
        "mid", "midi", "kar", "rmi", "smf", "mod", "xm", "it", "s3m", "mtm",
        "umx", "669", "med", "okt", "stm", "ult", "far", "sf2", "sfz", "dls"
    ]
    public static let audioOther: Set<String> = [
        "mka", "au", "snd", "voc", "8svx", "svx", "cda", "webm_audio", "weba",
        "aa3", "adx", "aix", "ast", "brstm", "bcstm", "bfstm", "hca", "nist", "sph"
    ]
    public static let allAudioExtensions: Set<String> =
        audioLossless.union(audioLossy).union(audioMidiTracker).union(audioOther)

    // MARK: - Video
    public static let videoModern: Set<String> = [
        "mp4", "mov", "mkv", "webm", "m4v", "mk3d", "mp4v", "m4e", "hevc", "h265", "h264", "av1"
    ]
    public static let videoBroadcastStream: Set<String> = [
        "ts", "m2ts", "mts", "mxf", "trp", "tp", "vdr", "dvr-ms", "wtv", "ismv", "m3u8"
    ]
    public static let videoLegacyOther: Set<String> = [
        "avi", "flv", "f4v", "wmv", "asf", "3gp", "3g2", "3gpp", "ogv", "ogm",
        "mpg", "mpeg", "mpe", "mpv", "m2v", "m1v", "vob", "ifo", "rm", "rmvb",
        "divx", "xvid", "swf", "dv", "dif", "bik", "smk", "drc", "gifv", "nut",
        "r3d", "braw", "crm", "ari", "ivf", "y4m", "yuv", "qt", "roq", "nsv", "amv"
    ]
    public static let allVideoExtensions: Set<String> =
        videoModern.union(videoBroadcastStream).union(videoLegacyOther)

    // MARK: - Images
    public static let imageRaster: Set<String> = [
        "png", "jpg", "jpeg", "jpe", "jfif", "pjpeg", "pjp", "webp", "heic", "heif",
        "heics", "heifs", "hif", "avif", "avifs", "gif", "tiff", "tif", "bmp", "dib",
        "ico", "cur", "icns", "jxl", "jp2", "j2k", "jpf", "jpx", "jpm", "mj2",
        "tga", "dds", "pcx", "ppm", "pgm", "pbm", "pnm", "wbmp", "qoi", "exr",
        "hdr", "rgbe", "pfm", "xbm", "xpm", "sgi", "rgb", "rgba", "bw", "int", "apng"
    ]
    public static let imageVectorDesign: Set<String> = [
        "svg", "svgz", "psd", "psb", "ai", "eps", "epsf", "xcf", "kra", "ora",
        "afphoto", "afdesign", "cdr", "wmf", "emf", "sketch", "xd", "fig"
    ]
    public static let imageCameraRaw: Set<String> = [
        "raw", "cr2", "cr3", "crw", "nef", "nrw", "arw", "srf", "sr2", "dng",
        "orf", "rw2", "raf", "pef", "x3f", "srw", "erf", "mrw", "kdc", "dcr",
        "3fr", "fff", "iiq", "mos", "rwl", "bay", "cap", "eip", "mef", "mdc", "ptx", "r3d_still"
    ]
    public static let allImageExtensions: Set<String> =
        imageRaster.union(imageVectorDesign).union(imageCameraRaw)

    // MARK: - Documents
    public static let docPdfEbook: Set<String> = [
        "pdf", "epub", "mobi", "azw", "azw3", "fb2", "djvu", "djv", "chm",
        "cbr", "cbz", "cb7", "cbt", "xps", "oxps", "ibooks", "lrf", "pdb"
    ]
    public static let docWordText: Set<String> = [
        "doc", "docx", "docm", "dot", "dotx", "dotm", "txt", "text", "rtf", "rtfd",
        "md", "markdown", "mdx", "rst", "adoc", "asciidoc", "org", "tex", "latex",
        "ltx", "bib", "pages", "odt", "ott", "odm", "wpd", "wps", "abw", "sxw",
        "hwp", "hwpx", "log", "nfo", "man", "1", "me", "readme", "license"
    ]
    public static let docSpreadsheet: Set<String> = [
        "xls", "xlsx", "xlsm", "xlsb", "xlt", "xltx", "xltm", "csv", "tsv",
        "numbers", "ods", "ots", "sxc", "slk", "dif_sheet", "wk1", "wk3", "wk4"
    ]
    public static let docPresentation: Set<String> = [
        "ppt", "pptx", "pptm", "pot", "potx", "potm", "pps", "ppsx", "ppsm",
        "key", "keynote", "odp", "otp", "sxi"
    ]
    public static let docStructuredConfig: Set<String> = [
        "json", "jsonc", "json5", "ndjson", "jsonl", "xml", "xsd", "xsl", "xslt",
        "plist", "yaml", "yml", "toml", "ini", "cfg", "conf", "properties", "env",
        "srt", "vtt", "sub", "ass", "ssa", "lrc", "ics", "vcf", "eml", "msg",
        "mbox", "html", "htm", "xhtml", "mhtml", "odg", "odf"
    ]
    public static let allDocumentExtensions: Set<String> =
        docPdfEbook
            .union(docWordText)
            .union(docSpreadsheet)
            .union(docPresentation)
            .union(docStructuredConfig)

    /// Well-known extensionless text/documentation filenames classified as Documents.
    public static let extensionlessDocumentNames: Set<String> = [
        "readme", "license", "licence", "changelog", "changes", "contributing",
        "authors", "notice", "copying", "install", "todo", "history", "patents"
    ]

    /// Dual-purpose extensions that belong to non-code categories whenever the corresponding Code language is disabled.
    public static let dualPurposeExtensions: Set<String> = ["ts", "toml", "html", "htm", "css", "xml", "json", "yaml", "yml"]

    public static func audioGroup(for ext: String) -> MediaFormatGroup {
        if audioLossless.contains(ext) { return .audioLossless }
        if audioLossy.contains(ext) { return .audioLossy }
        if audioMidiTracker.contains(ext) { return .audioMidiTracker }
        return .audioOther
    }

    public static func videoGroup(for ext: String) -> MediaFormatGroup {
        if videoModern.contains(ext) { return .videoModern }
        if videoBroadcastStream.contains(ext) { return .videoBroadcastStream }
        return .videoLegacyOther
    }

    public static func imageGroup(for ext: String) -> MediaFormatGroup {
        if imageCameraRaw.contains(ext) { return .imageCameraRaw }
        if imageVectorDesign.contains(ext) { return .imageVectorDesign }
        return .imageRaster
    }

    public static func documentGroup(for ext: String, utType: UTType? = nil) -> MediaFormatGroup {
        if docPdfEbook.contains(ext) || utType?.conforms(to: .pdf) == true || utType?.conforms(to: .epub) == true {
            return .docPdfEbook
        }
        if docSpreadsheet.contains(ext) || utType?.conforms(to: .spreadsheet) == true {
            return .docSpreadsheet
        }
        if docPresentation.contains(ext) || utType?.conforms(to: .presentation) == true {
            return .docPresentation
        }
        if docStructuredConfig.contains(ext) || utType?.conforms(to: .json) == true || utType?.conforms(to: .xml) == true || utType?.conforms(to: .yaml) == true || utType?.conforms(to: .propertyList) == true {
            return .docStructuredConfig
        }
        return .docWordText
    }
}
