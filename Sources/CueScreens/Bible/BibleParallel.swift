import Foundation

// A passage in two translations on the same slides. Both are cut at the same verses, so a slide always has the same
// words in each, and each goes in a text box of its own (`ThemeBoxes`), with the reference in another: the room can show
// both while the stream shows one.

/// One slide of a passage in two translations. Either can be empty, where that translation has no words of its own.
struct ParallelSlide: Equatable { var first: String; var second: String; var label: String }

extension Bible {
    /// A verse by its place; empty where this translation has none.
    private func words(_ v: Verse) -> String {
        guard books.indices.contains(v.book), books[v.book].chapters.indices.contains(v.chapter - 1),
              books[v.book].chapters[v.chapter - 1].indices.contains(v.verse - 1) else { return "" }
        return books[v.book].chapters[v.chapter - 1][v.verse - 1]
    }

    /// The passage's verses gathered onto slides as `slides(for:)` does, a slide being full when either translation is.
    /// Two share a slide, so each has less room than one alone.
    func slides(for p: Passage, with other: Bible, maxChars: Int = 220, verseNumbers: Bool = false) -> [ParallelSlide] {
        func room(_ b: Bible) -> Int { max(1, maxChars * 2 / 3 / (b.isHan ? 2 : 1)) }
        func space(_ b: Bible) -> String { b.isHan && !verseNumbers ? "" : " " }
        func joined(_ verses: [Verse], _ b: Bible) -> String {
            verses.compactMap { v in
                let t = b.words(v)
                return Self.isNote(t) ? nil : verseNumbers ? "\(v.verse) \(t)" : t
            }.joined(separator: space(b))
        }

        // Verses one translation runs together stay together, or its words would be a slide away from the other's.
        var units: [[Verse]] = []
        var joinsNext = false
        for v in p.verses {
            let notes = [words(v), other.words(v)].filter { !$0.isEmpty && Self.isNote($0) }
            let next = notes.contains { $0.contains("下") }
            if joinsNext || notes.contains(where: { !$0.contains("下") }), !units.isEmpty { units[units.count - 1].append(v) } else { units.append([v]) }
            joinsNext = next
        }

        var out: [ParallelSlide] = []
        var cur: [Verse] = []
        func add(_ verses: [Verse], _ a: String, _ b: String) {
            guard !a.isEmpty || !b.isEmpty else { return }
            out.append(ParallelSlide(first: a, second: b, label: reference(books[verses[0].book].name, verses)))
        }
        func flush() { if !cur.isEmpty { add(cur, joined(cur, self), joined(cur, other)) }; cur = [] }
        for unit in units {
            let a = joined(unit, self), b = joined(unit, other)
            // The length of a unit alone, in slides: more than one is cut into as many parts in both.
            let n = max((a.count + room(self) - 1) / room(self), (b.count + room(other) - 1) / room(other))
            if n > 1 {
                flush()
                for (x, y) in zip(Self.parts(a, n), Self.parts(b, n)) { add(unit, x, y) }
                continue
            }
            if !cur.isEmpty, joined(cur + unit, self).count > room(self) || joined(cur + unit, other).count > room(other) { flush() }
            cur += unit
        }
        flush()
        // Only notes ("joined to the verse before"): better said than nothing.
        if out.isEmpty, let v = p.verses.first { add(p.verses, words(v), "") }
        return out
    }

    /// Text in `n` parts of about the same length, cut after a sentence or a clause where there is one near.
    static func parts(_ s: String, _ n: Int) -> [String] {
        var out: [String] = []
        var rest = Array(s)
        for left in stride(from: n, to: 1, by: -1) {
            let target = rest.count / left
            guard target > 0 else { break }
            let near = max(1, target / 2)...min(rest.count - 1, max(1, target + target / 2))
            /// The nearest place to cut after one of these, past any closing quotes.
            func cut(_ marks: String) -> Int? {
                near.filter { marks.contains(rest[$0 - 1]) }.map { at in
                    var end = at
                    while end < rest.count, "」』）〕”’\"".contains(rest[end]) { end += 1 }
                    return end
                }.filter { $0 < rest.count }.min { abs($0 - target) < abs($1 - target) }
            }
            let at = cut(".;:?!。；？！") ?? cut(",，、：") ?? cut(" ") ?? target
            out.append(String(rest[..<at]).trimmingCharacters(in: .whitespaces))
            rest = Array(rest[at...])
        }
        out.append(String(rest).trimmingCharacters(in: .whitespaces))
        return out + Array(repeating: "", count: n - out.count)
    }

    /// The names a church is likely to have given the box for this translation's language, the one to use for a new box first.
    fileprivate var usualBoxNames: [String] {
        if !isHan { return ["English", "英文", "英語"] }
        let taiwanese = ["台語", "臺語", "台漢", "巴克禮", "漢羅", "閩南"].contains { translation.contains($0) || abbreviation.contains($0) }
        return taiwanese ? ["台語", "臺語", "台文", "閩南語", "Taiwanese"] : ["中文", "華語", "國語", "漢語", "Chinese"]
    }
}

