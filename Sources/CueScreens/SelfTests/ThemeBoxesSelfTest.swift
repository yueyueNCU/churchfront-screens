// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// Named text boxes in themes: which box each text goes in, and what a screen shows. Runs as part of the main suite
/// (BugfixSelfTest). The words are made up.
@MainActor
enum ThemeBoxesSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        let top = Box(x: 100, y: 50, w: 1700, h: 500), low = Box(x: 100, y: 600, w: 1700, h: 300), foot = Box(x: 100, y: 950, w: 1700, h: 90)
        let full = Box(x: 100, y: 50, w: 1700, h: 850)
        var small = TextStyle(); small.size = 40
        var room = Theme(name: "Room", textBox: top)
        room.boxName = "中文"; room.soloBox = full
        room.boxes = [ThemeBox(name: "English", text: small, box: low), ThemeBox(name: "出處", isLanguage: false, text: small, box: foot)]
        let plain = Theme(name: "Stream", textBox: low)
        var talk = Theme(name: "Talk", textBox: low)
        talk.boxName = "重點"; talk.boxIsLanguage = false
        talk.boxes = [ThemeBox(name: "標題", isLanguage: false, text: small, box: top)]
        var taiwanese = Theme(name: "Other"); taiwanese.boxName = "台語"
        let all = [room, plain, talk, taiwanese]

        func slide(_ texts: (String, String)...) -> Slide {
            Slide(elements: texts.map { var e = SlideElement(text: $0.1); e.name = $0.0; return e })
        }
        /// "words@y" for each text shown, in order, and what was left out.
        func show(_ s: Slide, _ t: Theme, own: Theme? = nil) -> String {
            let r = s.laidOut(in: t, replacing: own != nil) { TextBoxNames(own: own ?? t, others: all) }
            func y(_ e: SlideElement) -> Int { Int(e.box == .safe ? t.textBox.y : e.box.y) }
            return r.slide.elements.map { "\($0.text.replacingOccurrences(of: "\n", with: "/"))@\(y($0))" }.joined(separator: " ")
                + (r.hidden.isEmpty ? "" : " -" + r.hidden.joined(separator: ","))
        }
        let both = slide(("中文", "甲"), ("English", "a")), english = slide(("English", "a"))
        let three = slide(("台語", "乙"), ("English", "a"))

        // The room: each language in its own box; a language alone moves up to the main one, which then has all the room.
        check("boxes.both", show(both, room) == "甲@50 a@600")
        check("boxes.style", both.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide.elements.map { $0.textStyle(room.text).size } == [88, 40])
        check("boxes.solo", both.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide.elements[0].box == top
              && english.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide.elements[0].box == full)
        check("boxes.englishAlone", show(english, room) == "a@50")
        check("boxes.otherLanguageTakesMain", show(three, room) == "乙@50 a@600")
        check("boxes.referenceStaysPut", show(slide(("English", "a"), ("出處", "r")), room) == "a@50 r@950")

        // The stream, with one box: one language, whichever there is, and everything that isn't a language.
        check("boxes.stream.both", show(both, plain, own: room) == "甲@600 -English")
        check("boxes.stream.asInTheRoom", show(three, plain, own: room) == "乙@600 -English")
        check("boxes.stream.english", show(english, plain, own: room) == "a@600")
        check("boxes.stream.reference", show(slide(("中文", "甲"), ("English", "a"), ("出處", "r")), plain, own: room) == "甲/r@600 -English")
        check("boxes.stream.talk", show(slide(("標題", "t"), ("重點", "p")), plain, own: talk) == "t/p@600")
        var strict = plain; strict.hidesUnmatched = true
        check("boxes.stream.hides", show(slide(("中文", "甲"), ("出處", "r")), strict, own: room) == "甲@600 -出處")
        var ordered = plain; ordered.languageOrder = ["English"]
        check("boxes.stream.order", show(both, ordered, own: room) == "a@600 -中文" && show(slide(("中文", "甲")), ordered, own: room) == "甲@600")
        var englishOnly = plain; englishOnly.boxName = "English"
        check("boxes.stream.englishTheme", show(both, englishOnly, own: room) == "a@600 -中文")

        // A main box for only its own text: nothing stands in for it or joins it, and it can be empty.
        var only = plain; only.boxName = "中文"; only.onlyNamed = true
        check("boxes.only.stream", show(both, only, own: room) == "甲@600 -English" && show(english, only, own: room) == " -English"
              && show(slide(("中文", "甲"), ("出處", "r")), only, own: room) == "甲@600 -出處" && show(slide(("標題", "t"), ("重點", "p")), only, own: talk) == " -標題,重點")
        var onlyRoom = room; onlyRoom.onlyNamed = true
        check("boxes.only.room", show(both, onlyRoom) == "甲@50 a@600" && show(english, onlyRoom) == "a@600" && show(three, onlyRoom) == "a@600 -台語")
        check("boxes.only.unnamed", show(slide(("", "甲")), only, own: plain) == "甲@600" && show(slide(("", "甲")), only, own: room) == "甲@600" && show(slide(("", "甲")), only) == "甲@600"
              && show(slide(("", "a")), only, own: { var t = plain; t.boxName = "English"; return t }()) == " -English")
        // Without a name there is nothing to keep to.
        var nameless = plain; nameless.onlyNamed = true
        check("boxes.only.needsName", show(english, nameless, own: room) == "a@600")

        // Text with no name is the main text of its own theme, so songs made before names need no work.
        check("boxes.unnamed", show(slide(("", "甲"), ("English", "a")), room) == "甲@50 a@600"
              && show(slide(("", "甲"), ("English", "a")), plain, own: room) == "甲@600 -English"
              && show(slide(("", "甲"), ("English", "a")), englishOnly, own: room) == "a@600 -中文")
        // A name no theme has is only a label.
        check("boxes.unknownName", show(slide(("Bubble", "甲")), room) == "甲@50")
        check("boxes.sameName", TextBoxNames.key(" 臺語 ") == TextBoxNames.key("台語") && TextBoxNames.key("ＥＮＧＬＩＳＨ") == TextBoxNames.key("English"))
        check("boxes.neverBlank", all.allSatisfy { t in all.allSatisfy { own in [both, english, three].allSatisfy { !show($0, t, own: own).hasPrefix(" -") } } })

        // Themes and slides from before are drawn as they were.
        let old = Slide(elements: [SlideElement(text: "甲"), SlideElement(text: "乙", box: foot), SlideElement(kind: .shape, box: top)])
        let r = old.laidOut(in: plain) { TextBoxNames(own: plain, others: all) }
        check("boxes.old.same", r.slide == old && r.hidden.isEmpty)
        check("boxes.old.stream", old.laidOut(in: plain, replacing: true) { TextBoxNames(own: plain, others: all) }.slide.plainText == old.flattened.plainText)

        // Placed by hand it stays, in its box's style; pictures stay too, but not on a screen with a theme over it.
        var placed = both; placed.elements[1].box = foot; placed.elements.append(SlideElement(kind: .shape, box: full))
        let kept = placed.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide
        check("boxes.placed", kept.elements.map(\.box) == [top, foot, full] && kept.elements[1].textStyle(room.text).size == 40)
        check("boxes.twice", kept.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide == kept
              && { let once = english.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide
                   return once.laidOut(in: room) { TextBoxNames(own: room, others: all) }.slide == once }())
        check("boxes.wordsOnly", placed.laidOut(in: plain, replacing: true) { TextBoxNames(own: room, others: all) }.slide.elements.allSatisfy { $0.kind == .text })
        check("boxes.facing", room.facing(both.elements[1]).text.size == 40 && room.facing(both.elements[0]) == room)

        // Stored and read back; a theme from before has none, and a box that can't be read costs only itself.
        let e = JSONEncoder(), d = JSONDecoder()
        check("boxes.stored", (try? d.decode(Theme.self, from: e.encode(room))) == room)
        let bare = try? d.decode(Theme.self, from: Data(#"{"name": "Old", "boxes": [{"box": 3}, {"name": "B"}]}"#.utf8))
        check("boxes.lenient", bare?.boxes.map(\.name) == ["B"] && bare?.boxName == "" && bare?.soloBox == nil && bare?.hidesUnmatched == false)

        // In the library: a look's screen, a rename everywhere, and a build for the whole song.
        let store = Store.shared, before = store.show
        store.editShow { $0.themes += [room, plain] }
        var song = Presentation(name: "Boxes Test", kind: .song, groups: [SlideGroup(name: "Verse 1", color: .white, slides: [both])])
        song.themeID = room.id
        store.update(song)
        let stream = ScreenLook(themeID: plain.id)
        check("boxes.look", store.shown(both, of: song, look: stream)?.slide.plainText == "甲" && store.shown(both, of: song, look: ScreenLook())?.slide.elements.count == 2
              && store.shown(Slide(elements: []), of: song, look: stream) == nil)
        check("boxes.uses", store.usesOfBoxName("English", besides: room.id) == (1, 0, 0) && store.unusedBoxNames(in: plain).contains("English"))
        var onlyChinese = plain; onlyChinese.id = UUID(); onlyChinese.boxName = "中文"; onlyChinese.onlyNamed = true
        store.editShow { $0.themes.append(onlyChinese) }
        check("boxes.only.look", store.shown(english, of: song, look: ScreenLook(themeID: onlyChinese.id)) == nil
              && store.arranged(english, of: song, look: ScreenLook(themeID: onlyChinese.id)).hidden == ["English"])
        store.renameTextBox("English", to: "英文")
        let renamed = store.presentation(song.id)
        check("boxes.rename", store.theme(room.id)?.boxes[0].name == "英文" && renamed?.groups[0].slides[0].elements[1].name == "英文"
              && renamed.map { store.shown($0.groups[0].slides[0], of: $0, look: ScreenLook())?.slide.elements.count == 2 } == true)
        song.build = .own(TextAnimation(unit: .word, effect: .rise))
        check("boxes.build", store.theme(for: song).boxes.allSatisfy { $0.text.animation == TextAnimation(unit: .word, effect: .rise) })
        store.delete(song.id)
        store.editShow { $0.themes = before.themes }
    }
}
#endif
