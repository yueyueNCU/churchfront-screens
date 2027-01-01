// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// Words that fill themselves in: on slides, in a theme's text boxes, and on every screen. Runs as part of the main suite
/// (BugfixSelfTest).
@MainActor
enum SlideFactsSelfTest {
    private static let top = Box(x: 100, y: 20, w: 1700, h: 120), low = Box(x: 100, y: 300, w: 1700, h: 600)

    static func run(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared, before = store.show
        let wasSlide = live.slide, wasShown = live.slideShownAt
        var t = Theme(name: "Facts Test", textBox: low)
        t.boxName = "Words"
        t.boxes = [ThemeBox(name: "Name", isLanguage: false, box: top, autoText: "{title}"),
                   ThemeBox(name: "Count", isLanguage: false, box: top, autoText: "( {slide} / {slides} )")]
        var p = Presentation(name: "First Song", kind: .song, groups: [
            SlideGroup(name: "Verse", color: .white, slides: [.text("la la"), .text("{TITLE} in {playlist}, {header}"), Slide(), .text("")]),
        ])
        p.themeID = t.id
        var own = SlideElement(text: "By hand"); own.name = "Name"
        p.groups[0].slides[3].elements = [SlideElement(text: "na na"), own]
        let list = Playlist(name: "Sunday", items: [PlaylistItem(kind: .presentation(p.id)), PlaylistItem(kind: .header("Worship")),
                                                    PlaylistItem(kind: .placeholder("Prayer")), PlaylistItem(kind: .presentation(p.id))])
        store.editShow { $0.themes.append(t); $0.playlists.append(list) }
        store.update(p)
        defer {
            live.slide = wasSlide; live.slideShownAt = wasShown
            store.delete(p.id)
            store.editShow { $0.themes = before.themes; $0.playlists = before.playlists }
        }

        // Filling.
        let f = SlideFacts(title: "A {slide} B", slide: 3, slides: 9, playlist: "P", header: "H")
        check("facts.fill", f.fill("{title}|{Slide}/{slides}|{playlist}|{header}|{time}|{Name}") == "A {slide} B|3/9|P|H|{time}|{Name}")
        check("facts.removed", SlideFacts.removed(from: "{title}\nla la {time}") == "\nla la {time}")
        var e = SlideElement(text: "No. {slide}!")
        var bold = TextSpan(text: "{slide}"); bold.underline = true
        e.spans = [TextSpan(text: "No. "), bold, TextSpan(text: "!")]
        let filled = f.fill(Slide(elements: [e])).elements[0]
        check("facts.spans", filled.text == "No. 3!" && filled.spans?.map(\.text) == ["No. ", "3", "!"] && filled.spans?[1].underline == true)
        var split = bold; split.text = "No. {sl"
        e.spans = [split, TextSpan(text: "ide}!")]
        let plain = f.fill(Slide(elements: [e])).elements[0]
        check("facts.spans.split", plain.text == "No. 3!" && plain.spans == nil)

        // The live slide, by where it is shown from.
        func cue(_ i: Int, item: Int?) -> Live.Cue { Live.Cue(presentationID: p.id, index: i, playlistID: item == nil ? nil : list.id, itemIndex: item) }
        func words(_ c: Live.Cue) -> String { live.playSlide(c)?.slide.plainText ?? "" }
        check("facts.live", words(cue(1, item: 3)) == "First Song in Sunday, Worship")
        check("facts.live.aboveHeader", words(cue(1, item: 0)) == "First Song in Sunday, ")
        check("facts.live.noPlaylist", words(cue(1, item: nil)) == "First Song in , ")

        // What a screen draws, as both ways of drawing see it.
        func drawn(_ c: Live.Cue) -> [String] {
            guard let s = live.playSlide(c)?.slide else { return [] }
            let once = store.laidOut(s, in: store.theme(for: p, slide: s))
            return store.laidOut(once, in: store.theme(for: p, slide: s)).elements.map(\.text)
        }
        check("facts.box", drawn(cue(0, item: 3)) == ["la la", "First Song", "( 1 / 4 )"])
        check("facts.box.place", store.laidOut(live.playSlide(cue(0, item: 3))!.slide, in: t).elements[1].box == top)
        check("facts.box.blankStaysBlank", drawn(cue(2, item: 3)).isEmpty)
        check("facts.box.ownWordsFirst", drawn(cue(3, item: 3)) == ["na na", "By hand", "( 4 / 4 )"])
        check("facts.box.notInTheLibrary", store.laidOut(p.groups[0].slides[0], in: t).elements.map(\.text) == ["la la"])

        // A screen with a theme of its own fills that theme's boxes, and one without the box shows only the words.
        var other = t
        other.id = UUID(); other.name = "Facts Stream"; other.boxes = [ThemeBox(name: "Elsewhere", isLanguage: false, box: top, autoText: "{title}")]
        store.editShow { $0.themes.append(other) }
        var look = store.currentLook.screens.values.first ?? ScreenLook()
        look.themeID = other.id
        let onStream = live.playSlide(cue(0, item: 3)).flatMap { store.shown($0.slide, of: p, look: look) }
        check("facts.otherTheme", onStream?.slide.elements.map(\.text) == ["la la", "First Song"])

        // A new name shows at once, and the slide keeps its braces.
        p.name = "Renamed"; store.update(p)
        check("facts.renamed", drawn(cue(0, item: 3)).contains("Renamed") && store.presentation(p.id)?.groups[0].slides[1].plainText == "{TITLE} in {playlist}, {header}")
        check("facts.remotes", store.filledOrder(p)[1].slide.plainText == "Renamed in , " && p.groups[0].slides[1].spokenText == " in , ")

        // The next slide's text by its box's name, over the end of a song too, and only one slide ahead.
        func box(_ name: String, _ text: String) -> SlideElement { var e = SlideElement(text: text); e.name = name; return e }
        var q = Presentation(name: "Second Song", kind: .song, groups: [SlideGroup(name: "Verse", color: .white, slides: [
            Slide(elements: [box("words", "one"), box("Name", "Own name"), SlideElement(text: "[{NEXT}|{next:Name}|{next: ＮＡＭＥ }|{next:Nothing}]")]),
            Slide(elements: [box("Words", "two"), SlideElement(text: "[{next:Words}]"), SlideElement(text: "{next:Name}")]),
            .text("three {next}"),
        ])])
        q.themeID = t.id
        q.groups[0].slides[1].enabled = true
        store.update(q)
        defer { store.delete(q.id) }
        store.editShow { s in if let i = s.playlists.firstIndex(where: { $0.id == list.id }) { s.playlists[i].items = [PlaylistItem(kind: .presentation(q.id)), PlaylistItem(kind: .presentation(p.id))] } }
        func texts(_ i: Int) -> [String] {
            live.playSlide(Live.Cue(presentationID: q.id, index: i, playlistID: list.id, itemIndex: 0))?.slide.elements.map(\.text) ?? []
        }
        check("next.boxes", texts(0).last == "[two\n[]|Second Song|Second Song|]")
        check("next.chain", texts(1).dropFirst() == ["[three ]", "Second Song"])
        check("next.acrossItems", texts(2) == ["three la la"])
        var tongue = t
        tongue.id = UUID(); tongue.name = "Facts Tongue"; tongue.boxName = "Tongue Test"; tongue.boxes = []
        store.editShow { $0.themes.append(tongue) }
        var lacking = q
        lacking.groups[0].slides[1].elements = [box("Tongue Test", "two")]; store.update(lacking)
        check("next.languageStandsIn", texts(0).last?.hasPrefix("[two|") == true)
        store.update(q)
        check("next.end", live.playSlide(Live.Cue(presentationID: q.id, index: 2))?.slide.plainText == "three ")
        q.groups[0].slides[1].enabled = false; store.update(q)
        check("next.skipsDisabled", texts(0).last?.hasPrefix("[three |") == true)
        var ahead = t
        ahead.boxes = [ThemeBox(name: "Coming", isLanguage: false, box: top, autoText: "Next: {next:Words}")]
        store.editShow { s in if let i = s.themes.firstIndex(where: { $0.id == t.id }) { s.themes[i] = ahead } }
        check("next.themeBox", drawn(Live.Cue(presentationID: q.id, index: 2, playlistID: list.id, itemIndex: 0)) == ["three la la", "Next: la la"])
        check("next.renamed", "{next:words} {NEXT:Name}".renamingNext("Words", to: "歌詞") == "{next:歌詞} {NEXT:Name}")
        store.renameTextBox("Words", to: "Lyrics Test")
        check("next.renamedEverywhere", store.theme(t.id)?.boxes[0].autoText == "Next: {next:Lyrics Test}"
              && store.presentation(q.id)?.groups[0].slides[1].elements[1].text == "[{next:Lyrics Test}]")
        check("next.preview", SlideFacts.preview("{next:Name}, {video}") == "I once was lost but now am found, 0:00")

        // What is left of a video, filled as it is drawn: nothing without one.
        check("video.token", TextTokens.ticks("{video}") && (live.media?.kind == .video || TextTokens.fill("[{video}]") == "[]")
              && f.fill("{video}") == "{video}" && MessageDef(name: "T", template: "{video} {Name}").tokens == ["Name"])

        // Stored with the theme; what a slide knew while it was shown isn't read back.
        let back = (try? JSONEncoder().encode(t)).flatMap { try? JSONDecoder().decode(Theme.self, from: $0) }
        check("facts.stored", back == t)
        let shown = live.playSlide(cue(0, item: 3))?.slide
        let read = (try? JSONEncoder().encode(shown)).flatMap { try? JSONDecoder().decode(Slide.self, from: $0) }
        check("facts.notStored", shown?.facts != nil && read != nil && read?.facts == nil)
        check("facts.missingTexts", t.missingTexts(on: p.groups[0].slides[0]).isEmpty)
        check("facts.preview", ThemeCanvas.slide(.song, in: t).elements.map(\.text).contains("Amazing Grace"))
    }
}
#endif
