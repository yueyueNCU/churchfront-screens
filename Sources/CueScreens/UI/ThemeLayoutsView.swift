import SwiftUI

extension Binding where Value == Theme {
    /// One of the theme's layouts where it is stored, found by id each time, so a change that arrives after the layout
    /// is gone goes nowhere. The theme itself for an id it doesn't have.
    func openLayout(_ id: UUID?) -> Binding<Theme> {
        guard let id, wrappedValue.layouts.contains(where: { $0.id == id }) else { return self }
        return Binding(get: { wrappedValue.layouts.first { $0.id == id } ?? wrappedValue },
                       set: { v in if v.id == id, let i = wrappedValue.layouts.firstIndex(where: { $0.id == id }) { wrappedValue.layouts[i] = v } })
    }
}

/// A theme's layouts under its preview: a click opens one in the editor around it. A theme with only its main layout
/// has just the button to add another.
struct ThemeLayoutsView: View {
    @Binding var theme: Theme
    /// The layout being changed: the theme's own id for its main one.
    var open: UUID
    var sample: PresentationKind
    @Bindable var design = DesignWindow.shared
    var store = Store.shared
    @State private var draft = ""
    /// Which layout the name being typed is for, as another can be opened before typing ends, and its name before that.
    @State private var draftFor: UUID?
    @State private var loaded = ""
    @State private var note: String?
    @State private var deleting: UUID?
    @State private var dropping: UUID?
    @FocusState private var naming: Bool

    static let dragPrefix = "cuescreens-layout:"

