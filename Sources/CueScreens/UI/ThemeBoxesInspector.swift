import SwiftUI

/// A theme's text boxes: the list, adding and removing them, and the picked one's name and kind. The text settings
/// below it in the theme editor change the picked box.
struct ThemeBoxesInspector: View {
    @Binding var theme: Theme
    @Bindable var design = DesignWindow.shared
    var store = Store.shared
    @State private var draft = ""
    @State private var note: String?
    @State private var renaming: Rename?
    @FocusState private var naming: Bool

    private struct Rename { var from: String; var to: String; var box: UUID?; var slides: Int; var themes: Int; var layouts: Int }

    private var picked: ThemeBox? { theme.boxes.first { $0.id == design.box } }
    /// This is one of several layouts of its theme, and a change here leaves the others alone.
    private var hasLayouts: Bool { store.themeHolding(theme.id)?.layouts.isEmpty == false }
    private var pickedName: String { picked?.name ?? theme.boxName }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Caps(tr("Text boxes"))
                Spacer()
                Menu("Add") {
                    Button("Second language, below") { addLanguage(beside: false) }
                    Button("Second language, beside") { addLanguage(beside: true) }
                    Divider()
                    Button("Title, from the presentation's name") { add("Title", Box(x: theme.textBox.x, y: 60, w: theme.textBox.w, h: 180), scale: 0.8, autoText: "{title}") }
                    Button("Title") { add("Title", Box(x: theme.textBox.x, y: 60, w: theme.textBox.w, h: 180), scale: 0.8) }
                    Button("Verse reference") { add("Reference", Box(x: theme.textBox.x, y: 940, w: theme.textBox.w, h: 90), scale: 0.5) }
                    Button("Other text") { add("Text", Box(x: 460, y: 390, w: 1000, h: 300), scale: 0.6) }
                }
                .fixedSize()
                .help("A slide's text goes in the box with the same name, in whichever theme a screen uses")
            }
            row(nil, theme.boxName, isLanguage: theme.boxIsLanguage)
            ForEach(theme.boxes) { b in row(b.id, b.name, isLanguage: b.isLanguage) }
            if !theme.boxes.isEmpty || !theme.boxName.isEmpty || !store.unusedBoxNames(in: theme).isEmpty { nameAndKind }
            if theme.boxes.contains(where: \.isLanguage) { oneLanguage }
            if let note { Text(note).font(Signal.bodySm).foregroundStyle(Signal.warning) }
        }
        .onAppear { draft = pickedName }
        .onChange(of: design.box) { _, _ in draft = pickedName; note = nil }
        .onChange(of: theme.id) { _, _ in design.box = nil; design.oneLanguage = false; draft = theme.boxName; note = nil }
        .onChange(of: pickedName) { _, n in if !naming { draft = n } }
        .onChange(of: naming) { _, on in if !on { commitName() } }
        .confirmationDialog("Rename \"\(renaming?.from ?? "")\" to \"\(renaming?.to ?? "")\"?",
                            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            Button("Rename everywhere") { if let r = renaming { store.renameTextBox(r.from, to: r.to) }; renaming = nil }
            Button(hasLayouts ? "Only in this layout" : "Only in this theme") { if let r = renaming { setName(r.to, of: r.box) }; renaming = nil }
            Button("Cancel", role: .cancel) { draft = pickedName; renaming = nil }
        } message: {
            Text(hasLayouts
                 ? "\(renaming?.slides ?? 0) slides, \(renaming?.layouts ?? 0) other layouts of this theme and \(renaming?.themes ?? 0) other themes use this name. Text only goes in a box with the same name."
                 : "\(renaming?.slides ?? 0) slides and \(renaming?.themes ?? 0) other themes use this name. Text only goes in a box with the same name.")
        }
    }

    private func row(_ id: UUID?, _ name: String, isLanguage: Bool) -> some View {
        let on = picked?.id == id
        return HStack(spacing: 8) {
            Image(systemName: isLanguage ? "character.bubble" : "text.alignleft").latinSymbol().frame(width: 16).foregroundStyle(Signal.inkMuted)
            Text(name.isEmpty ? tr("Main text") : name).lineLimit(1).font(Signal.sans(12, on ? .semibold : .regular))
            Spacer()
            if id == nil {
                Text(tr("Main", meaning: "text box")).font(Signal.sans(10)).foregroundStyle(Signal.inkSubtle)
            } else {
                Button { theme.boxes.removeAll { $0.id == id }; if on { design.box = nil } } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).help(hasLayouts ? "Remove \(name) from this layout. The words stay on the slides." : "Remove \(name) from this theme. The words stay on the slides.")
            }
        }
        .padding(.horizontal, 8).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 5).fill(on ? Signal.accentSoft : Signal.surfaceRaised))
        .contentShape(Rectangle())
        .onTapGesture { naming = false; design.box = id }
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var nameAndKind: some View {
        HStack(spacing: 6) {
            TextField("Name", text: $draft).textFieldStyle(.roundedBorder).focused($naming).onSubmit { commitName() }
            // Names already in use, so the same thing isn't called two things.
            let known = store.unusedBoxNames(in: theme)
            if !known.isEmpty {
                Menu { ForEach(known, id: \.self) { n in Button(n) { setName(n, of: picked?.id) } } } label: { Image(systemName: "list.bullet") }
                    .menuStyle(.borderlessButton).fixedSize().help("Names other themes use")
            }
        }
        Picker("Holds", selection: Binding(get: { picked?.isLanguage ?? theme.boxIsLanguage }, set: setKind)) {
            Text("A language").tag(true)
            Text("Other text").tag(false)
        }
        .pickerStyle(.segmented)
        Text((picked?.isLanguage ?? theme.boxIsLanguage)
             ? "The same words in one language. A screen without this box shows another language instead."
             : "Words of their own, such as a title. A screen without this box adds them to its main text.")
            .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle).fixedSize(horizontal: false, vertical: true)
        if let i = theme.boxes.firstIndex(where: { $0.id == design.box }), !theme.boxes[i].isLanguage {
            AutoTextRow(box: Binding(get: { theme.boxes.first { $0.id == design.box } ?? ThemeBox(name: "") },
                                     set: { b in if let i = theme.boxes.firstIndex(where: { $0.id == b.id }) { theme.boxes[i] = b } }))
        }
        // The other boxes only ever show text with their name.
        if picked == nil, !theme.boxName.isEmpty {
            Toggle("Only text with this name", isOn: $theme.onlyNamed).toggleStyle(.checkbox)
                .help("A slide without this text leaves the box empty, instead of showing another language, a title or a reference in it")
        }
    }

    @ViewBuilder private var oneLanguage: some View {
        Toggle("Own place for a language alone", isOn: Binding(get: { theme.soloBox != nil }, set: {
            theme.soloBox = $0 ? theme.boxes.filter(\.isLanguage).reduce(theme.textBox) { $0.union($1.box) } : nil
            design.oneLanguage = $0; if $0 { design.box = nil }
        }))
        .toggleStyle(.checkbox)
        .help("Where the main box sits on slides that have only one language")
        Picker("Preview", selection: $design.oneLanguage) {
            Text("Together").tag(false)
            Text("One language").tag(true)
        }
        .pickerStyle(.segmented)
    }

    // MARK: Changes

    private func setKind(_ isLanguage: Bool) {
        if let i = theme.boxes.firstIndex(where: { $0.id == design.box }) { theme.boxes[i].isLanguage = isLanguage } else { theme.boxIsLanguage = isLanguage }
    }

    private func setName(_ name: String, of id: UUID?) {
        if let i = theme.boxes.firstIndex(where: { $0.id == id }) { theme.boxes[i].name = name } else if id == nil { theme.boxName = name }
        draft = name
    }

    private func commitName() {
        let new = draft.trimmingCharacters(in: .whitespacesAndNewlines), old = pickedName
        guard new != old, renaming == nil else { return }
        note = nil
        if new.isEmpty, picked != nil { draft = old; return }
        if !new.isEmpty, TextBoxNames.key(new) != TextBoxNames.key(old), theme.slot(new) != nil {
            note = tr("This theme already has a box called \(new)."); draft = old
            return
        }
        let uses = store.usesOfBoxName(old, besides: theme.id)
        if new.isEmpty || uses == (0, 0, 0) { setName(new, of: picked?.id) }
        else { renaming = Rename(from: old, to: new, box: picked?.id, slides: uses.slides, themes: uses.themes, layouts: uses.layouts) }
    }

    /// A name this theme doesn't have: "Title", then "Title 2".
    private func free(_ name: String) -> String {
        theme.slot(name) == nil ? name : (2...).lazy.map { "\(name) \($0)" }.first { theme.slot($0) == nil }!
    }

    private func add(_ name: String, _ box: Box, scale: Double, isLanguage: Bool = false, autoText: String = "") {
        var b = ThemeBox(name: free(name), isLanguage: isLanguage, text: theme.text, box: box, autoText: autoText)
        b.text.size = (theme.text.size * scale).rounded()
        theme.boxes.append(b)
        design.oneLanguage = false
        design.box = b.id
    }

    private func addLanguage(beside: Bool) {
        if theme.boxName.isEmpty { theme.boxName = free("Language 1") }
        add("Language 2", theme.splitMain(beside: beside), scale: beside ? 1 : 0.65, isLanguage: true)
    }
}

