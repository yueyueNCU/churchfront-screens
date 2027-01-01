import Foundation

// A theme has a main text box (`Theme.text` and `textBox`) and can have more, each with a name. A slide's text goes in
// the box with its own name (`SlideElement.name`), in whichever theme a screen draws it with, so the room can show two
// languages one above the other while the stream shows one. Text with no name is the main text of its presentation's
// own theme, which is what every slide made before boxes had names is.
//
// What a theme has no box for depends on what it is. Languages say the same thing, so one of them is enough: the main
// box is never left empty while another language could fill it, and the rest are left out. Anything else (a title, a
// verse's reference) says something of its own, so it joins the main text. A theme can also say that its main box shows
// only text with its name (`Theme.onlyNamed`): then nothing stands in and nothing joins, and the box can be empty.

/// A named text box of a theme, beside its main one.
struct ThemeBox: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// It holds the same words as the other language boxes, in another language.
    var isLanguage = true
    var text = TextStyle()
    var box: Box = .safe
    /// What it shows on a slide that has other words but nothing for it, such as {title} for the song's name
    /// (SlideFacts.swift). Empty shows nothing.
    var autoText = ""

    init(id: UUID = UUID(), name: String, isLanguage: Bool = true, text: TextStyle = TextStyle(), box: Box = .safe, autoText: String = "") {
        self.id = id; self.name = name; self.isLanguage = isLanguage; self.text = text; self.box = box; self.autoText = autoText
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = try c.decode(String.self, forKey: .name)          // nothing could reach a box without one
        isLanguage = (try? c.decode(Bool.self, forKey: .isLanguage)) ?? true
        text = (try? c.decode(TextStyle.self, forKey: .text)) ?? TextStyle()
        box = (try? c.decode(Box.self, forKey: .box)) ?? .safe
        autoText = (try? c.decode(String.self, forKey: .autoText)) ?? ""
    }
}

/// The text box names in use, and whether each is a language. When two themes disagree, the presentation's own wins.
struct TextBoxNames {
    /// The names, the one to prefer first: what the presentation's own theme would have in its main box, so a screen
    /// with room for one language shows the one the room sees largest. That is its main language, then any it has no
    /// box for (they fill in for the main one), then the ones it puts in smaller boxes.
    private(set) var order: [String] = []
    private var language: [String: Bool] = [:]
    /// The name unnamed text goes by: the main box of the presentation's own theme.
    let main: String

    /// `own` is the presentation's own theme.
    init(own: Theme, others: [Theme]) {
        main = own.boxName
        var seen = Set<String>()                                             // layouts of a theme mostly repeat its names
        for t in ([own] + others).flatMap({ [$0] + $0.layouts }) {
            for (name, isLanguage) in [(t.boxName, t.boxIsLanguage)] + t.boxes.map({ ($0.name, $0.isLanguage) }) where seen.insert(name).inserted {
                let k = Self.key(name)
                if !k.isEmpty, language[k] == nil { language[k] = isLanguage; order.append(name) }
            }
        }
        let beside = Set(own.boxes.map { Self.key($0.name) })
        order = order.filter { !beside.contains(Self.key($0)) } + order.filter { beside.contains(Self.key($0)) }
    }

    /// Nil for a name no theme has.
    func isLanguage(_ name: String) -> Bool? { language[Self.key(name)] }

    /// Names that are the same to people: spaces around them, capitals, full-width letters and 臺 for 台 don't matter.
    static func key(_ name: String) -> String {
        (name.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? name)
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "臺", with: "台")
    }
}

extension Theme {
    /// The box with a name: 0 is the main one, 1 the first of `boxes`.
    func slot(_ name: String) -> Int? {
        let k = TextBoxNames.key(name)
        if TextBoxNames.key(boxName) == k { return 0 }
        return k.isEmpty ? nil : boxes.firstIndex { TextBoxNames.key($0.name) == k }.map { $0 + 1 }
    }

