// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// Lyrics in Chinese coming in. Runs as part of the main suite (BugfixSelfTest). The words are made up.
@MainActor
enum LyricsSelfTest {
    /// "name: slide | slide" for each section, a slide's lines joined with a slash.
    private static func shape(_ groups: [SlideGroup]) -> [String] {
        groups.map { g in g.name + ": " + g.slides.map { $0.plainText.replacingOccurrences(of: "\n", with: "/") }.joined(separator: " | ") }
    }

    static func run(_ check: (String, Bool) -> Void) {
        func parse(_ s: String) -> [String] { shape(LyricParser.parse(s, numberedVerses: true)) }

        check("lyrics.chineseSections", parse("主歌\n測試一\n測試二\n\n副歌：\n測試三\n\n【橋段】\n測試四\n\n第二節\n測試五")
              == ["主歌: 測試一/測試二", "副歌: 測試三", "橋段: 測試四", "第二節: 測試五"])
        check("lyrics.chineseNumbers", ["主歌1", "主歌 2", "主歌二", "副歌 x2", "第１節", "第 十二 段"].allSatisfy { LyricParser.sectionName($0) == $0 })
        check("lyrics.englishFullWidth", LyricParser.sectionName("Verse 1：") == "Verse 1" && LyricParser.sectionName("【Chorus】") == "Chorus"
              && LyricParser.sectionName("Verse 2:") == "Verse 2" && LyricParser.sectionName("[Anything]") == "Anything")
        check("lyrics.wordsStayWords", ["副歌再唱一次", "主歌聲", "第一次測試", "第一節測試", "第節", "【測試】", "Chorus of tests"].allSatisfy { LyricParser.sectionName($0) == nil })
        check("lyrics.sectionColors", SlideGroup.defaultColor(for: "副歌 2") == SlideGroup.defaultColor(for: "Chorus")
              && SlideGroup.defaultColor(for: "第一節") == SlideGroup.defaultColor(for: "Verse")
              && SlideGroup.defaultColor(for: "導歌") == SlideGroup.defaultColor(for: "Pre-Chorus"))
        check("lyrics.numberedVerses", parse("1. 測試一\n測試二\n\n副歌\n測試三\n\n2.\n測試四\n３、測試五")
              == ["Verse 1: 測試一/測試二", "副歌: 測試三", "Verse 2: 測試四", "Verse 3: 測試五"])
        check("lyrics.notVerseNumbers", ["3.16 測試", "1999. 測試", "0. 測試", "1... 測試", "10 測試", "1"].allSatisfy { ChineseLyrics.numbered($0) == nil })

        // Editing the words on slides leaves numbered points where they are
        let points = Presentation(name: "x", kind: .message, groups: [SlideGroup(name: "重點", color: .white, slides: [.text("1. 測試一\n2. 測試二")])])
        check("lyrics.editKeepsNumberedPoints", shape(EditorView.merge(text: EditorView.asLyrics(points), linesPerSlide: 0, into: points).groups) == ["重點: 1. 測試一/2. 測試二"])

        // Encodings, through a file as an import reads it
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lyrics-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        func read(_ s: String, _ e: String.Encoding) -> String? {
            guard let d = s.data(using: e) else { return nil }
            try? d.write(to: url)
            return try? TextImport.readText(url)
        }
        let big5 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.dosChineseTrad.rawValue)))
        // Both an even and an odd number of bytes: an even one used to pass for UTF-16
        for (i, s) in ["第一節\r\n測試歌詞，許功蓋", "第一節\n測試歌詞 A", "Verse 1\n測試 test 歌詞"].enumerated() {
            check("lyrics.big5.\(i)", read(s, big5) == s)
        }
        check("lyrics.utf16", read("副歌\n測試", .utf16) == "副歌\n測試")
        check("lyrics.utf8", read("副歌\n測試", .utf8) == "副歌\n測試")
        for (i, s) in ["Café réservé, été", "Señor, él está aquí", "It\u{2019}s \u{201C}testing\u{201D} words", "Größe über Straße"].enumerated() {
            check("lyrics.western.\(i)", read(s, .windowsCP1252) == s && read(s + " ", .windowsCP1252) == s + " ")
        }
        _ = read("1. 測試一\n\n副歌\n測試二", big5)
        check("lyrics.importBig5File", (try? TextImport.any(url: url)).map { shape($0.groups) } == ["Verse 1: 測試一", "副歌: 測試二"])
    }
}
#endif
