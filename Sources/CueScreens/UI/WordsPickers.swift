import SwiftUI

/// Which of a slide's texts a stage item or a lower third shows. Only there when a theme has named text boxes, so a
/// church with one language never meets it.
struct TextBoxPicker: View {
    @Binding var pick: String?
    @Binding var onlyNamed: Bool
    var store = Store.shared

    var body: some View {
        let names = store.boxNames
        if !names.isEmpty || pick != nil {
            // The name as the theme spells it, so the picker finds it.
            let chosen = Binding(get: { pick.map { p in names.first { TextBoxNames.key($0) == TextBoxNames.key(p) } ?? p } }, set: { pick = $0 })
            Picker("Text shown", selection: chosen) {
                Text("All of it").tag(String?.none)
                Text("Main text").tag(Optional(""))
                Divider()
                ForEach(names, id: \.self) { Text(verbatim: $0).tag(Optional($0)) }
                if let c = chosen.wrappedValue, !c.isEmpty, !names.contains(c) { Text(verbatim: c).tag(Optional(c)) }
            }
            .help("On a slide with two languages, which one to show. A slide without that language shows the one it has. Main text is the presentation's main language, with any title or reference.")
            if let p = pick, !p.isEmpty {
                Toggle("Only text with this name", isOn: $onlyNamed).toggleStyle(.checkbox)
                    .help("A slide without this text shows nothing here, instead of another language")
            }
        }
    }
}

extension StageItem {
    /// What the layout editor calls it: two current texts are told apart by the language they show.
    var label: String {
        guard kind == .currentText || kind == .nextText, let t = textBox else { return kind.title }
        return kind.title + " · " + (t.isEmpty ? tr("Main text") : t)
    }
}

/// A lower third's words: which text it shows, and what its second line is.
struct LowerThirdWordsPicker: View {
    @Binding var design: LowerThird
    var store = Store.shared

    private enum Lines: Hashable { case split(LowerThird.Split), box(String) }

    var body: some View {
        TextBoxPicker(pick: Binding(get: { design.textBox }, set: { new in
            // One language's lines belong together, so they start out the same size.
            if design.textBox == nil, new != nil { design.split = .none }
            design.textBox = new
            if let new, let second = design.secondBox, TextBoxNames.key(new) == TextBoxNames.key(second) { design.secondBox = nil }
        }), onlyNamed: $design.onlyNamed)
        let first = design.textBox.map(TextBoxNames.key)
        let second = design.secondBox.map { s in store.boxNames.first { TextBoxNames.key($0) == TextBoxNames.key(s) } ?? s }
        Picker("Lines", selection: Binding(get: { first != nil ? second.map(Lines.box) ?? .split(design.split) : .split(design.split) }, set: { new in
            switch new {
            case .split(let s): design.split = s; design.secondBox = nil
            case .box(let name): design.secondBox = name
            }
        })) {
            ForEach(LowerThird.Split.allCases, id: \.self) { Text($0.title).tag(Lines.split($0)) }
            if let first {
                Divider()
                ForEach(store.boxNames.filter { TextBoxNames.key($0) != first }, id: \.self) { Text("\($0) on the second line").tag(Lines.box($0)) }
                if let second, !store.boxNames.contains(second) { Text("\(second) on the second line").tag(Lines.box(second)) }
            }
        }
    }
}