    /// The main box gives up part of its place for a second language, and has all of it again for a language alone.
    /// The place that is free.
    mutating func splitMain(beside: Bool) -> Box {
        let all = textBox, gap = 20.0
        if soloBox == nil { soloBox = all }
        boxIsLanguage = true
        if beside {
            let w = ((all.w - gap) / 2).rounded()
            textBox.w = w
            return Box(x: all.x + w + gap, y: all.y, w: w, h: all.h)
        }
        let h = ((all.h - gap) * 0.58).rounded()
        textBox.h = h
        return Box(x: all.x, y: all.y + h + gap, w: all.w, h: all.h - h - gap)
    }

    /// The main box takes only text with its name. A box without a name has nothing to match.
    var showsOnlyNamed: Bool { onlyNamed && !TextBoxNames.key(boxName).isEmpty }

    /// This theme as one text object meets it: its box's style and place as the main ones. The editors show and change
    /// an object's look through it.
    func facing(_ e: SlideElement) -> Theme {
        guard e.kind == .text, let s = slot(e.name), s > 0 else { return self }
        var t = self
        t.text = boxes[s - 1].text; t.textBox = boxes[s - 1].box
        return t
    }
}

extension Slide {
    /// The slide with its text in a theme's boxes, ready to draw: every text that follows the theme gets a place and a
    /// style of its own. `replacing` is for a screen whose look puts its theme over the presentation's: only the words
    /// are kept, as `flattened` does. `hidden` is the names of what isn't shown. Laying the result out again changes nothing.
    func laidOut(in theme: Theme, replacing: Bool = false, names: () -> TextBoxNames) -> (slide: Slide, hidden: [String]) {
        if replacing {
            let words = withoutFillIns { theme.slot($0.name) != nil && !TextBoxNames.key($0.name).isEmpty }
            if words.elements.count < elements.count { return words.laidOut(in: theme, replacing: true, names: names) }
        }
        let strict = theme.showsOnlyNamed
        guard strict || !theme.boxes.isEmpty || elements.contains(where: { $0.kind == .text && !$0.name.isEmpty }) else {
            return (replacing ? flattened : self, [])
        }
        let names = names()
        guard strict || !theme.boxes.isEmpty || elements.contains(where: { $0.kind == .text && names.isLanguage($0.name) != nil }) else {
            return (replacing ? flattened : self, [])
        }
        /// What a text goes by: a name no theme has is only a label in the object list.
        func name(_ i: Int) -> String { names.isLanguage(elements[i].name) != nil ? elements[i].name : names.main }

        var slots = [[Int]](repeating: [], count: theme.boxes.count + 1)     // the texts in each box, main first
        var taken = Set<Int>()                                               // boxes whose text was placed by hand
        var spare: [Int] = [], others: [Int] = []                            // no box: languages, and the rest
        var languageShown = false
        for i in elements.indices where elements[i].kind == .text && !elements[i].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let isLanguage = names.isLanguage(name(i))
            let slot = theme.slot(name(i))
            if !replacing && elements[i].box != .safe {
                // Placed by hand, it stays where it is. It still counts as its box's, when it has a name.
                if names.isLanguage(elements[i].name) != nil {
                    if let slot { taken.insert(slot) }
                    if isLanguage == true { languageShown = true }
                }
            } else if let slot {
                slots[slot].append(i)
                if isLanguage != false { languageShown = true }
            } else if isLanguage == true {
                spare.append(i)
            } else if isLanguage == nil {
                slots[0].append(i); languageShown = true                     // plain words of a theme with no names
            } else {
                others.append(i)
            }
        }

        // The language to prefer: the theme's own order, then the order of the presentation's theme.
        func best(_ list: [Int]) -> String? {
            let order = (theme.languageOrder + names.order).map(TextBoxNames.key)
            return list.min { (order.firstIndex(of: TextBoxNames.key(name($0))) ?? .max, $0) < (order.firstIndex(of: TextBoxNames.key(name($1))) ?? .max, $1) }
                .map { TextBoxNames.key(name($0)) }
        }
        var mainEmpty: Bool { slots[0].isEmpty && !taken.contains(0) }
        if strict {
            // Nothing stands in.
        } else if mainEmpty || !languageShown, let pick = best(spare) {
            slots[0] += spare.filter { TextBoxNames.key(name($0)) == pick }
            spare.removeAll { TextBoxNames.key(name($0)) == pick }
        } else if mainEmpty, theme.boxIsLanguage,
                  let pick = best(slots.dropFirst().flatMap { $0 }.filter { names.isLanguage(name($0)) == true }),
                  let from = slots.indices.dropFirst().first(where: { slots[$0].contains { TextBoxNames.key(name($0)) == pick } }) {
            slots[0] = slots[from]; slots[from] = []
        }
        var hidden = spare
        if strict || theme.hidesUnmatched { hidden += others } else { slots[0] = (slots[0] + others).sorted() }