/// What a theme does with text it has no box for.
struct ThemeMatchInspector: View {
    @Binding var theme: Theme
    var store = Store.shared

    var body: some View {
        // Every language any theme has, the theme's own order first.
        let names = store.textBoxNames(own: theme)
        let known = names.order.filter { names.isLanguage($0) == true }
        let first = theme.languageOrder.filter { n in known.contains { TextBoxNames.key($0) == TextBoxNames.key(n) } }
        let order = first + known.filter { n in !first.contains { TextBoxNames.key($0) == TextBoxNames.key(n) } }
        if !names.order.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Caps(tr("Text without a box here"))
                if theme.showsOnlyNamed {
                    Text("Isn't shown: the main box takes only text called \(theme.boxName).")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle).fixedSize(horizontal: false, vertical: true)
                } else if order.count > 1 {
                    Text("When the main language isn't on a slide, the first of these that is takes its place.")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(order.enumerated()), id: \.element) { i, n in
                        HStack(spacing: 8) {
                            Text("\(i + 1)").font(Signal.mono(11)).foregroundStyle(Signal.inkSubtle).frame(width: 16, alignment: .trailing)
                            Text(verbatim: n).font(Signal.sans(12)).lineLimit(1)
                            Spacer()
                            Button { var o = order; o.swapAt(i, i - 1); theme.languageOrder = o } label: { Image(systemName: "chevron.up") }
                                .buttonStyle(.borderless).disabled(i == 0).help("Prefer \(n) more")
                        }
                    }
                    if !theme.languageOrder.isEmpty {
                        Button("Follow each presentation's theme") { theme.languageOrder = [] }.buttonStyle(.link).font(Signal.bodySm)
                    }
                }
                if !theme.showsOnlyNamed {
                    Toggle("Leave out titles and references without a box", isOn: $theme.hidesUnmatched).toggleStyle(.checkbox)
                        .help("Otherwise they are added to the main text")
                }
            }
        }
    }
}