extension BibleTools {
    /// Two translations' text boxes and the reference's.
    struct Boxes: Equatable { var first: String; var second: String; var reference: String }

    /// The names of the boxes: what was picked for a translation before, else the box named after its language, else a
    /// new name. Two translations never get the same one.
    static func boxes(_ first: Bible, _ second: Bible) -> Boxes {
        let store = Store.shared, names = store.textBoxNames(own: store.typeTheme(.scripture) ?? store.defaultTheme)
        func same(_ a: String, _ b: String) -> Bool { TextBoxNames.key(a) == TextBoxNames.key(b) }
        func box(_ b: Bible) -> String {
            if let saved = store.show.bibleBoxes[b.abbreviation], !saved.isEmpty { return saved }
            return b.usualBoxNames.lazy.compactMap { u in names.order.first { same($0, u) } }.first ?? b.usualBoxNames[0]
        }
        let a = box(first)
        var b = box(second)
        if same(a, b) { b = names.order.first { names.isLanguage($0) == true && !same($0, a) } ?? a + " 2" }
        let reference = names.order.first { n in
            names.isLanguage(n) == false && ["出處", "reference"].contains { n.lowercased().contains($0) }
        } ?? tr("Verse reference")
        return Boxes(first: a, second: b, reference: reference)
    }

    private static let themeKey = "bibleTheme"

    /// The themes with a place for both translations.
    static func themes(for b: Boxes) -> [Theme] {
        Store.shared.show.themes.filter { $0.slot(b.first) != nil && $0.slot(b.second) != nil }
    }

    /// The theme to show both in: the one picked before, else the Scripture theme, else one that has a place for the
    /// reference too. Nil when no theme can show both.
    static func theme(for b: Boxes) -> Theme? {
        let all = themes(for: b)
        let picked = UserDefaults.standard.string(forKey: themeKey)
        return all.first { $0.id.uuidString == picked } ?? all.first { $0.id == Store.shared.typeTheme(.scripture)?.id }
            ?? all.first { $0.slot(b.reference) != nil } ?? all.first
    }
    static func pickTheme(_ id: UUID) { UserDefaults.standard.set(id.uuidString, forKey: themeKey) }

    /// Adds a theme for both: the Scripture theme with the translations side by side and the reference under them.
    @discardableResult static func makeTheme(for b: Boxes) -> Theme {
        let store = Store.shared
        var t = store.typeTheme(.scripture) ?? store.defaultTheme
        t.id = UUID(); t.name = tr("Two translations")
        t.boxName = b.first; t.boxes = []; t.soloBox = nil; t.languageOrder = []
        t.layoutName = ""; t.layouts = []
        let all = t.textBox, foot = (all.h * 0.1).rounded()
        t.textBox.h = all.h - foot - 20
        var small = t.text; small.size = (t.text.size * 0.5).rounded(); small.hAlign = .trailing; small.vAlign = .middle
        t.boxes.append(ThemeBox(name: b.second, text: t.text, box: t.splitMain(beside: true)))
        t.boxes.append(ThemeBox(name: b.reference, isLanguage: false, text: small, box: Box(x: all.x, y: all.y + all.h - foot, w: all.w, h: foot)))
        store.editShow { $0.themes.append(t) }
        pickTheme(t.id)
        return t
    }

    /// A scripture presentation in one translation, or in two on the same slides, each in its own text box. The
    /// reference is the first one's.
    static func make(_ passages: [Bible.Passage], in first: Bible, with second: Bible?, name: String? = nil,
                     maxChars: Int = 220, verseNumbers: Bool = false) -> Presentation {
        guard let second, second.abbreviation != first.abbreviation else {
            return first.presentation(passages, name: name, maxChars: maxChars, verseNumbers: verseNumbers)
        }
        let b = boxes(first, second)
        var p = Presentation(name: name ?? passages.map(\.reference).joined(separator: "; ") + " (\(first.abbreviation), \(second.abbreviation))", kind: .scripture)
        for passage in passages {
            var g = SlideGroup(name: passage.reference, color: SlideGroup.defaultColor(for: "Scripture"))
            for (i, s) in first.slides(for: passage, with: second, maxChars: maxChars, verseNumbers: verseNumbers).enumerated() {
                let texts = [(b.first, s.first), (b.second, s.second), (b.reference, s.label)].filter { !$0.1.isEmpty }
                var slide = Slide(label: s.label, elements: texts.map { var e = SlideElement(text: $0.1); e.name = $0.0; return e })
                if i == 0 { slide.notes = passage.verses.map { "\($0.verse) \($0.text)" }.joined(separator: " ") }
                g.slides.append(slide)
            }
            p.groups.append(g)
        }
        // Follows the Scripture theme when that has a place for both.
        if let t = theme(for: b), t.id != Store.shared.typeTheme(.scripture)?.id { p.themeID = t.id }
        return p
    }
}
