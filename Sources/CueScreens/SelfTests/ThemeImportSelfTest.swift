// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit

/// ProPresenter themes coming in, from files written here: their layouts, text boxes, looks and pictures. Runs as part of
/// the main suite (BugfixSelfTest).
@MainActor
enum ThemeImportSelfTest {
    // MARK: Writing a theme file (SongImportSelfTest writes presentations with these)

    indirect enum PB { case int(Int), dbl(Double), flt(Float), str(String), raw(Data), msg([(Int, PB)]) }

    static func bytes(_ m: [(Int, PB)]) -> Data {
        var d = Data()
        func varint(_ v: Int) { var v = UInt64(v); while v > 0x7f { d.append(UInt8(v & 0x7f) | 0x80); v >>= 7 }; d.append(UInt8(v)) }
        func block(_ n: Int, _ b: Data) { varint(n << 3 | 2); varint(b.count); d.append(b) }
        for (n, v) in m {
            switch v {
            case .int(let i): varint(n << 3); varint(i)
            case .dbl(let x): varint(n << 3 | 1); withUnsafeBytes(of: x.bitPattern.littleEndian) { d.append(contentsOf: $0) }
            case .flt(let x): varint(n << 3 | 5); withUnsafeBytes(of: x.bitPattern.littleEndian) { d.append(contentsOf: $0) }
            case .str(let s): block(n, Data(s.utf8))
            case .raw(let b): block(n, b)
            case .msg(let s): block(n, bytes(s))
            }
        }
        return d
    }

    static func color(_ r: Float, _ g: Float, _ b: Float) -> PB { .msg([(1, .flt(r)), (2, .flt(g)), (3, .flt(b)), (4, .flt(1))]) }
    static func bounds(_ b: Box) -> PB { .msg([(1, .msg([(1, .dbl(b.x)), (2, .dbl(b.y))])), (2, .msg([(1, .dbl(b.w)), (2, .dbl(b.h))]))]) }

    private static func text(_ name: String, _ box: Box, size: Double, attributes: [(Int, PB)] = [], shadow: Bool = false, vertical: Int = 1,
                             words: String = "", link: Int? = nil, total: Bool = false, filled: Bool = false) -> PB {
        let t: [(Int, PB)] = [(3, .msg([(1, .msg([(1, .str("Helvetica-Bold")), (2, .dbl(size)), (9, .str("Helvetica"))])), (3, color(1, 0, 0))] + attributes)),
                              (4, .msg([(2, .dbl(315)), (3, .dbl(10)), (4, .dbl(6)), (5, color(0, 0, 1)), (6, .dbl(0.5)), (7, .int(shadow ? 1 : 0))])),
                              (5, .raw(Data("{\\rtf1\\ansi \(words)}".utf8))), (6, .int(vertical))]
        var e: [(Int, PB)] = [(1, .msg([(2, .str(name)), (3, bounds(box)), (9, .msg([(1, color(0, 1, 0)), (4, .int(filled ? 1 : 0))])), (13, .msg(t))])), (4, .int(3))]
        if let link { e.append((6, .msg([(link, .msg(total ? [(1, .int(2))] : []))]))) }
        return .msg(e)
    }

    static func file(_ path: String, inside: String = "") -> PB { .msg([(1, .str(path)), (4, .msg([(1, .int(10)), (2, .str(inside))]))]) }
    private static func picture(_ f: PB?, _ box: Box) -> PB { .msg([(1, .msg([(3, bounds(box)), (9, .msg([(3, .msg(f.map { [(2, $0)] } ?? [])), (4, .int(1))]))])), (4, .int(1))]) }

    private static func slide(_ name: String, _ elements: [PB], size: (Double, Double) = (1920, 1080), background: PB? = nil, media: PB? = nil) -> (Int, PB) {
        var base = elements.map { (1, $0) } + [(6, .msg([(1, .dbl(size.0)), (2, .dbl(size.1))]))]
        if let background { base += [(4, .int(1)), (5, background)] }
        var s: [(Int, PB)] = [(1, .msg(base)), (2, .str(name))]
        if let media { s.append((3, .msg([(9, .int(2)), (20, .msg([(5, .msg([(2, media)]))]))]))) }
        return (3, .msg(s))
    }

    // MARK: Checks