        // Alone, the main language has its own place, when the theme gives it one.
        let paired = theme.boxes.indices.contains { theme.boxes[$0].isLanguage && (!slots[$0 + 1].isEmpty || taken.contains($0 + 1)) }
        let mainBox = paired ? theme.textBox : theme.soloBox ?? theme.textBox

        func filled(_ s: Int) -> SlideElement {
            let list = slots[s]
            let text = list.map { elements[$0].text }.joined(separator: "\n")
            var e = replacing ? SlideElement(id: elements[list[0]].id, text: text) : elements[list[0]]
            if !replacing, list.count > 1 {
                if list.contains(where: { elements[$0].spans != nil }) {
                    e.spans = list.enumerated().flatMap { n, i in
                        (n > 0 ? [TextSpan(text: "\n")] : []) + RichText.fit(elements[i].spans ?? [TextSpan(text: elements[i].text)], to: elements[i].text)
                    }
                }
                e.text = text
            }
            e.name = ""                                                      // its place is settled
            e.box = s == 0 ? mainBox : theme.boxes[s - 1].box
            if e.box == .safe { e.box.h -= 1 }                               // `.safe` itself means "in the theme's main box"
            if s > 0 { e.style = e.textStyle(theme.boxes[s - 1].text); e.build = nil }
            return e
        }
        var out = self
        if replacing { out.background = nil }                                // as `flattened`: never covers the stream
        out.elements = elements.indices.compactMap { i in
            if let s = slots.firstIndex(where: { $0.contains(i) }) { return slots[s][0] == i ? filled(s) : nil }
            if replacing || hidden.contains(i) { return nil }
            var e = elements[i]
            if e.kind == .text, e.style == nil, let s = theme.slot(e.name), s > 0 {
                e.style = e.textStyle(theme.boxes[s - 1].text); e.build = nil  // placed by hand, in its box's style
            }
            return e
        }
        // Boxes with words of their own, when the slide has none for them. Not on a slide without words, which is blank
        // on purpose or is a picture.
        if let facts, slots.contains(where: { !$0.isEmpty }) || (!replacing && elements.contains { $0.kind == .text && $0.box != .safe && !$0.text.isEmpty }) {
            for (i, b) in theme.boxes.enumerated() where !b.autoText.isEmpty && slots[i + 1].isEmpty && !taken.contains(i + 1) {
                let text = facts.fill(b.autoText)
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                var e = SlideElement(id: b.id, text: text, box: b.box)
                if e.box == .safe { e.box.h -= 1 }
                e.style = e.textStyle(b.text)
                out.elements.append(e)
            }
        }
        out.facts = nil                                                      // so laying it out again adds nothing
        return (out, hidden.map { name($0) })
    }
}

extension Store {
    /// The text box names a slide is read with. `own` is its layout; the other layouts of the same theme come next.
    func textBoxNames(own: Theme) -> TextBoxNames {
        TextBoxNames(own: own, others: (themeHolding(own.id).map { [$0] } ?? []) + show.themes)
    }

    /// A slide laid out in its own layout.
    func laidOut(_ s: Slide, in theme: Theme) -> Slide { s.laidOut(in: theme) { textBoxNames(own: theme) }.slide }

    /// A slide as a look shows it: in the theme the look puts on that screen, else its presentation's own. Nil when
    /// the look's theme leaves nothing to show.
    func shown(_ s: Slide, of p: Presentation, look: ScreenLook) -> (slide: Slide, theme: Theme, hidden: [String])? {
        let r = arranged(s, of: p, look: look)
        return look.themeID != nil && r.slide.elements.isEmpty ? nil : r
    }

