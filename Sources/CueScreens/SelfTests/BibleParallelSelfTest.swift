// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// A passage in two translations on the same slides. Runs as part of the main suite (BugfixSelfTest). The text is made up.
@MainActor
enum BibleParallelSelfTest {
    /// A Bible whose first book has one chapter, of these verses.
    private static func bible(_ abbreviation: String, _ book: String, _ verses: [String]) -> Bible {
        Bible(translation: abbreviation, abbreviation: abbreviation,
              books: (0..<66).map { .init(name: $0 == 0 ? book : "\(book) \($0)", chapters: [$0 == 0 ? verses : ["x"]]) })
    }

    static func run(_ check: (String, Bool) -> Void) {
        let zh = (1...8).map { "第\($0)節的測試經文。" }, en = (1...8).map { "Made up words of verse \($0)." }
        let a = bible("測試本", "創世記", zh), b = bible("TST", "Genesis", en)
        func passage(_ t: Bible, _ from: Int, _ to: Int) -> Bible.Passage {
            let v = (from...to).map { Bible.Verse(book: 0, chapter: 1, verse: $0, text: t.books[0].chapters[0][$0 - 1]) }
            return .init(reference: t.reference(t.books[0].name, v), verses: v)
        }
        /// The verse numbers in a text.
        func numbers(_ s: String) -> [Int] { s.split { !$0.isNumber }.compactMap { Int($0) } }

        let all = a.slides(for: passage(a, 1, 8), with: b, maxChars: 120)
        check("parallel.sameVerses", all.count > 1 && all.allSatisfy { !$0.first.isEmpty && numbers($0.first) == numbers($0.second) } && all.flatMap { numbers($0.first) } == Array(1...8))
        check("parallel.reference", all.first?.label.hasPrefix("創世記 1:1") == true)
        check("parallel.numbers", a.slides(for: passage(a, 2, 3), with: b, verseNumbers: true) == [ParallelSlide(first: "2 第2節的測試經文。 3 第3節的測試經文。", second: "2 Made up words of verse 2. 3 Made up words of verse 3.", label: "創世記 1:2–3")])

        // The longer translation decides: a long verse is cut into as many parts in both, in order, with nothing lost.
        var long = en; long[2] = (1...12).map { "Sentence \($0) of a very long verse." }.joined(separator: " ")
        let cut = a.slides(for: passage(a, 1, 8), with: bible("LNG", "Genesis", long), maxChars: 220).filter { $0.label == "創世記 1:3" }
        check("parallel.longVerse", cut.count > 1 && cut.map(\.second).joined(separator: " ") == long[2] && cut.map(\.first).joined() == zh[2] && cut.allSatisfy { !$0.second.isEmpty && !$0.first.isEmpty })
        check("parallel.partsAtSentences", Bible.parts("一二三四。五六七八。", 2) == ["一二三四。", "五六七八。"] && Bible.parts("「一二三。」四五六。", 2) == ["「一二三。」", "四五六。"]
              && Bible.parts("one two, three four", 2) == ["one two,", "three four"] && Bible.parts("", 3) == ["", "", ""] && Bible.parts("甲", 3).joined() == "甲" && Bible.parts("甲", 3).count == 3)

        // Verses one translation runs together stay on one slide, whichever it is, and a missing one leaves its side empty.
        var merged = zh; merged[3] = "（併入上節）"
        let m = bible("合併本", "創世記", merged)
        for (n, s) in [m.slides(for: passage(m, 3, 5), with: b, maxChars: 90), b.slides(for: passage(b, 3, 5), with: m, maxChars: 90)].enumerated() {
            let texts = n == 0 ? s : s.map { ParallelSlide(first: $0.second, second: $0.first, label: $0.label) }
            check("parallel.merged\(n + 1)", texts.map { numbers($0.first) } == [[3], [5]] && texts.map { numbers($0.second) } == [[3, 4], [5]] && !texts.contains { $0.first.contains("併入") })
        }
        let short = bible("SHT", "Genesis", Array(en.prefix(6)))
        let missing = a.slides(for: passage(a, 6, 8), with: short, maxChars: 40)
        check("parallel.missing", missing.count == 3 && missing.map { numbers($0.second) } == [[6], [], []] && missing.map { numbers($0.first) } == [[6], [7], [8]])
        check("parallel.onlyNotes", m.slides(for: passage(m, 4, 4), with: bible("N", "Genesis", merged)).map(\.first) == ["（併入上節）"])

        // Slides in named text boxes, in a theme that has both.
        let store = Store.shared, before = store.show
        let themeKey = UserDefaults.standard.string(forKey: "bibleTheme")
        store.editShow { s in for i in s.themes.indices { s.themes[i].boxName = ""; s.themes[i].boxes = [] } }
        let fresh = BibleTools.boxes(a, b)
        check("parallel.boxes.new", fresh.first == "中文" && fresh.second == "English" && BibleTools.theme(for: fresh) == nil)
        let none = BibleTools.make([passage(a, 1, 1)], in: a, with: b)
        check("parallel.noTheme", none.themeID == nil && none.groups[0].slides[0].plainText.contains(zh[0]) && none.groups[0].slides[0].plainText.contains(en[0]))
        let made = BibleTools.makeTheme(for: fresh)
        check("parallel.makesTheme", BibleTools.theme(for: fresh)?.id == made.id && made.boxes.count == 2 && made.boxes[1].isLanguage == false
              && made.boxes[0].box.x > made.textBox.x + made.textBox.w && made.boxes[1].box.y >= made.textBox.y + made.textBox.h)
        let p = BibleTools.make([passage(a, 1, 1)], in: a, with: b)
        check("parallel.slides", p.themeID == made.id && p.kind == .scripture && p.name == "創世記 1:1 (測試本, TST)"
              && p.groups[0].slides[0].elements.map(\.text) == [zh[0], en[0], "創世記 1:1"] && p.groups[0].slides[0].elements.map(\.name) == [fresh.first, fresh.second, fresh.reference])
        let shown = store.shown(p.groups[0].slides[0], of: p, look: ScreenLook())
        check("parallel.shown", shown?.slide.elements.count == 3 && shown?.hidden.isEmpty == true)
        let plain = Theme(name: "Stream Test"); store.editShow { $0.themes.append(plain) }
        check("parallel.stream", store.shown(p.groups[0].slides[0], of: p, look: ScreenLook(themeID: plain.id))?.slide.plainText == zh[0] + "\n創世記 1:1")

        // Taiwanese has its own box, two in one language get two, and what was picked is kept, through a rename too.
        check("parallel.boxes.taiwanese", BibleTools.boxes(bible("巴克禮", "創世記", zh), b).first == "台語")
        let two = BibleTools.boxes(a, m)
        check("parallel.boxes.apart", two.first == "中文" && TextBoxNames.key(two.second) != TextBoxNames.key(two.first))
        store.editShow { $0.bibleBoxes["TST"] = "English" }
        store.renameTextBox("English", to: "英語")
        check("parallel.boxes.renamed", store.show.bibleBoxes["TST"] == "英語" && BibleTools.boxes(a, b).second == "英語")
        check("parallel.boxes.stored", (try? JSONDecoder().decode(ShowConfig.self, from: JSONEncoder().encode(store.show)))?.bibleBoxes == store.show.bibleBoxes)

        // One translation is as it was.
        let one = BibleTools.make([passage(a, 1, 2)], in: a, with: nil), old = a.presentation([passage(a, 1, 2)])
        check("parallel.oneAsBefore", one.name == old.name && one.themeID == nil && one.groups[0].slides.map(\.plainText) == old.groups[0].slides.map(\.plainText)
              && BibleTools.make([passage(a, 1, 2)], in: a, with: a).name == old.name)
        store.editShow { $0.themes = before.themes; $0.bibleBoxes = before.bibleBoxes; $0.lowerThirds = before.lowerThirds; $0.stageLayouts = before.stageLayouts }
        UserDefaults.standard.set(themeKey, forKey: "bibleTheme")
    }
}
#endif
