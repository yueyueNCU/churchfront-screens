// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit

/// The props a ProPresenter workspace's slides show, from files written here: what comes in, when they go up and come down,
/// and which screens have them. Runs as part of the main suite (BugfixSelfTest).
@MainActor
enum PropImportSelfTest {
    private typealias T = ThemeImportSelfTest
    private typealias S = SongImportSelfTest
    typealias PB = ThemeImportSelfTest.PB

    private static func ref(_ id: UUID, _ name: String = "") -> PB { .msg([(1, .msg([(1, .str(id.uuidString.lowercased()))])), (2, .str(name))]) }
    private static func showing(_ id: UUID, _ name: String = "") -> PB { .msg([(9, .int(6)), (28, .msg([(3, ref(id, name))]))]) }
    private static func running(_ id: UUID) -> PB { .msg([(9, .int(23)), (40, .msg([(1, ref(id))]))]) }
    private static let clearing: PB = .msg([(9, .int(5)), (26, .msg([(2, .int(4))]))])

    private static func prop(_ id: UUID, _ name: String, _ elements: [PB], background: PB? = nil) -> (Int, PB) {
        var base = elements.map { (1, $0) } + [(6, .msg([(1, .dbl(1920)), (2, .dbl(1080))]))]
        if let background { base += [(4, .int(1)), (5, background)] }
        return (2, .msg([(1, .msg([(1, .str(id.uuidString))])), (2, .str(name)),
                         (10, .msg([(9, .int(15)), (23, .msg([(3, .msg([(1, .msg(base))]))]))]))]))
    }
    private static func macro(_ id: UUID, _ actions: [PB]) -> (Int, PB) { (2, .msg([(1, .msg([(1, .str(id.uuidString))])), (2, .str("Macro"))] + actions.map { (4, $0) })) }

    static func run(_ check: (String, Bool) -> Void) async {
        let fm = FileManager.default, store = Store.shared, live = Live.shared, before = Set(store.presentations.map(\.id)), show = store.show
        let root = fm.temporaryDirectory.appendingPathComponent("prop-import-\(UUID().uuidString)")
        let wasLive = (live.slide, live.props)
        defer {
            (live.slide, live.props) = wasLive
            try? fm.removeItem(at: root)
            for p in store.presentations where !before.contains(p.id) { store.delete(p.id) }
            store.editShow { $0 = show }
            for name in ["Prop Leaf.png"] { try? fm.removeItem(at: store.mediaDir.appendingPathComponent(name)) }
        }
        func write(_ path: String, _ d: Data) {
            let u = root.appendingPathComponent(path)
            try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: u)
        }
        let top = UUID(), low = UUID(), camera = UUID(), unused = UUID(), gone = UUID()
        let clear = UUID(), both = UUID(), loop = UUID(), look = UUID()
        let above = Box(x: 144, y: 19, w: 1631, h: 134), under = Box(x: 574, y: 946, w: 1346, h: 134), main = Box(x: 0, y: 200, w: 1920, h: 700)
        let feed = S.object(.full, [(3, .msg([]))])
        write("Media/Prop Leaf.png", Data("leaf".utf8))
        write("Configuration/Props", T.bytes([
            prop(top, "上", [S.text("歌曲名", above, "", size: 105, link: (24, []), ink: T.color(0, 1, 0))]),
            prop(low, "下", [S.text("歌曲名", under, "", size: 90, link: (24, [])), S.object(under, [(3, .msg([(2, T.file("C:\\x\\Prop Leaf.png"))]))])]),
            prop(camera, "Camera", [feed], background: T.color(0, 0, 0)), prop(unused, "Name Bar", [S.text("", under, "Someone")]),
        ]))
        write("Configuration/Macros", T.bytes([
            macro(clear, [clearing]), macro(loop, [running(loop), running(clear)]),
            // A camera prop goes up and the clear is last, as well as something that isn't about props.
            macro(both, [showing(camera), .msg([(9, .int(18))]), running(clear)]), macro(look, [.msg([(9, .int(18))])]),
        ]))
        func add(_ name: String, _ first: [PB], then: [PB] = []) {
            write("Libraries/Songs/\(name).pro", S.song([S.cue("a", [S.text("歌詞", main, "First words")], others: first.map { (10, $0) }),
                                                          S.cue("b", [S.text("歌詞", main, "Second words")], others: then.map { (10, $0) })], ids: ["a", "b"]))
        }
        add("Prop One", [showing(top), running(clear)])                     // the clear after the title
        add("Prop Two", [running(loop), showing(low)])
        add("Prop Three", [running(both)])
        add("Prop Four", [showing(gone, "Lost")], then: [running(look), running(gone)])
        add("Prop Five", [showing(top)])

