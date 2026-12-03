import Foundation
import Testing
import UniformTypeIdentifiers
@testable import StrataCore

@Suite("File Classification Tests")
struct FileClassifierTests {
    private let classifier = FileClassifier(codeConfiguration: .default)

    @Test("Classifies Audio formats comprehensively and assigns format groups")
    func audioClassification() {
        let samples = [
            "track.mp3", "master.wav", "album.flac", "podcast.aac", "song.m4a",
            "voice.ogg", "stream.opus", "legacy.wma", "studio.aiff", "apple.alac",
            "iphone.caf", "memo.amr", "score.mid", "synth.midi", "archive.ape",
            "hybrid.wv", "sacd.dsf", "tracker.xm"
        ]
        for file in samples {
            let res = classifier.classify(fileName: file)
            #expect(res.category == .audio, "Expected \(file) to classify as Audio")
        }

        #expect(classifier.classify(fileName: "master.flac").formatGroup == .audioLossless)
        #expect(classifier.classify(fileName: "track.mp3").formatGroup == .audioLossy)
        #expect(classifier.classify(fileName: "score.midi").formatGroup == .audioMidiTracker)

        // UTType conformance fallback even with generic/custom extensionless UTType
        let utRes = classifier.classify(fileName: "custom_stream.unknownaudio", utType: .audio)
        #expect(utRes.category == .audio)
    }

    @Test("Classifies Video formats and handles UTType.movie / UTType.video")
    func videoClassification() {
        let samples = [
            "movie.mp4", "clip.mov", "anime.mkv", "capture.avi", "web.webm",
            "itunes.m4v", "stream.flv", "old.wmv", "bluray.m2ts", "phone.3gp",
            "open.ogv", "cinema.mxf", "dvd.vob", "cinema.braw"
        ]
        for file in samples {
            let res = classifier.classify(fileName: file)
            #expect(res.category == .video, "Expected \(file) to classify as Video")
        }

        #expect(classifier.classify(fileName: "clip.mp4").formatGroup == .videoModern)
        #expect(classifier.classify(fileName: "bluray.m2ts").formatGroup == .videoBroadcastStream)
        #expect(classifier.classify(fileName: "capture.avi").formatGroup == .videoLegacyOther)

        let utRes = classifier.classify(fileName: "broadcast.customvid", utType: .movie)
        #expect(utRes.category == .video)
    }

