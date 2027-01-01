// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit

/// Presentations coming in from a ProPresenter workspace written here: their text boxes, looks, pictures and backgrounds, the
/// type chosen for each library, and a second import. Runs as part of the main suite (BugfixSelfTest).
@MainActor
enum SongImportSelfTest {
    private typealias T = ThemeImportSelfTest
    typealias PB = ThemeImportSelfTest.PB

    static func text(_ name: String, _ box: Box, _ rtf: String, size: Double = 100, link: (Int, [(Int, PB)])? = nil, fill: [(Int, PB)] = [],
                             attributes: [(Int, PB)] = [], opacity: Double = 1, vertical: Int = 1, ink: PB? = nil) -> PB {
        let font: PB = .msg([(1, .str("Helvetica-Bold")), (2, .dbl(size)), (9, .str("Helvetica"))])
        let body = "{\\rtf1\\ansi{\\fonttbl\\f0\\fswiss Helvetica-Bold;\\f1\\fswiss Helvetica;}{\\colortbl;\\red255\\green255\\blue255;\\red210\\green105\\blue30;\\red0\\green0\\blue0;}\\qc\\f0\\fs\(Int(size * 2))\\cf1 \(rtf)}"
        let t: [(Int, PB)] = [(3, .msg([(1, font), (3, ink ?? T.color(1, 1, 1)), (6, .msg([(1, .int(2)), (5, .dbl(1)), (8, .dbl(10))]))] + attributes)),
                              (5, .raw(Data((rtf.isEmpty ? "{\\rtf1 }" : body).utf8))), (6, .int(vertical))]
        var e: [(Int, PB)] = [(1, .msg([(2, .str(name)), (3, T.bounds(box)), (5, .dbl(opacity)), (9, .msg(fill)), (13, .msg(t))])), (4, .int(3))]
        if let link { e.append((6, .msg([(link.0, .msg(link.1))]))) }
        return .msg(e)
    }

    static func object(_ box: Box, _ fill: [(Int, PB)]) -> PB {
        .msg([(1, .msg([(3, T.bounds(box)), (5, .dbl(0.5)), (9, .msg(fill + [(4, .int(1))]))])), (4, .int(1))])
    }

    private static func media(_ path: String) -> (Int, PB) { (10, .msg([(6, .int(1)), (9, .int(2)), (20, .msg([(5, .msg([(2, T.file(path))]))]))])) }
    static func action(_ type: Int) -> (Int, PB) { (10, .msg([(6, .int(1)), (9, .int(type))])) }

    static func cue(_ id: String, _ elements: [PB], background: PB? = nil, others: [(Int, PB)] = []) -> (Int, PB) {
        var base = elements.map { (1, $0) } + [(6, .msg([(1, .dbl(1920)), (2, .dbl(1080))]))]
        if let background { base += [(4, .int(1)), (5, background)] }
        return (13, .msg([(1, .msg([(1, .str(id))])), (12, .int(1)),
                          (10, .msg([(6, .int(1)), (9, .int(11)), (23, .msg([(2, .msg([(1, .msg(base))]))]))]))] + others))
    }

    static func song(_ cues: [(Int, PB)], ids: [String]) -> Data {
        T.bytes([(2, .msg([(1, .str("song"))])), (3, .str("Untitled")),
                 (12, .msg([(1, .msg([(1, .msg([(1, .str("g"))])), (2, .str("Verse 1"))]))] + ids.map { (2, .msg([(1, .str($0))])) }))] + cues)
    }

    static func run(_ check: (String, Bool) -> Void) async {
        let fm = FileManager.default, store = Store.shared, before = Set(store.presentations.map(\.id)), show = store.show
        let root = fm.temporaryDirectory.appendingPathComponent("song-import-\(UUID().uuidString)")
        defer {
            try? fm.removeItem(at: root)
            for p in store.presentations where !before.contains(p.id) { store.delete(p.id) }
            store.editShow { $0 = show }
        }
        func write(_ path: String, _ d: Data) {
            let u = root.appendingPathComponent(path)
            try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: u)
        }
        let top = Box(x: 140, y: 20, w: 1600, h: 130), main = Box(x: 0, y: 200, w: 1920, h: 700), small = Box(x: 0, y: 900, w: 400, h: 60)
        write("Media/Assets/Hill_s Top.jpg", Data("hill".utf8)); write("Media/Assets/Logo.png", Data("logo".utf8))
        let one = [
            cue("a", [text("歌詞", main, "First line\\line \\cf2 second\\cf1  line", attributes: [(7, .dbl(6)), (11, .dbl(-5)), (12, T.color(0, 0, 1))]),
                      text("歌曲名", top, "", link: (24, [])), object(small, [(3, .msg([(2, T.file("C:\\x\\Logo.png"))]))]), object(.full, [(1, T.color(0, 1, 0))])],
                background: T.color(1, 1, 1), others: [media("file:///Users/b/Media/Hill's%20Top.jpg"), action(23), action(6)]),
            cue("b", [text("歌詞", main, "\\cf3 Only \\cf1 this", attributes: [(11, .dbl(-5)), (12, T.color(0, 0, 0))], ink: T.color(0, 0, 0))]),
            cue("c", [text("", small, "One\\line Two\\line Three", vertical: 2), text("", top, "", link: (22, [])), text("", top, "", link: (22, [(1, .int(2))])), text("", top, "( / )")]),
            cue("d", [text("", .safe, "In the middle", fill: [(2, .msg([(4, .msg([(1, T.color(1, 0, 0))])), (4, .msg([(1, T.color(0, 0, 0))]))])), (4, .int(1))])], others: [media("/gone/Lost.mp4")]),
        ]
        write("Libraries/B 啟應/Made Up.pro", song(one, ids: ["a", "b", "c", "d"]))
        write("Libraries/B 啟應/更多/Another.pro", song([cue("z", [text("", main, "Words")])], ids: ["z"]))
        write("Libraries/A 其他/Made Up.pro", song([cue("y", [text("", main, "Same name")])], ids: ["y"]))
        write("Libraries/A 其他/Broken.pro", Data([0xff, 0xff, 0x01]))
        write("Libraries/Loose.pro", song([cue("x", [text("", main, "Loose")])], ids: ["x"]))

