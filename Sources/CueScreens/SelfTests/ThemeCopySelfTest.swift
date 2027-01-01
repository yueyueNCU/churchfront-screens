// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit

/// A presentation given a theme keeps it as it was: what changes in the theme later, and what brings the copy up to date.
/// Runs as part of the main suite (BugfixSelfTest). The words are made up.
@MainActor
enum ThemeCopySelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        let store = Store.shared, before = store.show
        keeping(check)
        following(check)
        deleting(check)
        again(check)
        undoing(check)
        saved(check)
        tools(check)
        bundles(check)
        store.editShow { $0.themes = before.themes; $0.typeThemes = before.typeThemes }
    }

    // MARK: Fixtures

    private static func fixture(_ name: String = "Copy Test") -> Theme {
        var t = Theme(name: name, textBox: Box(x: 100, y: 700, w: 1700, h: 300), background: .black)
        t.text.size = 90; t.boxName = "Words Box"
        t.layouts = ["Title", "Two", "Three"].enumerated().map { i, n in
            var l = Theme(name: n); l.text.size = Double(50 + i * 10); l.boxName = "Words Box"; return l
        }
        return t
    }

    private static func song(_ t: UUID?, _ layouts: [UUID?]) -> Presentation {
        var p = Presentation(name: "Copy Song \(UUID().uuidString.prefix(6))", kind: .song, groups: [SlideGroup(name: "Verse 1", color: .white, slides: layouts.map {
            var s = Slide(elements: [SlideElement(text: "made up words")]); s.layoutID = $0; return s
        })])
        p.themeID = t
        return p
    }

    /// The text size each slide is drawn with.
    private static func sizes(_ id: UUID) -> [Double] {
        guard let p = Store.shared.presentation(id) else { return [] }
        return p.groups.flatMap(\.slides).map { Store.shared.theme(for: p, slide: $0).text.size }
    }

    /// Every layout of a theme made 5 bigger.
    private static func grow(_ id: UUID) {
        Store.shared.editShow { s in for i in s.themes.indices where s.themes[i].id == id { s.themes[i].eachLayout { $0.text.size += 5 } } }
    }

    private static func with(_ body: @MainActor (Store, Theme) -> Void) {
        let store = Store.shared, t = fixture(), had = Set(store.presentations.map(\.id))
        store.editShow { $0.themes.append(t) }
        body(store, t)
        for p in store.presentations where !had.contains(p.id) { store.delete(p.id) }
        store.editShow { s in s.themes.removeAll { $0.name.hasPrefix("Copy Test") } }
    }

    // MARK: Checks

    private static func keeping(_ check: (String, Bool) -> Void) {
        with { store, t in
            let p = song(t.id, [nil, t.layouts[0].id])
            store.update(p)
            let kept = store.presentation(p.id)?.keptTheme
            check("themecopy.made", kept?.id == t.id && kept?.layouts.map(\.id) == [t.layouts[0].id] && !store.themeHasChanged(since: store.presentation(p.id)!))
            grow(t.id)
            check("themecopy.stays", sizes(p.id) == [90, 50] && store.theme(t.id)?.text.size == 95)
            check("themecopy.behind", store.presentations(setTo: t.id).behind.map(\.id) == [p.id])

            // Another edit of the presentation leaves the copy, and a layout picked now is taken as it is now.
            LayoutEdits.setLayout(t.layouts[1].id, ofSlides: [p.groups[0].slides[0].id], in: p.id)
            check("themecopy.picked", sizes(p.id) == [65, 50] && store.presentation(p.id)?.keptTheme?.layouts.map(\.id) == [t.layouts[0].id, t.layouts[1].id])
            // Every layout is still offered, the ones it has as it has them.
            let offered = store.baseTheme(for: store.presentation(p.id)!)
            check("themecopy.offered", offered.allLayouts.map(\.text.size) == [90, 50, 65, 75])
            LayoutEdits.setLayout(nil, ofSlides: Set(p.groups[0].slides.map(\.id)), in: p.id)
            check("themecopy.unused", store.presentation(p.id)?.keptTheme?.layouts.isEmpty == true && sizes(p.id) == [90, 90])

            // A layout that isn't used, and the theme's name, are no reason to offer an update.
            let q = song(t.id, [nil]); store.update(q)
            store.editShow { s in let i = s.themes.firstIndex { $0.id == t.id }!; s.themes[i].layouts[2].text.size = 1; s.themes[i].name = "Copy Test 2" }
            check("themecopy.unusedChange", !store.themeHasChanged(since: store.presentation(q.id)!) && store.baseTheme(for: store.presentation(q.id)!).name == "Copy Test 2")
        }
    }

    private static func following(_ check: (String, Bool) -> Void) {
        with { store, t in
            store.setTypeTheme(.song, t.id)
            let p = song(nil, [nil, nil])
            store.update(p); grow(t.id)
            check("themecopy.follows", sizes(p.id) == [95, 95] && store.presentation(p.id)?.keptTheme == nil)
            // Picking a layout gives it the theme.
            LayoutEdits.setLayout(t.layouts[0].id, ofSlides: [p.groups[0].slides[1].id], in: p.id)
            grow(t.id)
            check("themecopy.pinned", sizes(p.id) == [95, 55] && store.presentation(p.id)?.themeID == t.id)
            // Back to its type's theme, it follows again.
            LayoutEdits.setTheme(nil, of: p.id)
            check("themecopy.followsAgain", store.presentation(p.id)?.keptTheme == nil && sizes(p.id) == [100, 60])
        }
    }

    private static func deleting(_ check: (String, Bool) -> Void) {
        with { store, t in
            let p = song(t.id, [nil, t.layouts[0].id])
            store.update(p)
            store.editShow { s in let i = s.themes.firstIndex { $0.id == t.id }!; s.themes[i].deleteLayout(t.layouts[0].id) }
            store.updateAsOneStep(p.id) { $0.loops.toggle() }
            check("themecopy.layoutDeleted", sizes(p.id) == [90, 50] && !store.themeHasChanged(since: store.presentation(p.id)!))
            store.editShow { s in s.themes.removeAll { $0.id == t.id } }
            store.updateAsOneStep(p.id) { $0.loops.toggle() }
            check("themecopy.themeDeleted", sizes(p.id) == [90, 50] && store.baseTheme(for: store.presentation(p.id)!).name == "Copy Test"
                  && !store.themeHasChanged(since: store.presentation(p.id)!))
        }
    }

    private static func again(_ check: (String, Bool) -> Void) {
        with { store, t in
            let a = song(t.id, [nil, t.layouts[0].id]), b = song(t.id, [nil])
            store.update(a); store.update(b); grow(t.id)
            store.renameTextBox("Words Box", to: "Other Box")
            check("themecopy.rename", store.presentation(a.id)?.keptTheme?.allLayouts.map(\.boxName) == ["Other Box", "Other Box"] && sizes(a.id) == [90, 50])
            LayoutEdits.takeThemeAgain([a.id])
            check("themecopy.again", sizes(a.id) == [95, 55] && sizes(b.id) == [90] && store.presentations(setTo: t.id).behind.map(\.id) == [b.id])
            // Made again by an import, with the same theme but no copy.
            var c = b; c.keptTheme = nil
            store.update(c)
            check("themecopy.remade", sizes(b.id) == [90])
            // Another theme, and back: taken as it is now.
            LayoutEdits.setTheme(store.show.themes.first { $0.id != t.id }?.id, of: b.id)
            LayoutEdits.setTheme(t.id, of: b.id)
            check("themecopy.another", sizes(b.id) == [95])
        }
    }

    private static func undoing(_ check: (String, Bool) -> Void) {
        with { store, t in
            let ids = (0..<3).map { _ in let p = song(t.id, [nil]); store.update(p); return p.id }
            grow(t.id)
            store.endUndoBurst()
            // A group stands in for the turn a click is answered in, which is one step.
            let byEvent = store.undoManager.groupsByEvent
            store.undoManager.groupsByEvent = false
            store.undoManager.beginUndoGrouping()
            Store.withTestActing { LayoutEdits.takeThemeAgain(ids) }
            store.undoManager.endUndoGrouping()
            let after = ids.flatMap(sizes)
            store.undo()
            store.undoManager.groupsByEvent = byEvent
            check("themecopy.undo", after == [95, 95, 95] && ids.flatMap(sizes) == [90, 90, 90] && store.theme(t.id)?.text.size == 95)
        }
    }

    /// The copy is in the file, and a library from before there were copies gets them when it is opened.
    private static func saved(_ check: (String, Bool) -> Void) {
        with { store, t in
            let p = song(t.id, [t.layouts[1].id])
            store.update(p)
            let now = store.presentation(p.id)!
            let back = (try? JSONEncoder().encode(now)).flatMap { try? JSONDecoder().decode(Presentation.self, from: $0) }
            check("themecopy.file", back?.keptTheme == now.keptTheme && now.keptTheme?.layouts.count == 1)
            var old = p
            store.keepTheme(in: &old)
            check("themecopy.old", old.keptTheme == now.keptTheme)
        }
    }

    private static func tools(_ check: (String, Bool) -> Void) {
        with { store, t in
            let p = song(t.id, [nil])
            store.update(p)
            // Sent whole without the copy, as a tool may: it stays.
            var d = (try? JSONEncoder().encode(store.presentation(p.id)!)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            grow(t.id)
            d["keptTheme"] = nil
            _ = try? ObjectTools.set("presentation", p.id.uuidString, d, replace: true)
            check("themecopy.tool.whole", sizes(p.id) == [90])
        }
    }

    private static func bundles(_ check: (String, Bool) -> Void) {
        with { store, t in
            let fm = FileManager.default
            let file = fm.temporaryDirectory.appendingPathComponent("cs-copy-\(UUID().uuidString).cuescreens")
            let picture = fm.temporaryDirectory.appendingPathComponent("cs-copy-\(UUID().uuidString).png")
            defer { for f in [file, picture] { try? fm.removeItem(at: f) } }
            try? Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")?.write(to: picture)
            store.editShow { s in let i = s.themes.firstIndex { $0.id == t.id }!; s.themes[i].layouts[0].media = MediaRef(path: picture.path, kind: .image, loop: false) }
            let p = song(t.id, [nil, t.layouts[0].id])
            store.update(p); grow(t.id)
            _ = try? LibraryBundle.export(playlists: [], presentations: [store.presentation(p.id)!], to: file)
            let there = store.theme(t.id)!
            @MainActor func take(_ themes: [Theme]) -> Presentation? {
                store.delete(p.id)
                store.editShow { s in s.themes.removeAll { $0.name.hasPrefix("Copy Test") }; s.themes += themes }
                _ = try? LibraryBundle.importFile(file)
                return store.presentations.first { $0.name == p.name }
            }
            func count() -> Int { store.show.themes.filter { $0.name.hasPrefix("Copy Test") }.count }
            // Nothing of the theme there: it comes along as it is now, and the song as it was.
            let new = take([])
            let path = new?.keptTheme?.layouts.first?.media?.path ?? ""
            check("themecopy.bundle.new", new.map { sizes($0.id) } == [90, 50] && count() == 1 && store.theme(t.id)?.text.size == 95 && new.map(store.themeHasChanged) == true)
            check("themecopy.bundle.media", path.hasPrefix(store.mediaDir.path) && fm.fileExists(atPath: path))
            // Another version there: no second theme, and the song as it was.
            var changed = there; changed.text.size = 11
            let beside = take([changed])
            check("themecopy.bundle.changed", beside.map { sizes($0.id) } == [90, 50] && count() == 1 && beside?.themeID == t.id)
            // The same design with other ids: the copy takes those.
            let same = take([there.copied(as: there.name)])
            check("themecopy.bundle.ids", same.map { sizes($0.id) } == [90, 50] && count() == 1 && same?.themeID != t.id && same?.keptTheme?.id == same?.themeID)
            // Deleted before the file was made: the song still has it.
            store.editShow { s in s.themes.removeAll { $0.name.hasPrefix("Copy Test") } }
            if let same { _ = try? LibraryBundle.export(playlists: [], presentations: [same], to: file); store.delete(same.id) }
            let orphan = take([])
            check("themecopy.bundle.deleted", orphan.map { sizes($0.id) } == [90, 50] && count() == 0)
        }
    }
}
#endif