    var body: some View {
        Group {
            if theme.layouts.isEmpty {
                HStack(spacing: 10) {
                    PillButton(title: tr("Add a layout"), quiet: true, action: add)
                    Text("Another look for this theme's slides, such as a title page or larger words").font(Signal.bodySm).foregroundStyle(Signal.inkSubtle).lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    header
                    if let note { Text(note).font(Signal.bodySm).foregroundStyle(Signal.warning) }
                    grid
                }
                .frame(minHeight: 168, maxHeight: .infinity, alignment: .top)
                .layoutPriority(0.5)
            }
        }
        .onAppear(perform: load)
        .onChange(of: open) { _, _ in note = nil; commit(); load() }
        // Renamed elsewhere, by an undo. Not when another was opened: what was typed is saved first, just above.
        .onChange(of: theme.layout(open)?.layoutName) { _, _ in if !naming, draftFor == open { load() } }
        .onChange(of: naming) { _, on in if !on { commit() } }
        .confirmationDialog("Delete \(deleting.map(theme.title) ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete", role: .destructive) { if let id = deleting { step { $0.deleteLayout(id) } }; deleting = nil }
        } message: { Text(deletingNote) }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Caps(tr("Layouts (\(theme.layouts.count + 1))"))
            Spacer(minLength: 8)
            Text("Layout name").font(Signal.bodySm).foregroundStyle(Signal.inkMuted).lineLimit(1).fixedSize()
                .accessibilityHidden(true)      // the field says it
            TextField("", text: $draft, prompt: Text(verbatim: theme.title(of: open))).textFieldStyle(.roundedBorder).frame(minWidth: 90, maxWidth: 220)
                .focused($naming).onSubmit(commit)
                .accessibilityLabel("Layout name")
            Button { deleting = open } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless).disabled(open == theme.id)
                .accessibilityLabel("Delete this layout")
                .help(open == theme.id ? "The main layout stays: slides without another use it" : "Delete this layout")
            PillButton(title: tr("Add layout"), action: add).fixedSize()
                .help("Adds a copy of the layout that is open")
        }
    }

    private var grid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 10, alignment: .top)], alignment: .leading, spacing: 10) {
                    ForEach(theme.allLayouts) { l in
                        tile(l).id(l.id)
                    }
                }
                .padding(3)
            }
            .onAppear { proxy.scrollTo(open, anchor: .center) }
            .onChange(of: open) { _, id in withAnimation { proxy.scrollTo(id) } }
        }
    }

    private func tile(_ l: Theme) -> some View {
        LayoutTile(title: theme.title(of: l.id), slide: ThemeCanvas.slide(sample, in: l), layout: l, on: l.id == open,
                   tag: l.id == theme.id ? tr("Main", meaning: "layout") : nil)
            .overlay { if dropping == l.id { RoundedRectangle(cornerRadius: 4).fill(Signal.accent.opacity(0.25)).allowsHitTesting(false) } }
            .onTapGesture { naming = false; design.layout = l.id }
            .draggable(Self.dragPrefix + l.id.uuidString)
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first(where: { $0.hasPrefix(Self.dragPrefix) }).flatMap({ UUID(uuidString: String($0.dropFirst(Self.dragPrefix.count))) }),
                      theme.layouts.contains(where: { $0.id == id }) else { return false }
                step { $0.moveLayout(id, to: l.id) }
                return true
            } isTargeted: { dropping = $0 ? l.id : (dropping == l.id ? nil : dropping) }
            .contextMenu {
                Button("Rename") { design.layout = l.id; startNaming() }
                Button("Duplicate") { duplicate(l.id) }
                if l.id != theme.id {
                    Divider()
                    Button("Move earlier") { if let to = theme.layout(beside: l.id, -1) { step { $0.moveLayout(l.id, to: to) } } }
                        .disabled(theme.layout(beside: l.id, -1) == nil)
                    Button("Move later") { if let to = theme.layout(beside: l.id, 1) { step { $0.moveLayout(l.id, to: to) } } }
                        .disabled(theme.layout(beside: l.id, 1) == nil)
                    Divider()
                    Button("Delete…", role: .destructive) { deleting = l.id }
                }
            }
    }

    // MARK: Changes

    /// One change to the list of layouts, an undo step of its own.
    private func step(_ change: (inout Theme) -> Void) {
        store.endUndoBurst()
        change(&theme)
        store.endUndoBurst()
    }

    private func add() { duplicate(open) }

    private func duplicate(_ id: UUID) {
        commit()
        var new: UUID?
        step { new = $0.duplicateLayout(id) }
        guard let new else { return }
        design.layout = new
        startNaming()
    }

    /// The name is what tells a new layout apart, so the cursor goes there once its field is for that layout.
    private func startNaming() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            naming = true
        }
    }

    private func load() {
        draftFor = open
        loaded = theme.layout(open)?.layoutName ?? ""
        draft = loaded
    }

    private func commit() {
        // Only what was typed: a name changed elsewhere since isn't put back.
        let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = draftFor, name != loaded, theme.layout(id) != nil else { return }
        var t = theme
        if t.renameLayout(id, to: name) { theme = t; loaded = name; note = nil }
        else { note = name.isEmpty ? nil : tr("This theme already has a layout called \(name)."); load() }
    }

    private var deletingNote: String {
        guard let id = deleting else { return "" }
        let uses = store.usesOfLayout(id)
        var parts = [uses.slides == 0 ? tr("No slides use it.")
            : tr("\(uses.slides) slide\(uses.slides == 1 ? "" : "s") in \(uses.presentations) presentation\(uses.presentations == 1 ? "" : "s") use it. They go back to their presentation's layout, or to the main one.")]
        let copies = store.presentations.filter { $0.keptTheme?.allLayouts.contains { $0.id == id } == true }.count
        if copies > 0 { parts.append(tr("\(copies) presentation\(copies == 1 ? "" : "s") set to this theme keep\(copies == 1 ? "s" : "") a copy of it.")) }
        // A screen with this theme over every presentation finds the layout by name, for slides counted nowhere here.
        if store.show.looks.contains(where: { $0.screens.values.contains { $0.themeID == theme.id } }) || store.presentations.contains(where: { $0.streamThemeID == theme.id }) {
            parts.append(tr("A screen set to this theme may use it too."))
        }
        return parts.joined(separator: " ")
    }
}