        let folders = ProPresenterSongs.folders(in: root)
        check("songImport.folders", folders.map(\.name) == ["A 其他", "B 啟應", "Libraries"] && folders.map(\.files.count) == [2, 2, 1])
        check("songImport.oneFolder", ProPresenterSongs.folders(in: root.appendingPathComponent("Libraries/B 啟應")).map(\.files.count).reduce(0, +) == 2)
        guard folders.count == 3 else { return }
        let reading = folders[1], other = folders[0]

        var told: [Int] = []
        let r = await ProPresenterSongs.add([(reading, .scripture), (other, .song)], updating: false, keeping: [reading.id]) { told.append($0); return true }
        check("songImport.added", Set(r.added) == ["Another", "Made Up"] && r.skipped == ["Made Up"] && r.failed.count == 1 && told == [0, 1, 2, 3, 4])
        // A library kept as a folder: its presentations go in a Library folder with its name, the others don't.
        let kept = store.libraryFolders.filter { $0.name == "B 啟應" }
        let keptNames = Set(kept.first.map { f in store.presentations(inFolder: f.id, of: store.presentations).map(\.name) } ?? [])
        check("songImport.keptFolder", kept.count == 1 && keptNames == ["Another", "Made Up"] && r.folders == ["B 啟應"]
              && store.libraryFolders.allSatisfy { $0.name != "A 其他" })
        guard let p = store.presentations.first(where: { $0.name == "Made Up" && !before.contains($0.id) }), p.groups.first?.slides.count == 4 else {
            check("songImport.slides", false); return
        }
        // The type is the one picked, whatever the sections are called.
        check("songImport.typeIsPicked", p.kind == .scripture && p.themeID == nil && p.groups.map(\.name) == ["Verse 1"])
        let s = p.groups[0].slides

        // Back to front, with the words in reading order.
        check("songImport.objects", s[0].elements.map(\.kind) == [.shape, .media, .text, .text] && s[0].elements.map(\.name) == ["", "", "歌曲名", "歌詞"]
              && s[0].elements.map(\.box) == [.full, small, top, main] && s[0].elements[0].opacity == 0.5)
        check("songImport.picture", s[0].elements[1].media?.name == "Logo.png" && s[0].elements[1].media?.path.hasPrefix(store.mediaDir.path) == true)
        check("songImport.background", s[0].media?.name == "Hill_s Top.jpg" && fm.fileExists(atPath: s[0].media?.path ?? "") && s[0].background == RGBA(r: 1, g: 1, b: 1)
              && s[1].media == nil && s[1].background == nil)
        let words = s[0].elements[3], st = words.style
        check("songImport.look", st?.font == "Helvetica" && (st?.weight ?? 0) >= 700 && st?.size == 100 && st?.hAlign == .center && st?.lineSpacing == 10 && st?.tracking == 6 && st?.outline == 5)
        check("songImport.wordsOfAnotherColor", words.text == "First line\nsecond line" && words.spans?.filter { $0.color != nil }.map(\.text) == ["second"]
              && words.spans?.map(\.text).joined() == words.text)
        check("songImport.oneBoxKeepsItsPlace", s[1].elements.count == 1 && s[1].elements[0].box == main && s[1].elements[0].name == "歌詞" && s[1].elements[0].style?.size == 100)
        check("songImport.colorsFromWindows", words.spans?.compactMap(\.color).first.map { abs($0.r - 210 / 255) < 0.004 && abs($0.g - 105 / 255) < 0.004 && abs($0.b - 30 / 255) < 0.004 } == true)
        let black = s[1].elements[0]
        check("songImport.blackWords", black.style?.color == .black && black.text == "Only this" && black.spans?.filter { $0.color == .white }.map(\.text) == ["this"])
        check("songImport.outlineOfItsOwnColor", black.style?.outline == 2.5)
        check("songImport.fillsIn", s[0].elements[2].text == "{title}" && Set(s[2].elements.map(\.text).filter { $0.hasPrefix("{") }) == ["{slide}", "{slides}"])
        // Three lines in a box for less than one: it grows up from its bottom edge, and the letters stay their size.
        let grown = s[2].elements.first { $0.text.hasPrefix("One") }
        check("songImport.roomForWords", (grown?.box.h ?? 0) > 300 && abs((grown.map { $0.box.y + $0.box.h } ?? 0) - 960) < 0.01 && grown?.box.x == small.x && grown?.box.w == small.w)
        check("songImport.neverTheThemesBox", s[3].elements.map(\.kind) == [.shape, .text] && s[3].elements[1].box != .safe && s[3].elements[0].fill == RGBA(r: 0.5, g: 0, b: 0))
        check("songImport.saysWhatIsMissing", Set(r.losses.keys) == [.prop(""), .macros, .gradient, .media("Lost.mp4")] && r.losses[.prop("")] == ["Made Up"])