    /// `shown`, with a slide that has nothing left to show too, to say what is missing from it.
    func arranged(_ s: Slide, of p: Presentation, look: ScreenLook) -> (slide: Slide, theme: Theme, hidden: [String]) {
        let own = theme(for: p, slide: s)
        // A screen whose look sets a theme (the stream's lower third) uses the presentation's own stream theme when it has one.
        // That theme doesn't know the slide's layout, so its layout with the same name is used.
        let over = look.themeID == nil ? nil : theme(p.streamThemeID) ?? theme(look.themeID).map { withBuild($0, of: p) }
        let t = over?.layout(inPlaceOf: own) ?? own
        let r = s.laidOut(in: t, replacing: look.themeID != nil) { textBoxNames(own: own) }
        return (r.slide, t, r.hidden)
    }

    /// The names a theme could use that it doesn't have yet.
    func unusedBoxNames(in t: Theme) -> [String] {
        textBoxNames(own: t).order.filter { t.slot($0) == nil }
    }

    /// How many slides, other themes and other layouts of the same theme use a text box name. `layout` is the one
    /// left out: a theme's own id is its main layout.
    func usesOfBoxName(_ name: String, besides layout: UUID) -> (slides: Int, themes: Int, layouts: Int) {
        let k = TextBoxNames.key(name)
        guard !k.isEmpty else { return (0, 0, 0) }
        let holder = themeHolding(layout)
        let slides = presentations.flatMap(\.groups).flatMap(\.slides)
            .filter { $0.elements.contains { $0.kind == .text && TextBoxNames.key($0.name) == k } }.count
        return (slides, show.themes.filter { $0.id != holder?.id && ([$0] + $0.layouts).contains { $0.slot(name) != nil } }.count,
                holder?.allLayouts.filter { $0.id != layout && $0.slot(name) != nil }.count ?? 0)
    }

    /// Gives a text box name a new one in every layout of every theme and on every slide, so what matched still does.
    func renameTextBox(_ old: String, to new: String) {
        let k = TextBoxNames.key(old)
        guard !k.isEmpty else { return }
        editShow { s in
            Store.renamePicks(old, to: new, in: &s)
            for i in s.themes.indices { s.themes[i].renameBox(old, to: new) }
            // And in words outside the slides that show the next slide's text by this name.
            for i in s.props.indices { for j in s.props[i].elements.indices where s.props[i].elements[j].kind == .text {
                let el = s.props[i].elements[j], text = el.text.renamingNext(old, to: new)
                guard text != el.text else { continue }
                s.props[i].elements[j].text = text
                s.props[i].elements[j].spans = el.spans.map { RichText.fit($0.map { sp in var sp = sp; sp.text = sp.text.renamingNext(old, to: new); return sp }, to: text) }
            } }
            for i in s.stageLayouts.indices { for j in s.stageLayouts[i].items.indices {
                s.stageLayouts[i].items[j].text = s.stageLayouts[i].items[j].text?.renamingNext(old, to: new)
            } }
            for i in s.messages.indices where s.messages[i].ownFields.allSatisfy({ !SlideFacts.usesNext("{\($0)}") }) {
                s.messages[i].template = s.messages[i].template.renamingNext(old, to: new)
            }
        }
        for var p in presentations {
            var changed = p.keptTheme?.renameBox(old, to: new) ?? false
            for g in p.groups.indices { for s in p.groups[g].slides.indices { for e in p.groups[g].slides[s].elements.indices {
                let el = p.groups[g].slides[s].elements[e]
                if el.kind == .text, TextBoxNames.key(el.name) == k { p.groups[g].slides[s].elements[e].name = new; changed = true }
                let text = el.text.renamingNext(old, to: new)
                if el.kind == .text, text != el.text {
                    p.groups[g].slides[s].elements[e].text = text; changed = true
                    p.groups[g].slides[s].elements[e].spans = el.spans.map { RichText.fit($0.map { sp in var sp = sp; sp.text = sp.text.renamingNext(old, to: new); return sp }, to: text) }
                }
            } } }
            for g in p.groups.indices { for s in p.groups[g].slides.indices {
                let notes = p.groups[g].slides[s].notes, renamed = notes.renamingNext(old, to: new)
                if renamed != notes { p.groups[g].slides[s].notes = renamed; changed = true }
            } }
            if changed { update(p) }
        }
    }
}
