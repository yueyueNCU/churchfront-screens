// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// Which of a slide's texts lower thirds and stage items show. Runs as part of the main suite (BugfixSelfTest).
/// The words are made up.
@MainActor
enum WordsPickSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        var room = Theme(name: "Room"); room.boxName = "中文"
        room.boxes = [ThemeBox(name: "English"), ThemeBox(name: "出處", isLanguage: false)]
        var talk = Theme(name: "Talk"); talk.boxName = "重點"; talk.boxIsLanguage = false
        talk.boxes = [ThemeBox(name: "標題", isLanguage: false)]
        var taiwanese = Theme(name: "Other"); taiwanese.boxName = "台語"
        let plain = Theme(name: "Plain"), all = [room, talk, taiwanese, plain]
        func slide(_ texts: (String, String)...) -> Slide {
            Slide(elements: texts.map { var e = SlideElement(text: $0.1); e.name = $0.0; return e })
        }
        func names(_ own: Theme) -> TextBoxNames { TextBoxNames(own: own, others: all) }
        let both = slide(("中文", "甲\n乙"), ("English", "a\nb")), english = slide(("English", "a")), chinese = slide(("中文", "甲"))
        let three = slide(("台語", "丙"), ("English", "a")), verse = slide(("中文", "甲"), ("English", "a"), ("出處", "r"))
        let sermon = slide(("標題", "t"), ("重點", "p"))

        // Lower thirds: "first|second", and what is left out.
        func bar(_ s: Slide, _ first: String?, _ second: String? = nil, split: LowerThird.Split = .none, own: Theme? = nil) -> String {
            var d = LowerThird(name: "Bar"); d.textBox = first; d.secondBox = second; d.split = split
            let l = d.lines(of: s) { names(own ?? room) }
            return "\(l.first)|\(l.second)".replacingOccurrences(of: "\n", with: "/") + (l.hidden.isEmpty ? "" : " -" + l.hidden.joined(separator: ","))
        }
        check("words.bar.asBefore", bar(both, nil, split: .firstLine) == "甲|乙/a/b" && bar(both, nil, "English") == "甲/乙/a/b|")
        check("words.bar.one", bar(both, "中文") == "甲/乙| -English" && bar(both, "English") == "a/b| -中文" && bar(both, "") == "甲/乙| -English")
        check("words.bar.split", bar(both, "中文", split: .firstLine) == "甲|乙 -English")
        check("words.bar.two", bar(both, "中文", "English", split: .firstLine) == "甲/乙|a/b" && bar(both, "", "English") == "甲/乙|a/b")
        // A slide without the language shows the one it has, once.
        check("words.bar.standIn", bar(english, "中文") == "a|" && bar(english, "中文", "English") == "a|" && bar(english, "", "English") == "a|"
              && bar(chinese, "中文", "English") == "甲|" && bar(chinese, "English") == "甲|")
        check("words.bar.taiwanese", bar(three, "中文", "English") == "丙|a" && bar(three, "中文") == "丙| -English" && bar(three, "") == "丙| -English")
        check("words.bar.reference", bar(verse, "") == "甲/r| -English" && bar(verse, "中文") == "甲| -English,出處" && bar(verse, "中文", "出處") == "甲|r -English"
              && bar(verse, "", "出處") == "甲|r -English")
        check("words.bar.sermon", bar(sermon, "中文", own: talk) == "t/p|" && bar(sermon, "標題", own: talk) == "t| -重點" && bar(sermon, "標題", "重點", own: talk) == "t|p"
              && bar(sermon, "", "重點", own: talk) == "t|p")
        // Never an empty bar, whatever was picked: a title, or a box that is gone.
        check("words.bar.neverBlank", bar(both, "標題") == "甲/乙| -English" && bar(english, "Gone") == "a|" && bar(english, "Gone", "English") == "a|")
        check("words.bar.unnamed", bar(slide(("", "甲"), ("English", "a")), "", own: plain) == "甲| -English" && bar(slide(("", "甲")), "English") == "甲|"
              && bar(slide(("", "甲"), ("English", "a")), "中文", "English") == "甲|a")

        // Stage: each item's words, "." where it has none.
        func stage(_ s: Slide, _ items: [(String?, Double)], own: Theme? = nil) -> String {
            let list = items.map { i in var it = StageItem(kind: .currentText, box: .safe, size: i.1); it.textBox = i.0; return it }
            return list.map { i in
                let t = i.words(of: s, among: list + [StageItem(kind: .nextText, box: .safe, size: 300)]) { names(own ?? room) }.text
                return t.isEmpty ? "." : t.replacingOccurrences(of: "\n", with: "/")
            }.joined(separator: " ")
        }
        check("words.stage.asBefore", stage(both, [(nil, 60)]) == "甲/乙/a/b")
        check("words.stage.two", stage(both, [("中文", 72), ("English", 40)]) == "甲/乙 a/b" && stage(both, [("English", 40), ("中文", 72)]) == "a/b 甲/乙")
        // The large one takes the words; the small one doesn't repeat them, whichever comes first.
        check("words.stage.standIn", stage(english, [("中文", 72), ("English", 40)]) == "a ." && stage(english, [("English", 40), ("中文", 72)]) == ". a"
              && stage(chinese, [("中文", 72), ("English", 40)]) == "甲 ." && stage(three, [("中文", 72), ("English", 40)]) == "丙 a")
        check("words.stage.one", stage(chinese, [("English", 40)]) == "甲" && stage(both, [("English", 40)]) == "a/b")
        // A title's place stays empty on a song; a second item with the same pick shows the same.
        check("words.stage.title", stage(both, [("標題", 90), ("中文", 60)]) == ". 甲/乙" && stage(sermon, [("標題", 90), ("重點", 60)], own: talk) == "t p")
        check("words.stage.same", stage(english, [("中文", 72), ("中文", 40)]) == "a a")

        // Only text with its name: nothing stands in, and a slide without it has no bar.
        func strict(_ s: Slide, _ first: String?, _ second: String? = nil) -> String {
            var d = LowerThird(name: "Bar"); d.textBox = first; d.secondBox = second; d.split = .none; d.onlyNamed = true
            let l = d.lines(of: s) { names(room) }
            return "\(l.first)|\(l.second)".replacingOccurrences(of: "\n", with: "/") + (l.hidden.isEmpty ? "" : " -" + l.hidden.joined(separator: ","))
        }
        check("words.only.bar", strict(both, "中文") == "甲/乙| -English" && strict(english, "中文") == "| -English" && strict(english, "中文", "English") == "|a"
              && strict(verse, "中文") == "甲| -English,出處" && strict(slide(("", "甲")), "中文") == "甲|")
        // The main text and all of it have no name to keep to.
        check("words.only.barNoName", strict(english, "") == "a|" && strict(both, nil) == "甲/乙/a/b|")
        var bare = LowerThird(name: "Bar"); bare.textBox = "中文"; bare.onlyNamed = true
        var other = Presentation(name: "Words Test", kind: .song); other.themeID = UUID()
        check("words.only.noBar", Store.shared.shown(Slide(elements: []), of: other, in: bare, start: nil) == nil)
        func strictStage(_ s: Slide, _ items: [(String, Double, Bool)]) -> String {
            let list = items.map { i in var it = StageItem(kind: .currentText, box: .safe, size: i.1); it.textBox = i.0; it.onlyNamed = i.2; return it }
            return list.map { let t = $0.words(of: s, among: list) { names(room) }.text; return t.isEmpty ? "." : t.replacingOccurrences(of: "\n", with: "/") }.joined(separator: " ")
        }
        check("words.only.stage", strictStage(english, [("中文", 72, true)]) == "." && strictStage(both, [("中文", 72, true)]) == "甲/乙"
              && strictStage(english, [("中文", 72, true), ("English", 40, true)]) == ". a" && strictStage(english, [("中文", 72, true), ("English", 40, false)]) == ". a")
        // One that keeps to its name isn't emptied for a larger one, which then doesn't repeat it.
        check("words.only.stageKeepsItsOwn", strictStage(english, [("中文", 72, false), ("English", 40, true)]) == ". a"
              && strictStage(three, [("中文", 72, false), ("English", 40, true)]) == "丙 a")

        // Chords are written over the main text, so only an item that shows it has them.
        func chords(_ s: Slide, _ pick: String?) -> Bool {
            var it = StageItem(kind: .currentText, box: .safe); it.textBox = pick
            return it.words(of: s, among: [it]) { names(room) }.chords
        }
        check("words.stage.chords", chords(both, nil) && chords(both, "") && chords(both, "中文") && !chords(both, "English") && chords(english, "中文"))

        // Stored and read back, and a design or layout from before shows everything.
        let e = JSONEncoder(), d = JSONDecoder()
        var lt = LowerThird(name: "Bar"); lt.textBox = "中文"; lt.secondBox = "English"; lt.onlyNamed = true
        var item = StageItem(kind: .nextText, box: .safe); item.textBox = ""; item.onlyNamed = true
        check("words.stored", (try? d.decode(LowerThird.self, from: e.encode(lt))) == lt && (try? d.decode(StageItem.self, from: e.encode(item))) == item)
        check("words.old", (try? d.decode(LowerThird.self, from: Data(#"{"name": "Old"}"#.utf8))).map { $0.textBox == nil && !$0.onlyNamed } == true
              && (try? d.decode(StageItem.self, from: Data(#"{"kind": "currentText"}"#.utf8)))?.textBox == nil)

        // In the library: what a screen is given, and a rename that reaches both.
        let store = Store.shared, before = store.show
        var layout = StageLayout(name: "Words Test"); item.textBox = "English"; layout.items = [item]
        store.editShow { $0.themes.append(room); $0.lowerThirds.append(lt); $0.stageLayouts.append(layout) }
        var song = Presentation(name: "Words Test", kind: .song); song.themeID = room.id
        let shown = store.shown(both, of: song, in: lt, start: nil)
        check("words.shown", shown?.lines == ["甲\n乙", "a\nb"] && shown?.lowerThird == lt)
        store.renameTextBox("English", to: "英文")
        check("words.rename", store.show.lowerThirds.last?.secondBox == "英文" && store.show.lowerThirds.last?.textBox == "中文"
              && store.show.stageLayouts.last?.items[0].textBox == "英文")
        store.editShow { $0.themes = before.themes; $0.lowerThirds = before.lowerThirds; $0.stageLayouts = before.stageLayouts }
    }
}
#endif