        // On a screen the title is filled in; a lower third and the stage leave it out.
        let live = store.filledOrder(p)[0].slide
        check("songImport.titleShown", live.elements[2].text == "Made Up")
        check("songImport.lowerThird", live.flattened.plainText == "First line\nsecond line" && live.withoutFillIns().elements.count == 3)
        check("songImport.titleAlone", SlideFacts(title: "T").fill(Slide.text("{title}")).flattened.plainText == "T")
        var bar = Theme(name: "Bar")
        func shown(_ t: Theme) -> [String] { live.laidOut(in: t, replacing: true) { TextBoxNames(own: t, others: []) }.slide.elements.map(\.text) }
        check("songImport.streamTheme", shown(bar) == ["First line\nsecond line"])
        bar.boxName = "歌詞"; bar.boxes = [ThemeBox(name: "歌曲名", isLanguage: false)]
        check("songImport.streamThemeWithTitle", shown(bar) == ["Made Up", "First line\nsecond line"])
        let numbered = store.filledOrder(p)[2].slide
        check("songImport.marksGoWithNumbers", numbered.flattened.plainText == "One\nTwo\nThree")

        // Editing the words leaves the title alone.
        let written = EditorView.asLyrics(p)
        check("songImport.wordsToEdit", s[0].wordsIndex == 3 && s[2].wordsIndex.map { s[2].elements[$0].text } == "One\nTwo\nThree" && !written.contains("{") && written.contains("second line"))
        let edited = EditorView.merge(text: written.replacingOccurrences(of: "second line", with: "new line"), linesPerSlide: 0, into: p).groups[0].slides
        check("songImport.wordsEdited", edited[0].elements[3].text == "First line\nnew line" && edited[0].elements[2].text == "{title}" && edited[2].elements.map(\.text) == s[2].elements.map(\.text))
        var blank = s[0]
        blank.elements[3].text = ""
        check("songImport.blankWords", blank.wordsIndex == 3 && Slide.text("{title}").wordsIndex == 0)

        // A second time: passed over, or given the file's slides again with the rest kept.
        let passed = await ProPresenterSongs.add([(reading, .song)], updating: false)
        check("songImport.passedOver", passed.added.isEmpty && passed.skipped.count == 2 && store.presentation(p.id)?.kind == .scripture)
        var mine = p
        mine.groups[0].slides.removeLast(); mine.loops = true
        store.update(mine)
        let again = await ProPresenterSongs.add([(reading, .song)], updating: true, keeping: [reading.id]), now = store.presentation(p.id)
        check("songImport.keptFolderAgain", store.libraryFolders.filter { $0.name == "B 啟應" }.count == 1
              && store.libraryFolder(of: p.id)?.name == "B 啟應" && again.folders == ["B 啟應"])
        check("songImport.updated", again.updated.count == 2 && again.added.isEmpty && now?.groups[0].slides.count == 4 && now?.loops == true && now?.kind == .song)
        check("songImport.sameSlides", now?.groups[0].slides.map(\.elements.count) == s.map(\.elements.count))
        check("songImport.filesOnce", ((try? fm.contentsOfDirectory(atPath: store.mediaDir.path)) ?? []).filter { $0.hasPrefix("Logo") }.count == 1)
        let stopped = await ProPresenterSongs.add([(reading, .song)], updating: true) { $0 < 1 }
        check("songImport.stop", stopped.stopped && stopped.updated.count == 1)

        check("songImport.missingFont", ProPresenterSongs.fontNames(in: Data("{\\rtf1{\\fonttbl\\f0\\fnil\\fcharset0 No Such Font;\\f1\\fswiss Helvetica;}x}".utf8)) == ["No Such Font", "Helvetica"]
              && !ProPresenterSongs.isHere("No Such Font") && ProPresenterSongs.isHere("Helvetica"))
        for name in ["Logo.png", "Hill_s Top.jpg"] { try? fm.removeItem(at: store.mediaDir.appendingPathComponent(name)) }
    }
}
#endif