/// In the slide editors: which of a slide's texts some screen leaves out in the look that is live.
struct HiddenTextNotice: View {
    var slide: Slide
    var presentation: Presentation
    var store = Store.shared

    private var lines: [String] {
        let own = store.theme(for: presentation, slide: slide)
        guard !own.boxes.isEmpty || !own.boxName.isEmpty || slide.elements.contains(where: { $0.kind == .text && !$0.name.isEmpty }) else { return [] }
        return store.show.screens.filter { $0.enabled && $0.role == .audience }.compactMap { sc in
            let look = store.liveLook(for: sc.id)
            guard look.layers.contains(.slide) else { return nil }
            let lowerThird = store.show.lowerThirds.first { $0.id == look.lowerThirdID }
            let hidden = lowerThird.map { $0.lines(of: slide) { store.textBoxNames(own: own) }.hidden } ?? store.arranged(slide, of: presentation, look: look).hidden
            guard !hidden.isEmpty else { return nil }
            var seen = Set<String>()
            return tr("\(sc.name) doesn't show \(hidden.map { $0.isEmpty ? tr("Main text") : $0 }.filter { seen.insert($0).inserted }.joined(separator: ", ")).")
        }
    }

    var body: some View {
        let lines = lines
        if !lines.isEmpty {
            Label(lines.joined(separator: " "), systemImage: "eye.slash").font(Signal.sans(11)).foregroundStyle(Signal.inkMuted)
                .help("The theme or lower third that screen uses has no place for it")
        }
    }
}

extension Theme {
    /// A new text for each named box of the theme that a slide has nothing for yet, and that stays empty without one.
    func missingTexts(on slide: Slide) -> [SlideElement] {
        boxes.filter { b in b.autoText.isEmpty && !slide.elements.contains { $0.kind == .text && TextBoxNames.key($0.name) == TextBoxNames.key(b.name) } }
            .map { b in var e = SlideElement(text: b.name); e.name = b.name; return e }
    }
}

extension Box {
    func union(_ b: Box) -> Box {
        let l = min(x, b.x), t = min(y, b.y)
        return Box(x: l, y: t, w: max(x + w, b.x + b.w) - l, h: max(y + h, b.y + b.h) - t)
    }
}

extension Binding where Value == Theme {
    /// Where a text box sits: the main one for nil, in its place for a language alone when that is what is shown.
    /// A box that has just been removed takes no more changes.
    @MainActor func place(_ id: UUID?, oneLanguage: Bool) -> Binding<Box> {
        Binding<Box>(get: {
            let t = wrappedValue
            if let b = t.boxes.first(where: { $0.id == id }) { return b.box }
            return oneLanguage ? t.soloBox ?? t.textBox : t.textBox
        }, set: { v in
            if let i = wrappedValue.boxes.firstIndex(where: { $0.id == id }) { wrappedValue.boxes[i].box = v }
            else if id == nil { if oneLanguage, wrappedValue.soloBox != nil { wrappedValue.soloBox = v } else { wrappedValue.textBox = v } }
        })
    }
}
