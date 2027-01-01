import Foundation

// Lower thirds and a stage layout's text items have no theme to lay a slide's texts out, so each says which of them it
// shows: all of them (nil, which is what every design and layout made before has), the main text (""), or the text box
// with a name. The rules are the themes' own (`ThemeBoxes`): a language can stand in for another, and other text can't.

extension Slide {
    /// The words for each pick, in the order of `picks`. The one at `main` is never left empty while the slide has
    /// words: a language it lacks gives way to another, taken from a smaller pick if need be, so nothing shows twice.
    /// The main text also gets what has no pick of its own, such as a reference. Those in `fixed` show their own text or
    /// nothing, and keep it. `hidden` is the names of what is left out.
    func words(_ picks: [String], main: Int?, fixed: Set<Int> = [], names: TextBoxNames) -> (words: [String], hidden: [String]) {
        typealias Text = (name: String, key: String, words: String)
        let keys = picks.map(TextBoxNames.key)
        let texts: [Text] = withoutFillIns { let k = TextBoxNames.key($0.name); return !k.isEmpty && keys.contains(k) }.elements.filter { $0.kind == .text && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map {
            // A name no theme has is only a label.
            let name = names.isLanguage($0.name) != nil ? $0.name : names.main
            return (name, TextBoxNames.key(name), $0.text)
        }
        var shown: [Set<String>] = keys.map { k in Set(k.isEmpty ? [] : texts.map(\.key).filter { $0 == k }) }

        if let main, picks.indices.contains(main), shown[main].isEmpty {
            let order = [TextBoxNames.key(names.main)] + names.order.map(TextBoxNames.key)
            let languages = texts.filter { names.isLanguage($0.name) != false }.map(\.key)
                .sorted { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }
            let others = texts.filter { names.isLanguage($0.name) == false }.map(\.key)
            let taken = Set(shown.joined()), kept = Set(fixed.map { shown[$0] }.joined())
            if let pick = languages.first(where: { !taken.contains($0) }) ?? languages.first(where: { !kept.contains($0) }) {
                shown[main] = [pick]
            } else {
                shown[main] = Set(others).subtracting(taken)
                if shown[main].isEmpty { shown[main] = Set(others).subtracting(kept) }
            }
            if keys[main].isEmpty { shown[main].formUnion(Set(others).subtracting(taken)) }
            for i in shown.indices where keys[i] != keys[main] && !fixed.contains(i) { shown[i].subtract(shown[main]) }
            for i in shown.indices where keys[i] == keys[main] && !fixed.contains(i) { shown[i] = shown[main] }
        }
        let all = Set(shown.joined())
        return (shown.map { s in texts.filter { s.contains($0.key) }.map(\.words).joined(separator: "\n") },
                texts.filter { !all.contains($0.key) }.map(\.name))
    }
}

extension LowerThird {
    /// The text boxes its lines show, or none when it shows every text.
    fileprivate var picks: [String] { textBox.map { [$0] + (secondBox.map { [$0] } ?? []) } ?? [] }

    /// The words of a slide in its two lines.
    func lines(of s: Slide, names: () -> TextBoxNames) -> (first: String, second: String, hidden: [String]) {
        guard textBox != nil else { let l = lines(s.flattened.plainText); return (l.0, l.1, []) }
        let r = s.words(picks, main: onlyNamed && textBox != "" ? nil : 0, names: names())
        guard secondBox != nil else { let l = lines(r.words[0]); return (l.0, l.1, r.hidden) }
        return (Self.tidy(r.words[0]), Self.tidy(r.words[1]), r.hidden)
    }

    /// Without empty lines and the spaces around them.
    static func tidy(_ words: String) -> String {
        words.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

extension StageItem {
    /// The words of a slide in this item, and whether they are the ones its chords are written over. The layout's items
    /// for the same slide share its texts out as a theme's boxes do, the largest language having the main one's part.
    func words(of s: Slide, among items: [StageItem], names: () -> TextBoxNames) -> (text: String, chords: Bool) {
        guard textBox != nil else { return (s.withoutFillIns().plainText, true) }
        let names = names()
        var group = items.filter { $0.kind == kind && $0.textBox != nil }
        if !group.contains(where: { $0.id == id }) { group.append(self) }
        let picks = group.map { $0.textBox ?? "" }
        let fixed = Set(group.indices.filter { group[$0].onlyNamed && !picks[$0].isEmpty })
        let main = picks.firstIndex { TextBoxNames.key($0).isEmpty }
            ?? group.indices.filter { !fixed.contains($0) && names.isLanguage(picks[$0]) != false }.max { (group[$0].size, $1) < (group[$1].size, $0) }
        let text = s.words(picks, main: main, fixed: fixed, names: names).words[group.firstIndex { $0.id == id }!]
        // A chart is the main text with chords in it, or the first when the slide has none of that.
        let texts = s.elements.filter { $0.kind == .text && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let charted = texts.first { names.isLanguage($0.name) == nil || TextBoxNames.key($0.name) == TextBoxNames.key(names.main) } ?? texts.first
        return (text, charted.map { !text.isEmpty && text.contains($0.text) } ?? false)
    }
}

extension Store {
    /// The text box names of every theme, for a design or layout to pick from.
    var boxNames: [String] { textBoxNames(own: defaultTheme).order }

    /// A lower third with a slide's words, as a screen shows it. Nil when it has none: no empty bar.
    func shown(_ s: Slide, of p: Presentation, in lt: LowerThird, start: Date?) -> ShownSlide? {
        let own = theme(for: p, slide: s), l = lt.lines(of: s) { textBoxNames(own: own) }
        guard !l.first.isEmpty || !l.second.isEmpty else { return nil }
        return ShownSlide(slide: s.flattened, theme: own, start: start, lowerThird: lt, lines: [l.first, l.second])
    }

    /// Gives lower thirds, stage items and Bible translations the new name of their text box.
    static func renamePicks(_ old: String, to new: String, in s: inout ShowConfig) {
        let k = TextBoxNames.key(old)
        func renamed(_ name: String?) -> String? { name.map { TextBoxNames.key($0) == k ? new : $0 } }
        s.bibleBoxes = s.bibleBoxes.compactMapValues(renamed)
        for i in s.lowerThirds.indices {
            s.lowerThirds[i].textBox = renamed(s.lowerThirds[i].textBox)
            s.lowerThirds[i].secondBox = renamed(s.lowerThirds[i].secondBox)
        }
        for i in s.stageLayouts.indices { for j in s.stageLayouts[i].items.indices {
            s.stageLayouts[i].items[j].textBox = renamed(s.stageLayouts[i].items[j].textBox)
        } }
    }
}