        let folders = ProPresenterSongs.folders(in: root)
        let r = await ProPresenterSongs.add(folders.map { ($0, .song) }, updating: false)
        func came(_ name: String) -> Presentation? { store.presentations.first { $0.name == name && !before.contains($0.id) } }
        func actions(_ name: String) -> [[Action]] { came(name)?.groups.flatMap(\.slides).map(\.actions) ?? [] }
        check("propImport.added", r.added.count == 5 && Set(r.props) == ["上", "下"] && r.unusedProps == ["Camera", "Name Bar"]
              && store.show.props.count == show.props.count + 2)
        check("propImport.clearComesFirst", actions("Prop One") == [[.clear(.props), .showProp(top)], []] && actions("Prop Two") == [[.clear(.props), .showProp(low)], []])
        check("propImport.cameraOnly", actions("Prop Three") == [[.clear(.props)], []] && r.losses[.liveInput] == ["Prop Three"])
        check("propImport.saysWhatIsMissing", actions("Prop Four") == [[], []] && r.losses[.prop("Lost")] == ["Prop Four"]
              && Set(r.losses[.macros] ?? []) == ["Prop Four", "Prop Three"] && r.losses[.actions] == nil)
        check("propImport.onlyShows", actions("Prop Five") == [[.showProp(top)], []])

        guard let a = store.show.props.first(where: { $0.id == top }), let b = store.show.props.first(where: { $0.id == low }),
              let one = came("Prop One"), let two = came("Prop Two"), let three = came("Prop Three"), let five = came("Prop Five") else { return check("propImport.props", false) }
        let e = a.elements.first
        check("propImport.look", a.elements.count == 1 && e?.text == "{title}" && e?.box == above && e?.name == "歌曲名" && e?.style?.size == 105
              && e?.style?.font == "Helvetica" && e?.style?.color == RGBA(r: 0, g: 1, b: 0) && e?.style?.hAlign == .center)
        check("propImport.picture", b.elements.map(\.kind) == [.media, .text] && b.elements[0].media?.path.hasPrefix(store.mediaDir.path) == true
              && fm.fileExists(atPath: b.elements[0].media?.path ?? ""))

        // On the screens. What a slide does runs a moment after it is shown.
        live.props = []
        func go(_ p: Presentation, _ i: Int) async { live.trigger(Live.Cue(presentationID: p.id, index: i)); try? await Task.sleep(nanoseconds: 30_000_000) }
        let front = ScreenLook(layers: [.slide, .props])
        func words(_ l: ScreenLook = front) -> [String] { live.shownProps(l).flatMap(\.elements).filter { $0.kind == .text }.map(\.text) }
        await go(one, 0)
        check("propImport.shows", live.props == [top] && words() == ["Prop One"])
        await go(one, 1)
        check("propImport.staysThroughTheSong", live.props == [top] && words() == ["Prop One"])
        await go(one, 0); await go(one, 0)
        check("propImport.twice", live.props == [top] && words() == ["Prop One"])
        await go(two, 0)
        check("propImport.nextSong", live.props == [low] && words() == ["Prop Two"])
        await go(five, 0); await go(five, 1); await go(five, 0)
        check("propImport.withoutAClear", live.props == [low, top] && words() == ["Prop Five", "Prop Five"])
        await go(three, 0)
        check("propImport.cleared", live.props.isEmpty && words().isEmpty)
        await go(two, 1)
        check("propImport.intoTheMiddle", live.props.isEmpty)
        live.perform(.toggleProp(top)); let on = live.props; live.perform(.toggleProp(top))
        check("propImport.toggleAsBefore", on == [top] && live.props.isEmpty)
        live.perform(.showProp(UUID()))
        check("propImport.showingNothing", live.props.isEmpty)

