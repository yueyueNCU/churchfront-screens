// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// Themes with more than one layout: which one a slide gets, what is drawn, and that files keep them. Runs as part of
/// the main suite (BugfixSelfTest). The words are made up.
@MainActor
enum ThemeLayoutsSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        let store = Store.shared, before = store.show
        stored(check)
        picks(check)
        screens(check)
        names(check)
        live(check)
        upgrade(check)
        bundles(check)
        managing(check)
        switching(check)
        several(check)
        selecting(check)
        store.editShow { $0.themes = before.themes; $0.typeThemes = before.typeThemes }
    }

    // MARK: Fixtures

    private static let high = Box(x: 100, y: 50, w: 1700, h: 300), low = Box(x: 100, y: 700, w: 1700, h: 300)
    private static let blue = RGBA(r: 0, g: 0, b: 1), green = RGBA(r: 0, g: 1, b: 0), red = RGBA(r: 1, g: 0, b: 0)

    /// A theme with a main layout on blue, a title page on green, and one with two languages on black.
    private static func fixture(_ name: String = "Layouts Test") -> Theme {
        var t = Theme(name: name, textBox: low, background: blue)
        t.layoutName = "Words"; t.text.size = 90; t.boxName = "中文"
        var title = Theme(name: "Title", textBox: high, background: green)
        title.text.size = 140
        var two = Theme(name: "Two", textBox: high, background: .black)
        two.text.size = 70; two.boxName = "中文"
        two.boxes = [ThemeBox(name: "Second Test", text: two.text, box: low)]
        t.layouts = [title, two]
        return t
    }

    private static func song(_ t: Theme?, _ layouts: [UUID?], of presentation: UUID? = nil) -> Presentation {
        var p = Presentation(name: "Layouts Song", kind: .song, groups: [SlideGroup(name: "Verse 1", color: .white, slides: layouts.map {
            var s = Slide.text("la la"); s.layoutID = $0; return s
        })])
        p.themeID = t?.id; p.layoutID = presentation
        return p
    }

    private static func decoded<T: Decodable>(_ t: T.Type, _ json: String) -> T? { try? JSONDecoder().decode(t, from: Data(json.utf8)) }

    /// The names of the layouts a presentation's slides are drawn with.
    private static func used(_ p: Presentation?) -> [String] {
        (p?.groups.flatMap(\.slides) ?? []).map { Store.shared.theme(for: p!, slide: $0).layoutName }
    }

    // MARK: Checks

    private static func stored(_ check: (String, Bool) -> Void) {
        let t = fixture()
        check("layouts.stored", (try? JSONDecoder().decode(Theme.self, from: JSONEncoder().encode(t))) == t)
        let p = song(t, [nil, t.layouts[0].id], of: t.layouts[1].id)
        let back = try? JSONDecoder().decode(Presentation.self, from: JSONEncoder().encode(p))
        check("layouts.stored.picks", back?.layoutID == p.layoutID && back?.groups == p.groups)

        // From before layouts: a theme is its one layout, and nothing picks.
        let old = decoded(Theme.self, #"{"name": "Old", "boxName": "A"}"#)
        let oldSong = decoded(Presentation.self, #"{"name": "Old Song", "groups": [{"name": "Verse", "color": {"r": 1, "g": 1, "b": 1, "a": 1}, "slides": [{"elements": [{"text": "la"}]}]}]}"#)
        check("layouts.old", old?.layouts.isEmpty == true && old?.layoutName == "" && oldSong?.layoutID == nil
              && oldSong?.groups.first?.slides.first.map { $0.layoutID == nil } == true)
        if let old, let oldSong { check("layouts.old.same", old.layout(of: oldSong, slide: oldSong.groups[0].slides[0]) == old) }

        // No layouts inside a layout, no id twice, and one that can't be read costs only itself.
        let own = UUID(), a = UUID()
        let nested = decoded(Theme.self, """
            {"id": "\(own)", "name": "N", "layouts": [
              {"id": "\(a)", "name": "A", "layouts": [{"name": "Inner"}]}, {"id": "\(a)", "name": "B"}, {"id": "\(own)", "name": "C"}, 42]}
            """)
        check("layouts.nested", nested?.layouts.map(\.name) == ["A", "B", "C"] && nested?.layouts.allSatisfy { $0.layouts.isEmpty } == true)
        check("layouts.ids", nested.map { Set([$0.id] + $0.layouts.map(\.id)).count } == 4 && nested?.id == own && nested?.layouts[0].id == a)

        let c = t.copied(as: "Copy")
        check("layouts.copy", Set([t.id, c.id] + t.layouts.map(\.id) + c.layouts.map(\.id)).count == 6
              && c.name == "Copy" && c.layouts.map(\.name) == ["Title", "Two"] && c.layouts[1].boxes == t.layouts[1].boxes)
    }

    private static func picks(_ check: (String, Bool) -> Void) {
        let store = Store.shared, t = fixture(), (title, two) = (t.layouts[0].id, t.layouts[1].id)
        store.editShow { $0.themes.append(t) }
        check("layouts.pick", used(song(t, [nil, title, two])) == ["Words", "Title", "Two"])
        // The slide's first, then the presentation's; the theme's own id is its main layout; an unknown one is passed over.
        check("layouts.pick.presentation", used(song(t, [nil, two, t.id, UUID()], of: title)) == ["Title", "Two", "Words", "Title"])
        check("layouts.pick.unknown", used(song(t, [nil, UUID()], of: UUID())) == ["Words", "Words"])
        let other = Theme(name: "Layouts Other")
        store.editShow { $0.themes.append(other) }
        check("layouts.pick.otherTheme", store.theme(for: song(other, [], of: title), slide: nil) == other)
        // It goes by the layout's id and the theme's name, and has no layouts itself.
        let r = store.theme(for: song(t, []), slide: song(t, [title]).groups[0].slides[0])
        check("layouts.resolved", r.id == title && r.name == t.name && r.layouts.isEmpty && store.themeHolding(title)?.id == t.id)

        var built = song(t, [title, two]); built.build = .own(TextAnimation(unit: .word, effect: .rise))
        check("layouts.build", built.groups[0].slides.allSatisfy { s in
            let l = store.theme(for: built, slide: s)
            return ([l.text] + l.boxes.map(\.text)).allSatisfy { $0.animation == TextAnimation(unit: .word, effect: .rise) }
        } && store.baseTheme(for: built, slide: nil).text.animation == nil && store.theme(for: built).layouts.allSatisfy { $0.text.animation != nil })

        // A change goes to that layout only, and saving the theme from a tool keeps them all.
        store.editLayout(two, of: t.id) { $0.text.outline = 7 }
        check("layouts.edit", store.theme(t.id).map { $0.layouts[1].text.outline == 7 && $0.layouts[0] == t.layouts[0] && $0.text == t.text } == true)
        store.editLayout(t.id, of: t.id) { $0.text.outline = 5 }
        check("layouts.edit.main", store.theme(t.id)?.text.outline == 5 && store.theme(t.id)?.layouts[1].text.outline == 7)
        let layouts = store.theme(t.id)?.layouts
        _ = try? AssistantTools.setTheme(["name": t.name, "size": 55.0])
        check("layouts.tool", store.theme(t.id)?.text.size == 55 && store.theme(t.id)?.layouts == layouts)
    }

    private static func screens(_ check: (String, Bool) -> Void) {
        let store = Store.shared, t = fixture()
        var stream = Theme(name: "Layouts Stream", textBox: low), streamTitle = Theme(name: " title ", textBox: high)
        streamTitle.text.size = 33; stream.text.size = 44
        stream.layouts = [streamTitle, Theme(name: "")]
        store.editShow { $0.themes += [t, stream] }
        let p = song(t, [t.layouts[0].id, t.layouts[1].id, nil])
        let over = ScreenLook(themeID: stream.id)
        check("layouts.look", p.groups[0].slides.map { store.shown($0, of: p, look: over)?.theme.text.size } == [33, 44, 44])
        // A layout without a name isn't the one without a name there.
        var unnamed = t; unnamed.layouts[0].name = ""
        check("layouts.look.unnamed", stream.layout(inPlaceOf: unnamed.allLayouts[1]).text.size == 44)
        check("layouts.look.sameTheme", store.shown(p.groups[0].slides[1], of: p, look: ScreenLook(themeID: t.id))?.theme.id == t.layouts[1].id)
        var own = p; own.streamThemeID = stream.id
        check("layouts.look.streamTheme", store.shown(own.groups[0].slides[0], of: own, look: ScreenLook(themeID: t.id))?.theme.text.size == 33)
    }

    private static func names(_ check: (String, Bool) -> Void) {
        let store = Store.shared, t = fixture(), two = t.layouts[1].id
        store.editShow { $0.themes.append(t) }
        var p = song(t, [two])
        p.groups[0].slides[0].elements[0].name = "中文"
        var e = SlideElement(text: "na na"); e.name = "Second Test"; p.groups[0].slides[0].elements.append(e)
        store.update(p)
        check("layouts.names", store.textBoxNames(own: t).isLanguage("Second Test") == true && store.unusedBoxNames(in: t.allLayouts[0]).contains("Second Test")
              && !store.unusedBoxNames(in: t.allLayouts[2]).contains("Second Test"))
        // The slide's layout says what the main text is and which language is preferred, before the theme's other layouts.
        var odd = t; odd.layouts[1].boxName = "Third Test"; odd.layouts[1].boxes = [ThemeBox(name: "中文", isLanguage: false)]
        check("layouts.names.ownFirst", TextBoxNames(own: odd.allLayouts[2], others: [odd]).main == "Third Test"
              && TextBoxNames(own: odd.allLayouts[2], others: [odd]).isLanguage("中文") == false)
        let uses = store.usesOfBoxName("Second Test", besides: t.id), from = store.usesOfBoxName("Second Test", besides: two)
        check("layouts.names.uses", uses.slides == 1 && uses.layouts == 1 && from.layouts == 0 && from.themes == uses.themes)
        store.renameTextBox("Second Test", to: "Renamed Test")
        let now = store.presentation(p.id)
        check("layouts.names.renamed", store.theme(t.id)?.layouts[1].boxes[0].name == "Renamed Test"
              && now.map { store.shown($0.groups[0].slides[0], of: $0, look: ScreenLook())?.slide.elements.map(\.box) == [high, low] } == true)
        store.delete(p.id)
    }

    /// What goes to the screens: each slide in its own layout, the one that is leaving too.
    private static func live(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared
        guard let screen = store.show.screens.first(where: { s in
            let l = store.liveLook(for: s.id)
            return s.role == .audience && l.layers.contains(.slide) && l.themeID == nil && l.lowerThirdID == nil
        }), let picture = solid(red) else { return check("layouts.live", false) }
        defer { try? FileManager.default.removeItem(at: picture) }
        var t = fixture()
        var out = TextAnimation(unit: .all, effect: .fade), onNext = out
        out.duration = 5; out.buildOut = true; onNext.start = .onClick
        t.layouts[0].text.animation = out; t.layouts[1].text.animation = onNext
        t.layouts.append(Theme(name: "Picture", background: blue, media: MediaRef(path: picture.path, kind: .image, loop: false)))
        store.editShow { $0.themes.append(t) }
        let p = song(t, [nil] + t.layouts.map { $0.id } + [nil])
        store.update(p)
        let media = live.media, logo = live.logo, wasSlide = live.slide
        live.media = nil; live.logo = false

        var corners: [String] = [], shown: [String] = []
        for i in 0..<5 {
            live.slide = Live.Cue(presentationID: p.id, index: i)
            let s = OverlaySnapshot.take(screenID: screen.id)
            shown.append(s.slide.map { "\($0.theme.layoutName) \(Int($0.slide.elements[0].box == .safe ? $0.theme.textBox.y : $0.slide.elements[0].box.y))" } ?? "-")
            corners.append(Picture.corner(AnyView(SnapshotOverlay(snapshot: s))))
            if i == 2 {
                check("layouts.live.leaving", s.leaving?.theme.layoutName == "Title" && s.slide?.theme.layoutName == "Two")
            }
        }
        check("layouts.live.slides", shown == ["Words 700", "Title 50", "Two 50", "Picture \(Int(Box.safe.y))", "Words 700"])
        check("layouts.live.backgrounds", corners == ["blue", "green", "black", "red", "blue"])

        // The same view going from one slide to the next, as a preview does.
        let slides = p.groups[0].slides
        let view = ImageRenderer(content: SlideCanvas(slide: slides[0], theme: store.theme(for: p, slide: slides[0])))
        var previews: [String] = []
        for s in slides {
            view.content = SlideCanvas(slide: s, theme: store.theme(for: p, slide: s))
            previews.append(Picture.corner(view.cgImage))
        }
        check("layouts.preview.backgrounds", previews == ["blue", "green", "black", "red", "blue"])

        // A Next goes to the build of the live slide's layout before it moves on; the others have none.
        live.slide = Live.Cue(presentationID: p.id, index: 2)
        live.perform(.next, source: "test")
        check("layouts.live.clicks", live.slide?.index == 2 && live.slideClicks.count == 1)
        live.perform(.next, source: "test")
        check("layouts.live.next", live.slide?.index == 3)

        live.slide = wasSlide; live.leftSlide = nil; live.media = media; live.logo = logo
        store.delete(p.id)
    }

    private static func upgrade(_ check: (String, Bool) -> Void) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("cs-layouts-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        // A library as the version before left it: none of the new keys.
        func object<T: Encodable>(_ v: T) -> [String: Any] {
            let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
            return (try? JSONSerialization.jsonObject(with: e.encode(v))) as? [String: Any] ?? [:]
        }
        var t = Theme(name: "Before"); t.boxName = "A"; t.boxes = [ThemeBox(name: "B", box: low)]
        let p = song(t, [nil, nil])
        var show = ShowConfig(); show.themes = [t]
        var o = object(show), themes = o["themes"] as? [[String: Any]] ?? []
        themes[0]["layouts"] = nil; themes[0]["layoutName"] = nil
        o["themes"] = themes; o[LibraryUpgrade.versionKey] = 2
        try? fm.createDirectory(at: root.appendingPathComponent("Presentations"), withIntermediateDirectories: true)
        try? JSONSerialization.data(withJSONObject: o).write(to: root.appendingPathComponent("show.json"))
        try? JSONSerialization.data(withJSONObject: object(p)).write(to: root.appendingPathComponent("Presentations/Layouts Song.json"))

        let s = Store(root: root)
        func version() -> Int { LibraryUpgrade.version(ofShow: try? Data(contentsOf: root.appendingPathComponent("show.json"))) }
        check("layouts.upgrade", LibraryUpgrade.current >= 3 && version() == LibraryUpgrade.current && s.refusal == nil && Backups.list(in: root).count == 1)
        check("layouts.upgrade.same", s.theme(t.id) == t && s.presentation(p.id)?.groups == p.groups
              && s.presentation(p.id).map { q in q.groups[0].slides.allSatisfy { s.theme(for: q, slide: $0) == t } } == true)
        // Once it has layouts they are kept, and an app that only knows text boxes doesn't save over them.
        s.editShow { $0.themes[0] = fixture("Before") }
        s.saveNow()
        check("layouts.upgrade.kept", Store(root: root).show.themes.first?.layouts.map(\.name) == ["Title", "Two"])
        let older = LibraryUpgrade.open(root, canWrite: true, steps: Array(LibraryUpgrade.steps.prefix(2)))
        check("layouts.upgrade.olderApp", older.refusal == .newer(LibraryUpgrade.current, app: 2))
    }

    private static func bundles(_ check: (String, Bool) -> Void) {
        let store = Store.shared, fm = FileManager.default
        guard let picture = solid(green) else { return check("layouts.file", false) }
        let file = fm.temporaryDirectory.appendingPathComponent("cs-layouts-\(UUID().uuidString).cuescreens")
        defer { for f in [picture, file] { try? fm.removeItem(at: f) } }
        var t = fixture("Layouts File")
        t.layouts[1].media = MediaRef(path: picture.path, kind: .image, loop: false)
        store.editShow { $0.themes.append(t) }
        // One slide for each kind of pick: the presentation's, a layout, the main one, and one that is no longer there.
        let stale = UUID(), p = song(t, [nil, t.layouts[1].id, t.id, stale], of: t.layouts[0].id)
        let want = ["Title", "Two", "Words", "Title"]
        store.update(p)
        func take(_ themes: [Theme]) -> Presentation? {
            store.delete(p.id)
            store.editShow { s in s.themes.removeAll { $0.name.hasPrefix("Layouts File") }; s.themes += themes }
            _ = try? LibraryBundle.importFile(file)
            return store.presentations.first { $0.name == p.name }
        }
        check("layouts.file.export", (try? LibraryBundle.export(playlists: [], presentations: [p], to: file))?.missing.isEmpty == true
              && MediaCheck.allFiles()[picture.path] != nil)

        // Where nothing of it is: the same ids, and the picture in the library's own media.
        let new = take([])
        let path = store.theme(t.id)?.layouts[1].media?.path ?? ""
        check("layouts.file.new", store.theme(t.id)?.layouts.map(\.id) == t.layouts.map(\.id) && used(new) == want && new?.layoutID == p.layoutID)
        check("layouts.file.media", path.hasPrefix(store.mediaDir.path) && fm.fileExists(atPath: path))

        // Where the theme has been changed since: it stays, and the file's comes in beside it with ids of its own.
        var changed = t; changed.layouts[0].text.size = 11
        let beside = take([changed])
        let copy = beside.flatMap { store.theme($0.themeID) }
        check("layouts.file.changed", store.theme(t.id) == changed && copy != nil && copy?.id != t.id && copy?.layouts[0].text.size == 140
              && Set((copy?.layouts ?? []).map(\.id)).isDisjoint(with: changed.layouts.map(\.id)))
        check("layouts.file.changed.picks", used(beside) == want && beside.map { store.theme(for: $0, slide: nil).id } == copy?.layouts[0].id
              && beside?.groups[0].slides[3].layoutID == stale)

        // Where the same design has other ids: that one is used.
        let same = take([t.copied(as: t.name)])
        check("layouts.file.same", store.show.themes.filter { $0.name.hasPrefix("Layouts File") }.count == 1 && used(same) == want
              && same?.themeID != t.id)

        // A song that follows its type's theme, which has the same design here with other ids.
        store.delete(p.id); if let same { store.delete(same.id) }
        store.editShow { s in s.themes.removeAll { $0.name.hasPrefix("Layouts File") }; s.themes.append(t) }
        store.setTypeTheme(.song, t.id)
        var follows = p; follows.themeID = nil
        store.update(follows)
        _ = try? LibraryBundle.export(playlists: [], presentations: [follows], to: file)
        let here = t.copied(as: t.name)
        store.delete(p.id)
        store.editShow { s in s.themes.removeAll { $0.id == t.id }; s.themes.append(here) }
        store.setTypeTheme(.song, here.id)
        _ = try? LibraryBundle.importFile(file)
        let followed = store.presentations.first { $0.name == p.name }
        check("layouts.file.follows", followed?.themeID == nil && used(followed) == want && followed?.layoutID == here.layouts[0].id)
        if let followed { store.delete(followed.id) }
    }

    /// Adding, naming, ordering and deleting layouts, and how many slides use one.
    private static func managing(_ check: (String, Bool) -> Void) {
        let made = fixture(), (title, two) = (made.layouts[0].id, made.layouts[1].id)
        var t = made
        let copy = t.duplicateLayout(title)
        check("layouts.add", copy != nil && t.layouts.map(\.id) == [title, copy, two] && t.layouts[1].name == "Title copy" && t.layouts[1].text.size == 140)
        let main = t.duplicateLayout(t.id)
        check("layouts.add.main", t.layouts.first?.id == main && t.layouts[0].name == "Words copy" && t.layouts[0].layoutName == ""
              && t.layouts[0].layouts.isEmpty && t.layouts[0].boxName == "中文" && t.layoutName == "Words")
        _ = t.duplicateLayout(title)
        check("layouts.add.names", t.layouts.map(\.name) == ["Words copy", "Title", "Title copy 2", "Title copy", "Two"] && t.duplicateLayout(UUID()) == nil)
        var plain = Theme(name: "Plain")
        let first = plain.duplicateLayout(plain.id)
        _ = plain.duplicateLayout(plain.id)
        check("layouts.add.first", plain.layouts.map(\.name) == ["Layout 3", "Layout 2"] && first != nil && plain.title(of: plain.id) == "Main layout")

        t = made
        check("layouts.rename", t.renameLayout(title, to: " Cover ") && t.layouts[0].name == "Cover" && t.renameLayout(t.id, to: "Lyrics") && t.layoutName == "Lyrics" && t.name == "Layouts Test")
        check("layouts.rename.taken", !t.renameLayout(title, to: "two ") && !t.renameLayout(t.id, to: "Cover") && !t.renameLayout(title, to: " ") && t.layouts[0].name == "Cover")
        check("layouts.rename.same", t.renameLayout(title, to: "COVER") && t.layouts[0].name == "COVER" && t.renameLayout(t.id, to: "") && t.layoutName == "")

        t = made; t.layouts.append(Theme(name: "Last"))
        let last = t.layouts[2].id
        func order() -> String { t.layouts.map(\.name).joined(separator: " ") }
        t.moveLayout(title, to: last); check("layouts.move.later", order() == "Two Last Title")
        t.moveLayout(title, to: two); check("layouts.move.earlier", order() == "Title Two Last")
        t.moveLayout(last, to: t.id); check("layouts.move.afterMain", order() == "Last Title Two")
        t.moveLayout(t.id, to: two); t.moveLayout(UUID(), to: two)
        check("layouts.move.mainStays", order() == "Last Title Two" && t.allLayouts[0].id == t.id)
        check("layouts.move.beside", t.layout(beside: title, -1) == last && t.layout(beside: last, -1) == nil && t.layout(beside: two, 1) == nil && t.layout(beside: t.id, 1) == nil)

        // Through the binding the theme editor has on the open one, and after that one is gone.
        var stored = t
        let whole = Binding(get: { stored }, set: { stored = $0 }), open = whole.openLayout(two)
        open.wrappedValue.text.outline = 3
        check("layouts.open", stored.layouts[2].text.outline == 3 && stored.text == t.text && whole.openLayout(UUID()).wrappedValue == stored && whole.openLayout(t.id).wrappedValue == stored)
        stored.deleteLayout(two)
        let before = stored
        open.wrappedValue.text.outline = 9
        check("layouts.delete", stored == before && stored.layouts.map(\.id) == [last, title])
        stored.deleteLayout(stored.id)
        check("layouts.delete.mainStays", stored == before)

        let store = Store.shared
        t = fixture(); store.editShow { $0.themes.append(t) }
        // Songs that follow their type's theme. One given the theme has its own copy (ThemeCopySelfTest).
        store.setTypeTheme(.song, t.id)
        let others = store.usesOfLayout(t.id)
        let a = song(nil, [nil, t.layouts[0].id, t.id]), b = song(nil, [nil, nil, UUID()], of: t.layouts[0].id)
        store.update(a); store.update(b)
        func uses(_ id: UUID) -> [Int] { let u = store.usesOfLayout(id), o = id == t.id ? others : (0, 0); return [u.slides - o.0, u.presentations - o.1] }
        check("layouts.uses", uses(t.layouts[0].id) == [4, 2] && uses(t.id) == [2, 1] && uses(t.layouts[1].id) == [0, 0] && uses(UUID()) == [0, 0])
        // Deleting one leaves the picks, which are passed over.
        store.editShow { $0.themes[$0.themes.count - 1].deleteLayout(t.layouts[0].id) }
        check("layouts.delete.slides", used(store.presentation(a.id)) == ["Words", "Words", "Words"] && used(store.presentation(b.id)) == ["Words", "Words", "Words"])
        store.delete(a.id); store.delete(b.id)

        DesignWindow.open(.themes(t.layouts[1].id))
        check("layouts.design.open", DesignWindow.shared.pick == .themes(t.id) && DesignWindow.shared.layout == t.layouts[1].id)
        DesignWindow.open(.themes(t.id))
        check("layouts.design.openMain", DesignWindow.shared.pick == .themes(t.id) && whole.openLayout(DesignWindow.shared.layout).wrappedValue.id == stored.id)
    }

    /// A presentation given another theme keeps its picks where the names match, all in one undo step.
    private static func switching(_ check: (String, Bool) -> Void) {
        let store = Store.shared, t = fixture("Layouts From")
        var other = Theme(name: "Layouts To")
        other.layoutName = " TWO"                                       // its main one has the name of one of the others
        other.layouts = [Theme(name: "More"), Theme(name: "title")]
        store.editShow { $0.themes += [t, other] }
        let (title, two) = (t.layouts[0].id, t.layouts[1].id)
        let p = song(t, [nil, title, two, t.id, UUID(), other.layouts[0].id], of: title)
        store.update(p)
        let q = store.changingTheme(of: p, to: other.id)
        check("layouts.switch", q.themeID == other.id && q.layoutID == other.layouts[1].id
              && q.groups[0].slides.map(\.layoutID) == [nil, other.layouts[1].id, other.id, nil, nil, other.layouts[0].id])
        let same = store.changingTheme(of: p, to: t.id)
        check("layouts.switch.same", same == p)
        // The type's theme is the one it goes to, or comes from, without a theme of its own.
        store.setTypeTheme(.song, other.id)
        let follows = store.changingTheme(of: p, to: nil)
        check("layouts.switch.type", follows.themeID == nil && follows.groups == q.groups && store.changingTheme(of: follows, to: t.id).groups[0].slides[1].layoutID == title)

        let ui = UIState.shared, mode = ui.mode, profile = store.show.showProfile
        ui.mode = .program
        Store.withTestActing {
            LayoutEdits.setTheme(other.id, of: p.id)
            check("layouts.switch.applied", store.presentation(p.id)?.groups == q.groups && store.presentation(p.id)?.themeID == other.id)
            store.undo()
        }
        check("layouts.switch.undo", store.presentation(p.id)?.groups == p.groups && store.presentation(p.id)?.themeID == t.id && store.presentation(p.id)?.layoutID == title)
        // Locked in Show mode, as the other slide changes are.
        ui.mode = .operate
        store.editShow { $0.showProfile.set(.editSlides, .locked) }
        LayoutEdits.setTheme(other.id, of: p.id); LayoutEdits.setLayout(two, of: p.id); LayoutEdits.setLayout(two, ofSlides: [p.groups[0].slides[0].id], in: p.id)
        SlideLayouts.open(p.id, slide: nil)
        let now = store.presentation(p.id)
        check("layouts.locked", now?.groups == p.groups && now?.themeID == t.id && now?.layoutID == title && SlideLayouts.shared.request == nil)
        store.editShow { $0.showProfile = profile }
        ui.mode = mode
        store.delete(p.id)
    }

    /// A layout put on several slides at once.
    private static func several(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared, ui = UIState.shared, mode = ui.mode, t = fixture()
        ui.mode = .program
        store.editShow { $0.themes.append(t) }
        var p = song(t, [nil, nil, t.layouts[1].id])
        p.groups.append(SlideGroup(name: "Chorus", color: .white, slides: [.text("na na")]))
        store.update(p)
        let ids = p.groups.flatMap(\.slides).map(\.id), title = t.layouts[0].id
        let wasSlide = live.slide, wasShown = live.slideShownAt
        func picks() -> [UUID?] { store.presentation(p.id)?.groups.flatMap(\.slides).map(\.layoutID) ?? [] }
        Store.withTestActing {
            LayoutEdits.setLayout(title, ofSlides: [ids[0], ids[2], ids[3]], in: p.id)
            check("layouts.several", picks() == [title, nil, title, title] && used(store.presentation(p.id)) == ["Title", "Words", "Title", "Title"])
            store.undo()
            check("layouts.several.undo", picks() == [nil, nil, t.layouts[1].id, nil])
            LayoutEdits.setLayout(nil, ofSlides: Set(ids), in: p.id)
            check("layouts.several.follow", picks() == [nil, nil, nil, nil])
            LayoutEdits.setLayout(title, of: p.id)
            check("layouts.presentation", store.presentation(p.id)?.layoutID == title && used(store.presentation(p.id)) == ["Title", "Title", "Title", "Title"])
        }
        check("layouts.several.notLive", live.slide == wasSlide && live.slideShownAt == wasShown)
        store.delete(p.id)
        ui.mode = mode
    }

    /// Clicks, Command-clicks and Shift-clicks in the list of slides.
    private static func selecting(_ check: (String, Bool) -> Void) {
        let o = (0..<6).map { _ in UUID() }
        var s = SlidePicks()
        func now() -> [Int] { o.indices.filter { s.ids.contains(o[$0]) } }
        func click(_ i: Int, command: Bool = false, shift: Bool = false) -> [Int] { s.click(o[i], command: command, shift: shift, in: o); return now() }
        check("layouts.select.click", click(1) == [1] && click(3) == [3])
        check("layouts.select.command", click(5, command: true) == [3, 5] && click(3, command: true) == [5])
        check("layouts.select.shift", click(1) == [1] && click(4, shift: true) == [1, 2, 3, 4] && click(0, shift: true) == [0, 1])
        check("layouts.select.both", click(1) == [1] && click(3, command: true) == [1, 3] && click(5, command: true, shift: true) == [1, 3, 4, 5])
        s.click(group: [o[0], o[1]], adding: false)
        check("layouts.select.group", now() == [0, 1] && click(3, shift: true) == [0, 1, 2, 3])
        s.click(group: [o[4], o[5]], adding: true)
        check("layouts.select.groupAdded", now() == [0, 1, 2, 3, 4, 5])
        s.click(group: [o[4], o[5]], adding: true)
        check("layouts.select.groupTaken", now() == [0, 1, 2, 3])
        s.selectAll(o); let all = now().count
        s.keep([o[2], o[3]])
        check("layouts.select.all", all == 6 && now() == [2, 3] && SlidePicks().ids.isEmpty)
    }

    // MARK: Pictures

    /// A small picture of one color, in the temporary folder.
    private static func solid(_ c: RGBA) -> URL? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 9, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                         isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        for x in 0..<16 { for y in 0..<9 { rep.setColor(NSColor(deviceRed: c.r, green: c.g, blue: c.b, alpha: 1), atX: x, y: y) } }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cs-layouts-\(UUID().uuidString).png")
        guard let d = rep.representation(using: .png, properties: [:]), (try? d.write(to: url)) != nil else { return nil }
        return url
    }

    /// The color in the corner of a drawn slide, where no words are.
    @MainActor enum Picture {
        static func corner(_ view: AnyView) -> String {
            let r = ImageRenderer(content: view); r.scale = 0.1
            return corner(r.cgImage)
        }
        static func corner(_ image: CGImage?) -> String {
            guard let image, let c = NSBitmapImageRep(cgImage: image).colorAt(x: 3, y: 3)?.usingColorSpace(.sRGB), c.alphaComponent > 0.9 else { return "none" }
            let on = [c.redComponent, c.greenComponent, c.blueComponent].map { $0 > 0.5 }
            return [[true, false, false]: "red", [false, true, false]: "green", [false, false, true]: "blue", [false, false, false]: "black"][on] ?? "other"
        }
    }
}
#endif
