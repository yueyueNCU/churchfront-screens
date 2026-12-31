// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// Imported translations and Chinese references. Runs as part of the main suite (BugfixSelfTest). The text is made up.
@MainActor
enum BibleSelfTest {
    /// 66 books of one chapter, except book 43, which has a chapter 3 of 18 verses.
    private static func table(skipping: Int? = nil) -> String {
        var rows = ["\u{FEFF}book_number\tbook_code\tbook_name\tchapter\tverse\ttext\tsource_url\tsource_annotation"]
        func row(_ b: Int, _ c: Int, _ v: Int, _ text: String) {
            rows.append("\(b)\tx\t\(b == 43 ? "約翰福音" : "測試書\(b)")\t\(c)\t\(v)\t\(text)\thttps://example.org/\t")
        }
        for b in 1...66 {
            row(b, 1, 1, "測試經文。")
            guard b == 43 else { continue }
            row(b, 2, 1, "測試經文。")
            for v in 1...18 where v != skipping { row(b, 3, v, v == 17 ? "（併入上節）" : (v == 18 ? String(repeating: "「測試一句話。」", count: 30) : "第\(v)句。")) }
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }

    /// The last chapter of every book, whole and from its first verse, reads back as it was picked.
    private static func menusRoundTrip(_ t: Bible) -> Bool {
        t.books.indices.allSatisfy { i in
            let whole = BiblePick(book: i, chapter: t.books[i].chapters.count)
            let verse = BiblePick(book: i, chapter: whole.chapter, from: 1, to: 1)
            return BiblePick(whole.text(t), in: t) == whole && BiblePick(verse.text(t), in: t) == verse
        }
    }

    static func run(_ check: (String, Bool) -> Void) {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("cs-bible-\(UUID().uuidString)")
        try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let file = dir.appendingPathComponent("Fixture Bible.tsv")
        try! Data(table().utf8).write(to: file)

        let bible = try? BibleLibrary.importFile(file)
        let kept = BibleLibrary.folder.appendingPathComponent("Fixture Bible.json")
        defer { try? fm.removeItem(at: kept) }
        check("bible.importKeepsInLibrary", bible != nil && fm.fileExists(atPath: kept.path) && BibleLibrary.named("fixture bible")?.books.count == 66)
        guard let b = BibleLibrary.named("Fixture Bible") else { return }

        func ref(_ s: String, _ t: Bible = b) -> String? { try? t.passages(s).map(\.reference).joined(separator: "; ") }
        check("bible.chineseReference", ref("約3:16") == "約翰福音 3:16" && ref("約翰福音 3：1－2") == "約翰福音 3:1–2" && ref("約 ３：１６；3:18") == "約翰福音 3:16; 約翰福音 3:18")
        check("bible.englishReferenceInAnyTranslation", ref("John 3:16") == "約翰福音 3:16" && ref("jn 3") == "約翰福音 3")
        check("bible.chineseReferenceInKJV", ref("約一 4:8", .kjv) == "1 John 4:8" && ref("詩23", .kjv) == "Psalm 23" && ref("約翰壹書4:8", .kjv) == "1 John 4:8")
        check("bible.kjvReferences", ref("1 Cor 13:4-7", .kjv) == "1 Corinthians 13:4–7" && ref("Matthew 11:28-30; ps 1", .kjv) == "Matthew 11:28–30; Psalm 1" && ref("Nobook 1", .kjv) == nil)

        check("bible.everyChineseShortForm", (0..<66).allSatisfy { i in
            let short = Bible.chineseShortName(i)
            return ["\(short) 1:1", "\(short)1:1", "\(short)1章1節"].allSatisfy { (try? Bible.kjv.passages($0))?.first?.verses.first?.book == i }
        })
        check("bible.chineseWrittenOut", ref("太 3:5-6", .kjv) == "Matthew 3:5–6" && ref("馬太福音第3章第5-6節", .kjv) == "Matthew 3:5–6"
              && ref("太3章5～6節", .kjv) == "Matthew 3:5–6" && ref("詩篇23篇", .kjv) == "Psalm 23" && ref("太 3:5-6；5章3節", .kjv) == "Matthew 3:5–6; Matthew 5:3")

        // Commas separate passages too, and nothing after one is dropped
        check("bible.commas", ref("太 3:5,8", .kjv) == "Matthew 3:5; Matthew 3:8" && ref("太 3:5-6、8-10，5:3", .kjv) == "Matthew 3:5–6; Matthew 3:8–10; Matthew 5:3"
              && ref("John 3:16, Psalm 23", .kjv) == "John 3:16; Psalm 23" && ref("詩 23、24", .kjv) == "Psalm 23; Psalm 24" && ref("Jude 3, 5", .kjv) == "Jude 1:3; Jude 1:5")
        check("bible.commaProblemsAreSaid", ref("太 3:5,99", .kjv) == nil && ref("太 3:5, nobook 3", .kjv) == nil && ref("太 3:5,", .kjv) == "Matthew 3:5")
        check("bible.examplesReadWhole", (try? Bible.kjv.passages(Bible.kjv.examples.long))?.count == 4 && (try? Bible.kjv.passages(b.examples.long))?.count == 3)
        check("bible.menusAfterComma", BiblePick("太 3:5,8", in: .kjv) == BiblePick(book: 39, chapter: 3, from: 8, to: 8)
              && BiblePick(book: 42, chapter: 3, from: 16).replacingLast(in: "太 3:5，", .kjv) == "太 3:5， John 3:16")

        // Examples are in the translation's language, and can be typed as they are shown
        check("bible.examplesFollowTranslation", b.examples.verse == "約 3:16" && Bible.kjv.examples.verse == "John 3:16"
              && [b.examples, Bible.kjv.examples].allSatisfy { e in [e.verse, e.chapter].allSatisfy { ref($0, .kjv) != nil } })

        // The menus read the reference and write it
        let kjv = Bible.kjv
        check("bible.menusRead", BiblePick("太 3:5-6", in: kjv) == BiblePick(book: 39, chapter: 3, from: 5, to: 6) && BiblePick("jn 3", in: kjv) == BiblePick(book: 42, chapter: 3)
              && BiblePick("John 3:16;", in: kjv) == nil && BiblePick("", in: kjv) == nil && BiblePick("John 3-4", in: kjv) == nil)
        check("bible.menusWrite", BiblePick(book: 42, chapter: 3, from: 16, to: 18).replacingLast(in: "太 3:5; 約 1", kjv) == "太 3:5; John 3:16-18"
              && BiblePick(book: 42, chapter: 3, from: 16).replacingLast(in: "太 3:5;", kjv) == "太 3:5; John 3:16"
              && BiblePick(book: 42, chapter: 3).replacingLast(in: "太 3", kjv) == "John 3")
        check("bible.menusRoundTrip", menusRoundTrip(kjv))

        let joined = (try? b.passages("約3:16-17")).map { b.slides(for: $0[0]) } ?? []
        check("bible.noteLeftOffSlides", joined.count == 1 && joined.first?.text == "第16句。" && joined.first?.label == "約翰福音 3:16–17")
        check("bible.noteAloneIsShown", (try? b.passages("約3:17")).map { b.slides(for: $0[0]).first?.text } == "（併入上節）")
        check("bible.hanVersesNotSpaced", (try? b.passages("約3:1-2")).map { b.slides(for: $0[0]).first?.text } == "第1句。第2句。")
        let long = (try? b.passages("約3:18")).map { b.slides(for: $0[0]) } ?? []
        check("bible.hanSplitsAfterClosingQuote", long.count > 1 && long.allSatisfy { $0.text.hasPrefix("「") && $0.text.hasSuffix("」") && $0.text.count <= 111 })

        let barclay = table().replacingOccurrences(of: "https://example.org/", with: "https://example.org/?version=tghg&strong=0")
        check("bible.barclayWithAndWithoutReadings", (try? BibleFile.table(barclay, fileName: "x").abbreviation) == "巴克禮台漢本"
              && (try? BibleFile.table(barclay.replacingOccurrences(of: "第1句", with: "貯(tóe)"), fileName: "x").abbreviation) == "巴克禮台漢本（拼音）")

        let hanlo = table().replacingOccurrences(of: "https://example.org/", with: "https://example.org/?version=bklhl&strong=0")
            .replacingOccurrences(of: "第2句。", with: "").replacingOccurrences(of: "第16句。", with: "b").replacingOccurrences(of: "第3句", with: "第 三句， 測試")
            .replacingOccurrences(of: "測試書19\t1\t1\t測試經文。", with: "詩篇\t1\t1\t標題。1) 測試經文。")
        let tidy = try? BibleFile.table(hanlo, fileName: "x")
        check("bible.hanloTidied", tidy?.abbreviation == "巴克禮" && tidy?.books[42].chapters[2][1] == "（本譯本此節沒有單獨的經文）" && tidy?.books[42].chapters[2][15] == "（本譯本此節沒有單獨的經文）" && tidy?.books[42].chapters[2][2] == "第三句， 測試。"
              && tidy?.books[18].chapters[0][0] == "標題。 測試經文。")
        check("bible.hanloStages", (try? BibleFile.table(hanlo.replacingOccurrences(of: "測試", with: "chhì"), fileName: "x").abbreviation) == "巴克禮漢羅"
              && (try? BibleFile.table(hanlo.replacingOccurrences(of: "第1", with: "tē1").replacingOccurrences(of: "第4", with: "tē4").replacingOccurrences(of: "第5", with: "tē5")
                                       .replacingOccurrences(of: "第6", with: "tē6").replacingOccurrences(of: "第7", with: "tē7"), fileName: "x").abbreviation) == "巴克禮漢字初稿")

        try! Data(table(skipping: 5).utf8).write(to: file)
        check("bible.refusesMissingVerse", (try? BibleLibrary.importFile(file)) == nil)
        try! Data("nothing here".utf8).write(to: file)
        check("bible.refusesOtherFiles", (try? BibleLibrary.importFile(file)) == nil && BibleLibrary.named("Fixture Bible") != nil)
        try? fm.removeItem(at: kept)

        // CUESCREENS_BIBLEFILE=<file>[:<file>...] also imports real translations, and leaves them in the test library.
        for (n, path) in (ProcessInfo.processInfo.environment["CUESCREENS_BIBLEFILE"] ?? "").split(separator: ":").enumerated() {
            let real = try? BibleLibrary.importFile(URL(fileURLWithPath: String(path)))
            check("bible.realFile\(n + 1)", real != nil && real.flatMap { BibleLibrary.named($0.abbreviation) }?.books.map(\.chapters) == real?.books.map(\.chapters))
            check("bible.realFileMenus\(n + 1)", real.map(menusRoundTrip) == true)
        }
    }
}
#endif