    static func run(_ check: (String, Bool) -> Void) {
        let fm = FileManager.default, store = Store.shared, before = store.show.themes
        let root = fm.temporaryDirectory.appendingPathComponent("theme-import-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root); store.editShow { $0.themes = before } }
        func write(_ path: String, _ d: Data) {
            let u = root.appendingPathComponent(path)
            try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: u)
        }
        let main = Box(x: 0, y: 120, w: 1920, h: 800), top = Box(x: 140, y: 20, w: 1600, h: 130)
        write("Media/Assets/Mother_s Hill.jpg", Data("hill".utf8))
        write("Media/A/Slide1.jpg", Data("a".utf8)); write("Media/B/Slide1.jpg", Data("b".utf8))
        write("Themes/測試/Assets/Wood Floor.png", Data("wood".utf8))
        write("Themes/測試/Theme", bytes([
            slide("白字 130", [
                text("歌曲名", top, size: 100, link: 24),
                text("歌詞", main, size: 130, attributes: [(6, .msg([(1, .int(2)), (5, .dbl(1.5))])), (7, .dbl(6)), (11, .dbl(-5)), (12, color(0, 0, 1))], shadow: true),
                text("count", top, size: 90, link: 22), text("", top, size: 90, link: 22, total: true), text("line", top, size: 90, words: "( / )"),
            ]),
            slide("白字 130", [text("", main, size: 60, filled: true), text("", top, size: 90)], size: (960, 540), background: color(1, 1, 1)),
            slide("兩種語言", [text("英文金句", Box(x: 40, y: 0, w: 1840, h: 560), size: 70), text("中文金句", Box(x: 40, y: 560, w: 1840, h: 520), size: 90),
                           text("中文標題", Box(x: 1300, y: 990, w: 600, h: 90), size: 70), picture(file("C:\\Users\\a\\Themes\\x\\Wood Floor.png"), .full)]),
            slide("背景", [text("", main, size: 90, attributes: [(6, .msg([(1, .int(1))]))], vertical: 0), picture(nil, .full)], media: file("file:///Users/b/Media/Mother's%20Hill.jpg")),
            slide("認不出", [text("", main, size: 90)], media: file("C:\\old\\Slide1.jpg")),
            slide("特效", [.msg([(1, .msg([(3, bounds(.full)), (9, .msg([(4, .int(1)), (5, .msg([]))]))])), (4, .int(1))])]),
        ]))
        write("Themes/Black/Theme", bytes([slide("A", [text("", main, size: 50)])]))
        write("Themes/壞掉/Theme", Data([0xff, 0xff, 0x01]))

        let found = ProPresenterThemes.read(root)
        check("themeImport.found", found.map(\.theme.name) == ["Black", "測試"])
        guard let f = found.last else { return }
        let all = f.theme.allLayouts
        check("themeImport.layouts", all.map(\.layoutName) == ["白字 130", "白字 130 2", "兩種語言", "背景", "認不出"])
        check("themeImport.fromOneThemesFolder", ProPresenterThemes.read(root.appendingPathComponent("Themes/測試")).map(\.theme.name) == ["測試"])
        guard all.count == 5 else { return }

        let words = all[0], st = words.text
        check("themeImport.boxes", words.boxName == "歌詞" && words.textBox == main && words.boxes.map(\.name) == ["歌曲名", "count", "Number of slides", "line"]
              && words.boxes.map(\.autoText) == ["{title}", "{slide}", "{slides}", "( / )"] && words.boxes.allSatisfy { $0.box == top && !$0.isLanguage })
        check("themeImport.font", st.font == "Helvetica" && st.weight >= 700 && st.size == 130 && st.color == RGBA(r: 1, g: 0, b: 0))
        check("themeImport.paragraph", st.hAlign == .center && st.vAlign == .middle && st.lineSpacing == 78 && st.tracking == 6)
        check("themeImport.outline", abs(st.outline - 6.5) < 0.001 && st.outlineColor == RGBA(r: 0, g: 0, b: 1))
        check("themeImport.shadow", st.shadow && st.shadowStyle?.x == 7 && st.shadowStyle?.y == 7 && st.shadowStyle?.blur == 6 && abs((st.shadowStyle?.color.a ?? 0) - 0.5) < 0.001 && !words.boxes[0].text.shadow)
        check("themeImport.noBackground", words.background.a == 0 && words.media == nil)
        // A slide half the size is drawn at twice it.
        check("themeImport.scaled", all[1].text.size == 120 && all[1].background == RGBA(r: 1, g: 1, b: 1) && all[1].textBox.w == 3840 && all[1].boxes.map(\.name) == ["Text"])
        check("themeImport.languagesAreAsked", all[2].boxName == "中文金句" && all[2].boxes.map(\.name) == ["英文金句", "中文標題"] && all[2].boxes.map(\.isLanguage) == [false, false])
        check("themeImport.pictureFromWindowsPath", all[2].media?.name == "Wood Floor.png" && all[2].media?.kind == .image)
        check("themeImport.pictureRenamedByCloud", all[3].media?.name == "Mother_s Hill.jpg")
        check("themeImport.alignment", all[3].text.hAlign == .trailing && all[3].text.vAlign == .top && all[1].text.hAlign == .leading)
        check("themeImport.neverGuessesBetweenTwo", all[4].media == nil)
        check("themeImport.saysWhatIsMissing", f.notes.count == 4 && f.notes.contains { $0.hasPrefix("特效") } && f.notes.contains { $0.hasPrefix("認不出") })

        // Dark words on nothing are shown on gray in previews, and only those.
        var dark = words
        dark.text.color = RGBA(r: 0, g: 0, b: 0)
        var onWhite = dark
        onWhite.background = RGBA(r: 1, g: 1, b: 1)
        var light = dark
        light.text.color = RGBA(r: 1, g: 1, b: 1)
        check("themeImport.darkWordsPreview", dark.needsLightPreview && !onWhite.needsLightPreview && !light.needsLightPreview)

        // What the file doesn't say is chosen: which box is the main one, and which hold another language.
        check("themeImport.choices", f.theme.layoutsToChoose.map(\.id) == [all[1].id, all[2].id] && words.wordBoxes.isEmpty)
        var two = f.theme
        let english = all[2].boxes[0]
        two.eachLayout { if $0.id == all[2].id { $0.takeAsMain(english.id) } }
        two.setLanguage(true, named: "中文金句")
        let chosen = two.allLayouts[2]
        check("themeImport.choices.main", chosen.boxName == "英文金句" && chosen.textBox == english.box && chosen.text == english.text
              && chosen.boxes.map(\.name) == ["中文金句", "中文標題"] && chosen.boxes[0].box == all[2].textBox && chosen.boxes.map(\.isLanguage) == [true, false])
        check("themeImport.choices.others", two.allLayouts[0] == all[0] && two.allLayouts[1] == all[1])
        var back = chosen
        back.takeAsMain(chosen.boxes[0].id)
        check("themeImport.choices.back", back.boxName == all[2].boxName && back.textBox == all[2].textBox && back.boxes.map(\.name) == all[2].boxes.map(\.name))
        var unnamed = all[1]
        unnamed.takeAsMain(all[1].boxes[0].id)
        check("themeImport.choices.noName", unnamed.boxName == "Text" && unnamed.boxes.map(\.name) == ["Text 2"] && unnamed.textBox == all[1].boxes[0].box)
        var auto = words
        auto.takeAsMain(words.boxes[0].id)
        check("themeImport.choices.notAutoText", auto == words)
        var newer = f.theme
        newer.choose(as: two)
        check("themeImport.choices.kept", newer.allLayouts[2].boxName == "英文金句" && newer.allLayouts[2].boxes.map(\.isLanguage) == [true, false] && newer.allLayouts[0] == all[0])

        // Bringing them in.
        let byEvent = store.undoManager.groupsByEvent
        store.undoManager.groupsByEvent = false
        store.undoManager.beginUndoGrouping()
        Store.withTestActing { _ = ProPresenterThemes.add(found, replacing: false) }
        store.undoManager.endUndoGrouping()
        let came = store.show.themes.contains { $0.name == "測試" }
        store.undo()
        check("themeImport.undo", came && !store.show.themes.contains { $0.name == "測試" })
        store.undoManager.groupsByEvent = byEvent
        let r = ProPresenterThemes.add(found, replacing: false)
        let here = store.show.themes.first { $0.name == "測試" }
        check("themeImport.added", r.added == ["Black", "測試"] && r.layouts == 6)
        check("themeImport.copiesPictures", here?.layouts[1].media?.path.hasPrefix(store.mediaDir.path) == true && fm.fileExists(atPath: here?.layouts[1].media?.path ?? ""))
        check("themeImport.sameNameIsPassedOver", ProPresenterThemes.add(found, replacing: false).skipped == ["Black", "測試"])
        // Only the ticked ones are handed over.
        store.editShow { $0.themes = before }
        check("themeImport.onlyPicked", ProPresenterThemes.add([f], replacing: false).added == ["測試"] && store.show.themes.count == before.count + 1)
        let picked = store.show.themes.first { $0.name == "測試" }
        // A newer version keeps what uses the theme on the same layouts.
        if let here = picked {
            store.editShow { s in if let i = s.themes.firstIndex(where: { $0.id == here.id }) { s.themes[i].layouts[1].text.size = 20; s.themes[i].layouts.swapAt(0, 1) } }
            let again = ProPresenterThemes.add(ProPresenterThemes.read(root).filter { $0.theme.name == "測試" }, replacing: true), now = store.theme(here.id)
            check("themeImport.replaceKeepsIDs", again.replaced == ["測試"] && now?.layout(named: "兩種語言")?.id == here.layouts[1].id && now?.layout(named: "兩種語言")?.text.size == 90
                  && Set(now?.layouts.map(\.id) ?? []) == Set(here.layouts.map(\.id)))
            check("themeImport.picturesOnce", ((try? fm.contentsOfDirectory(atPath: store.mediaDir.path)) ?? []).filter { $0.hasPrefix("Wood Floor") }.count == 1)
        }
        for name in ["Wood Floor.png", "Mother_s Hill.jpg"] { try? fm.removeItem(at: store.mediaDir.appendingPathComponent(name)) }
    }
}
#endif