    @Test("Disambiguates .ts between TypeScript source and MPEG-TS video stream")
    func tsDisambiguation() throws {
        // Without file on disk (or text .ts on disk) with TypeScript enabled -> Code
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("StrataTS_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let tsCodeURL = tmpDir.appendingPathComponent("service.ts")
        try "export interface User { id: string }\n".write(to: tsCodeURL, atomically: true, encoding: .utf8)
        let codeRes = classifier.classify(fileName: "service.ts", fileURL: tsCodeURL)
        #expect(codeRes.category == .code)
        #expect(codeRes.codeLanguage == "TypeScript")

        // Binary MPEG-2 Transport Stream with 0x47 sync bytes at offsets 0 and 188 -> Video
        var bytes = [UInt8](repeating: 0x00, count: 376)
        bytes[0] = 0x47
        bytes[188] = 0x47
        let mpegTSURL = tmpDir.appendingPathComponent("recording.ts")
        try Data(bytes).write(to: mpegTSURL)
        let videoRes = classifier.classify(fileName: "recording.ts", fileURL: mpegTSURL)
        #expect(videoRes.category == .video)
        #expect(videoRes.formatGroup == .videoBroadcastStream)

        // When TypeScript is disabled, .ts falls back to Video
        var noTSConfig = CodeExtensionConfiguration.default
        if let idx = noTSConfig.topLanguages.firstIndex(where: { $0.id == "typescript" }) {
            noTSConfig.topLanguages[idx].isEnabled = false
        }
        let noTSClassifier = FileClassifier(codeConfiguration: noTSConfig)
        let fallbackRes = noTSClassifier.classify(fileName: "service.ts", fileURL: tsCodeURL)
        #expect(fallbackRes.category == .video)
    }

    @Test("Classifies Image formats including RAW, Vector, and UTType.image")
    func imageClassification() {
        let samples = [
            "photo.png", "pic.jpg", "alt.jpeg", "modern.webp", "iphone.heic",
            "burst.heif", "nextgen.avif", "anim.gif", "scan.tiff", "scan2.tif",
            "bitmap.bmp", "logo.svg", "sensor.raw", "canon.cr2", "nikon.nef",
            "sony.arw", "adobe.dng", "favicon.ico", "design.psd", "jxl.jxl",
            "vector.eps", "illus.ai"
        ]
        for file in samples {
            let res = classifier.classify(fileName: file)
            #expect(res.category == .images, "Expected \(file) to classify as Images")
        }

        #expect(classifier.classify(fileName: "sony.arw").formatGroup == .imageCameraRaw)
        #expect(classifier.classify(fileName: "logo.svg").formatGroup == .imageVectorDesign)
        #expect(classifier.classify(fileName: "photo.webp").formatGroup == .imageRaster)

        let utRes = classifier.classify(fileName: "frame.customimg", utType: .image)
        #expect(utRes.category == .images)
    }

    @Test("Classifies Documents across Office, iWork, eBooks, structured text, and UTType")
    func documentClassification() {
        let samples = [
            "report.pdf", "essay.doc", "thesis.docx", "sheet.xls", "budget.xlsx",
            "data.csv", "deck.ppt", "slides.pptx", "notes.txt", "letter.rtf",
            "readme.md", "guide.markdown", "brochure.pages", "ledger.numbers",
            "talk.keynote", "book.epub", "writer.odt", "calc.ods", "impress.odp",
            "paper.tex", "config.json", "manifest.xml", "docker-compose.yaml",
            "ci.yml", "README", "LICENSE"
        ]
        for file in samples {
            let res = classifier.classify(fileName: file)
            #expect(res.category == .documents, "Expected \(file) to classify as Documents")
        }

        #expect(classifier.classify(fileName: "report.pdf").formatGroup == .docPdfEbook)
        #expect(classifier.classify(fileName: "budget.xlsx").formatGroup == .docSpreadsheet)
        #expect(classifier.classify(fileName: "talk.keynote").formatGroup == .docPresentation)
        #expect(classifier.classify(fileName: "config.json").formatGroup == .docStructuredConfig)

        let utRes = classifier.classify(fileName: "archive.customdoc", utType: .compositeContent)
        #expect(utRes.category == .documents)
    }

    @Test("Classifies all Default Top 10 Programming Languages and compound suffixes")
    func topTenCodeLanguagesClassification() {
        let cases: [(String, String, String)] = [
            ("PharmacyManagementService.java", "Java", "java"),
            ("Main.class", "Java", "class"),
            ("app.jar", "Java", "jar"),
            ("build.gradle", "Java", "gradle"),
            ("script.py", "Python", "py"),
            ("gui.pyw", "Python", "pyw"),
            ("types.pyi", "Python", "pyi"),
            ("kernel.c", "C", "c"),
            ("kernel.h", "C", "h"),
            ("engine.cpp", "C++", "cpp"),
            ("algo.cc", "C++", "cc"),
            ("math.cxx", "C++", "cxx"),
            ("engine.hpp", "C++", "hpp"),
            ("defs.hh", "C++", "hh"),
            ("tmpl.hxx", "C++", "hxx"),
            ("index.js", "JavaScript", "js"),
            ("module.mjs", "JavaScript", "mjs"),
            ("legacy.cjs", "JavaScript", "cjs"),
            ("Button.jsx", "JavaScript", "jsx"),
            ("App.ts", "TypeScript", "ts"),
            ("Page.tsx", "TypeScript", "tsx"),
            ("env.d.ts", "TypeScript", "d.ts"),
            ("StrataApp.swift", "Swift", "swift"),
            ("main.rs", "Rust", "rs"),
            ("Cargo.toml", "Rust", "toml"),
            ("server.go", "Go", "go"),
            ("MainActivity.kt", "Kotlin", "kt"),
        ]

        for (filename, expectedLang, expectedExt) in cases {
            let res = classifier.classify(fileName: filename)
            #expect(res.category == .code, "Expected \(filename) to classify as Code")
            #expect(res.codeLanguage == expectedLang, "Expected \(filename) language \(expectedLang), got \(res.codeLanguage ?? "nil")")
            #expect(res.matchedExtension == expectedExt)
        }

        // Dual attribution for `.kts` (Java + Kotlin)
        let ktsRes = classifier.classify(fileName: "build.gradle.kts")
        #expect(ktsRes.category == .code)
        #expect(ktsRes.codeTags.contains("Java"))
        #expect(ktsRes.codeTags.contains("Kotlin"))
    }

    @Test("Handles uppercase extensions and live in-memory reclassification")
    func uppercaseAndReclassification() {
        #expect(classifier.classify(fileName: "PHOTO.JPG").category == .images)
        #expect(classifier.classify(fileName: "SONG.FLAC").category == .audio)
        #expect(classifier.classify(fileName: "CLIP.MKV").category == .video)
        #expect(classifier.classify(fileName: "REPORT.PDF").category == .documents)
        #expect(classifier.classify(fileName: "MAIN.SWIFT").category == .code)

        let root = URL(fileURLWithPath: "/tmp/Reclassify", isDirectory: true)
        let url = root.appendingPathComponent("schema.sql")
        let initial = IndexedFile(
            url: url,
            rootFolderURL: root,
            size: 128,
            dateModified: Date(),
            dateCreated: Date(),
            isHidden: false,
            utTypeIdentifier: nil,
            classification: classifier.classify(fileName: "schema.sql")
        )
        #expect(initial.category != .code)

        var updatedConfig = CodeExtensionConfiguration.default
        updatedConfig.upsertCustomRule(pattern: "sql", groupName: "Data & Query", isEnabled: true)
        let updatedClassifier = FileClassifier(codeConfiguration: updatedConfig)
        let reclassified = updatedClassifier.reclassify(initial)
        #expect(reclassified.category == .code)
        #expect(reclassified.classification.codeLanguage == "Data & Query")
    }
}