        // A stream with a theme or lower third of its own leaves the title out, and the bar it was on, unless the theme has a box for it.
        var stream = Theme(name: "Prop Stream")
        store.editShow { $0.themes.append(stream) }
        live.props = [low]
        let over = ScreenLook(layers: [.slide, .props], themeID: stream.id)
        check("propImport.streamTheme", live.shownProps(over).isEmpty && !live.shownProps(front).isEmpty && live.shownProps(ScreenLook(layers: [.slide])).isEmpty)
        check("propImport.lowerThird", live.shownProps(ScreenLook(layers: [.slide, .props], lowerThirdID: UUID())).isEmpty)
        stream.boxes = [ThemeBox(name: "歌曲名", isLanguage: false)]
        store.editShow { s in s.themes[s.themes.count - 1] = stream }
        check("propImport.streamThemeWithTitle", words(over) == ["Prop Two"])
        // One without such words is on every screen that shows overlays, as before.
        let bug = Prop(name: "Bug", elements: [SlideElement(text: "LIVE")]), mixed = Prop(name: "Mixed", elements: [SlideElement(text: "Now: {title}")])
        store.editShow { $0.props += [bug, mixed] }
        live.props = [bug.id]
        check("propImport.otherOverlays", live.shownProps(over) == [bug] && live.shownProps(front) == [bug])
        live.props = [mixed.id]
        check("propImport.wordsAroundTheTitle", words() == ["Now: Prop Two"] && words(over) == ["Now: Prop Two"])
        live.slide = nil
        live.props = [low, bug.id]
        check("propImport.noSlide", live.shownProps(front) == [bug] && live.preview(b).elements.last?.text == SlideFacts.sample.title)

        // Again: what the operator changed stays, unless updating; never a second copy.
        store.editShow { s in
            let i = s.props.firstIndex { $0.id == top }!
            s.props[i].elements[0].box.y = 300; s.props[i].autoClear = 9
        }
        func here() -> [Prop] { store.show.props.filter { $0.id == top } }
        store.delete(five.id)
        let more = await ProPresenterSongs.add(folders.map { ($0, .song) }, updating: false)
        check("propImport.keepsChanges", more.added == ["Prop Five"] && more.props.isEmpty && here().count == 1 && here()[0].elements[0].box.y == 300 && more.unusedProps == ["Camera", "Name Bar"])
        let passed = await ProPresenterSongs.add(folders.map { ($0, .song) }, updating: false)
        check("propImport.passedOver", passed.skipped.count == 5 && passed.unusedProps.isEmpty)
        let newer = await ProPresenterSongs.add(folders.map { ($0, .song) }, updating: true)
        check("propImport.updated", Set(newer.props) == ["上", "下"] && here().count == 1 && here()[0].elements[0].box == above && here()[0].autoClear == 9
              && actions("Prop One").first == [.clear(.props), .showProp(top)])

        // It goes along in a playlist file, and is saved as what it is.
        let file = root.appendingPathComponent("out.cuescreens")
        _ = try? LibraryBundle.export(playlists: [], presentations: [store.presentation(one.id)!], to: file)
        store.delete(one.id)
        store.editShow { s in s.props.removeAll { $0.id == top } }
        _ = try? LibraryBundle.importFile(file)
        check("propImport.playlistFile", here().count == 1 && actions("Prop One").first == [.clear(.props), .showProp(top)])
        let data = try? JSONEncoder().encode([Action.showProp(top)])
        check("propImport.saved", data.flatMap { try? JSONDecoder().decode([Action].self, from: $0) } == [.showProp(top)])

        // Only the library, without the rest of its workspace.
        let alone = fm.temporaryDirectory.appendingPathComponent("prop-alone-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: alone) }
        try? fm.copyItem(at: root.appendingPathComponent("Libraries/Songs"), to: alone)
        if let f = ProPresenterSongs.folders(in: alone).first {
            let found = try? ProPresenterSongs.read(f.files.first { $0.lastPathComponent == "Prop Four.pro" }!, media: WorkspaceMedia(near: alone)) { $0 }
            check("propImport.noWorkspace", found?.props.isEmpty == true && found?.losses.contains(.prop("Lost")) == true && found?.losses.contains(.macros) == true)
        }
    }
}
#endif
