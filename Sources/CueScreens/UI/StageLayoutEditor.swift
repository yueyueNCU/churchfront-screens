import SwiftUI

/// The stage layout, arranged by hand: drag an item to
/// move it, drag its corner to size it. Edges snap to the canvas, its centre
/// and the other items, with a guide line showing what they lined up with.
/// The selected item's settings sit beside the canvas.
struct StageLayoutEditor<Above: View, Below: View>: View {
    @Binding var layout: StageLayout
    /// What the page has over and under the canvas.
    @ViewBuilder var above: Above
    @ViewBuilder var below: Below
    var store = Store.shared
    @State private var selection: UUID?
    /// The item being moved or sized, and where it is so far. Only the canvas knows until the mouse lets go: the layout
    /// is part of the show, and writing that on every mouse move redraws the app and the stage screens each time.
    @State private var drag: Drag?
    /// Goes back to false by itself when a drag ends, also one that is cut short and never reports its end.
    @GestureState private var dragging = false
    @State private var guides: [Guide] = []

    struct Drag { var id: UUID; var start: Box; var box: Box }
    struct Guide: Hashable { var vertical: Bool; var at: Double }

    private let snap = 14.0          // canvas pixels
    private let grid = 10.0

    var body: some View {
        // The settings scroll by themselves, so the canvas stays in view while a long list of them is changed.
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    above
                    arranging
                    below
                }
                .padding(18)
            }
            .frame(minWidth: 396, maxWidth: .infinity)
            Hairline(vertical: true)
            ScrollView { inspector.padding(16).frame(maxWidth: .infinity, alignment: .leading) }
                .frame(width: 310)
                .background(Brand.panel)
        }
    }

    private var arranging: some View {
        VStack(alignment: .leading, spacing: 8) {
            canvas.environment(\.stageSample, true)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(minWidth: 360, maxWidth: .infinity)
            HStack(spacing: 8) {
                Menu("Add item") {
                    ForEach(StageItemKind.allCases, id: \.self) { k in
                        Button(k.title) { add(k) }
                    }
                }
                .fixedSize()
                ColorPicker("Background", selection: Binding(get: { layout.background.color }, set: { layout.background = RGBA($0) }))
                Spacer()
            }
            Text("Drag to move, drag the corner to size. Edges snap; hold Option to place freely.")
                .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
        }
    }

    // MARK: Canvas

    private var canvas: some View {
        GeometryReader { geo in
            let s = geo.size.width / canvasSize.width
            ZStack(alignment: .topLeading) {
                layout.background.color
                    .contentShape(Rectangle())
                    .onTapGesture { selection = nil }
                ForEach(layout.items) { it in
                    itemView(it, scale: s)
                }
                ForEach(guides, id: \.self) { g in
                    Rectangle().fill(Signal.accent)
                        .frame(width: g.vertical ? 1 : geo.size.width, height: g.vertical ? geo.size.height : 1)
                        .offset(x: g.vertical ? g.at * s : 0, y: g.vertical ? 0 : g.at * s)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(name: Self.space)
            .clipped()
            .overlay(RoundedRectangle(cornerRadius: Signal.rSM).stroke(Signal.lineStrong))
            .onChange(of: dragging) { _, on in if !on { drop() } }
        }
    }

    private static var space: String { "stageCanvas" }

    /// Where an item is on the canvas: where the mouse has it, or where the layout says.
    private func box(_ it: StageItem) -> Box { drag.flatMap { $0.id == it.id ? $0.box : nil } ?? it.box }

    /// A drag measured on the canvas, which stays put. Measured on the item, which follows the mouse, the distance
    /// would shrink as the item moved, and it would lag behind and shake.
    private func dragGesture(_ change: @escaping (CGSize) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
            .updating($dragging) { _, on, _ in on = true }
            .onChanged { change($0.translation) }
            .onEnded { _ in drop() }
    }

    private func itemView(_ it: StageItem, scale s: Double) -> some View {
        let b = box(it)
        let selected = selection == it.id
        // What's drawn in the item depends on its size, never its place, so moving one doesn't draw it again.
        var drawn = it
        drawn.box.w = b.w; drawn.box.h = b.h
        return ZStack(alignment: .bottomTrailing) {
            CanvasFit(canvas: CGSize(width: b.w, height: b.h), background: .clear) {
                StageItemView(item: drawn, items: layout.items)
            }
            .frame(width: b.w * s, height: b.h * s)
            .overlay(alignment: .topLeading) {
                LabelText(it.label, size: 9)
                    .foregroundStyle(selected ? Signal.accent : Signal.inkSubtle)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(Signal.surfaceSunken.opacity(0.85))
            }
            .overlay(Rectangle().stroke(selected ? Signal.accent : Signal.inkSubtle.opacity(0.5),
                                        style: StrokeStyle(lineWidth: selected ? 2 : 1, dash: selected ? [] : [5, 4])))
            .contentShape(Rectangle())
            .gesture(dragGesture { move(it, by: $0, scale: s) })
            .simultaneousGesture(TapGesture().onEnded { selection = it.id })

            if selected {
                Rectangle().fill(Signal.accent)
                    .frame(width: 12, height: 12)
                    .offset(x: 6, y: 6)
                    .gesture(dragGesture { resize(it, by: $0, scale: s) })
                    .onHover { inside in if inside { NSCursor.crosshair.push() } else { NSCursor.pop() } }
            }
        }
        .offset(x: b.x * s, y: b.y * s)
    }

    // MARK: Moving and sizing

    private var freehand: Bool { NSEvent.modifierFlags.contains(.option) }

    /// Where the drag of this item began, which is now if it just did.
    private func start(_ it: StageItem) -> Box {
        if let drag, drag.id == it.id { return drag.start }
        drop()
        return it.box
    }

    /// The end of a drag: the layout takes the box, as one change to the show.
    private func drop() {
        guard let d = drag else { return }
        drag = nil; guides = []
        if let i = layout.items.firstIndex(where: { $0.id == d.id }), layout.items[i].box != d.box { layout.items[i].box = d.box }
    }

    private func move(_ it: StageItem, by t: CGSize, scale s: Double) {
        selection = it.id
        let start = start(it)
        var b = start
        b.x = start.x + t.width / s
        b.y = start.y + t.height / s
        var found: [Guide] = []
        if !freehand {
            b.x = snapped(b.x, b.w, vertical: true, id: it.id, guides: &found)
            b.y = snapped(b.y, b.h, vertical: false, id: it.id, guides: &found)
        }
        b.x = min(max(b.x, -b.w + 40), canvasSize.width - 40)
        b.y = min(max(b.y, -b.h + 40), canvasSize.height - 40)
        guides = found
        drag = Drag(id: it.id, start: start, box: b)
    }

    private func resize(_ it: StageItem, by t: CGSize, scale s: Double) {
        let start = start(it)
        var b = start
        var right = start.x + start.w + t.width / s
        var bottom = start.y + start.h + t.height / s
        var found: [Guide] = []
        if !freehand {
            right = snapEdge(right, vertical: true, id: it.id, guides: &found)
            bottom = snapEdge(bottom, vertical: false, id: it.id, guides: &found)
        }
        b.w = max(60, right - b.x)
        b.h = max(40, bottom - b.y)
        guides = found
        drag = Drag(id: it.id, start: start, box: b)
    }

    /// Where edges can land: the canvas edges and centre, and every other
    /// item's edges and centre.
    private func targets(vertical: Bool, excluding id: UUID) -> [Double] {
        let full = Double(vertical ? canvasSize.width : canvasSize.height)
        var t: [Double] = [0, full / 2, full]
        for other in layout.items where other.id != id {
            let a = vertical ? other.box.x : other.box.y
            let len = vertical ? other.box.w : other.box.h
            t += [a, a + len / 2, a + len]
        }
        return t
    }

    /// The item's start, moved so its start, centre or end meets a target.
    private func snapped(_ start: Double, _ len: Double, vertical: Bool, id: UUID, guides: inout [Guide]) -> Double {
        let ts = targets(vertical: vertical, excluding: id)
        var best: (delta: Double, at: Double)?
        for edge in [start, start + len / 2, start + len] {
            for t in ts where abs(t - edge) < snap && abs(t - edge) < abs(best?.delta ?? .infinity) {
                best = (t - edge, t)
            }
        }
        if let best { guides.append(Guide(vertical: vertical, at: best.at)); return start + best.delta }
        return (start / grid).rounded() * grid
    }

    private func snapEdge(_ edge: Double, vertical: Bool, id: UUID, guides: inout [Guide]) -> Double {
        let ts = targets(vertical: vertical, excluding: id)
        if let t = ts.min(by: { abs($0 - edge) < abs($1 - edge) }), abs(t - edge) < snap {
            guides.append(Guide(vertical: vertical, at: t))
            return t
        }
        return (edge / grid).rounded() * grid
    }

    // MARK: Items

    private func add(_ kind: StageItemKind) {
        let size: Double = [.clock, .timer, .groupName, .nextGroup, .playlistItem, .videoCountdown].contains(kind) ? 70 : 60
        let w: Double = [.currentText, .nextText, .notes, .currentSlide, .nextSlide, .stageMessage, .screen].contains(kind) ? 900 : 480
        let h: Double = kind == .screen ? 506 : [.currentText, .nextText, .notes, .currentSlide, .nextSlide].contains(kind) ? 420 : 140
        var item = StageItem(kind: kind, box: Box(x: (canvasSize.width - w) / 2, y: (canvasSize.height - h) / 2, w: w, h: h),
                             size: size, timerID: kind == .timer ? store.show.timers.first?.id : nil)
        if kind == .screen { item.screenID = store.show.screens.first { $0.role == .audience }?.id }
        if kind == .text { item.text = "{slide} / {slides}" }
        layout.items.append(item)
        selection = item.id
    }

    private func number(_ label: String, _ v: Binding<Double>) -> some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(Signal.inkMuted).frame(width: 46, alignment: .leading)
            TextField("", value: v, format: .number.precision(.fractionLength(0))).textFieldStyle(.roundedBorder).frame(width: 70)
        }
    }

    @ViewBuilder private var inspector: some View {
        if let i = layout.items.firstIndex(where: { $0.id == selection }) {
            // Found by its id each time: an item that has just been deleted is still asked for while its settings go away.
            let shown = layout.items[i]
            let item = Binding(get: { layout.items.first { $0.id == shown.id } ?? shown },
                               set: { v in if let n = layout.items.firstIndex(where: { $0.id == shown.id }) { layout.items[n] = v } })
            VStack(alignment: .leading, spacing: 10) {
                Caps(tr("Item"))
                Picker("", selection: item.kind) {
                    ForEach(StageItemKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }.labelsHidden()
                if item.wrappedValue.kind == .text { StageTextRow(text: item.text) }
                if item.wrappedValue.kind == .timer {
                    Picker("Timer", selection: item.timerID) {
                        ForEach(store.show.timers) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                if item.wrappedValue.kind == .screen {
                    Picker("Screen", selection: item.screenID) {
                        ForEach(store.show.screens.filter { $0.role == .audience }) { Text($0.name).tag(Optional($0.id)) }
                    }
                    Text("Everything that screen shows, live: for a multiview or a confidence monitor.")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
                }
                if item.wrappedValue.kind == .currentText || item.wrappedValue.kind == .nextText {
                    TextBoxPicker(pick: item.textBox, onlyNamed: item.onlyNamed)
                    Toggle("Chords above the words", isOn: item.showChords).toggleStyle(.checkbox)
                    Toggle("Nashville numbers", isOn: item.numbers).toggleStyle(.checkbox)
                }
                Caps(tr("Position"))
                let place = Binding(get: { box(item.wrappedValue) }, set: { item.wrappedValue.box = $0 })
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                    GridRow { number("X", place.x); number("Y", place.y) }
                    GridRow { number(tr("Width"), place.w); number(tr("Height"), place.h) }
                }
                HStack(spacing: 6) {
                    PillButton(title: tr("Centre")) { item.wrappedValue.box.x = (canvasSize.width - item.wrappedValue.box.w) / 2 }
                    PillButton(title: tr("Full width")) { item.wrappedValue.box.x = 40; item.wrappedValue.box.w = canvasSize.width - 80 }
                }
                HStack(spacing: 6) {
                    PillButton(title: tr("To front")) { let it = layout.items.remove(at: i); layout.items.append(it) }
                    PillButton(title: tr("To back")) { let it = layout.items.remove(at: i); layout.items.insert(it, at: 0) }
                }
                HStack(spacing: 6) {
                    PillButton(title: tr("Duplicate")) {
                        var c = layout.items[i]; c.id = UUID(); c.box.x += 40; c.box.y += 40
                        layout.items.append(c); selection = c.id
                    }
                    PillButton(title: tr("Delete"), quiet: true) { layout.items.remove(at: i); selection = nil }
                }
                if item.wrappedValue.hasText { StageItemStyleInspector(item: item).padding(.top, 8) }
            }
            .font(Signal.bodySm)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Caps(tr("Items"))
                ForEach(layout.items) { it in
                    Button { selection = it.id } label: {
                        HStack { Text(verbatim: it.label); Spacer() }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).font(Signal.bodySm)
                }
                Text("Click an item on the canvas or in this list to change it.")
                    .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
            }
        }
    }
}

extension StageLayoutEditor where Above == EmptyView, Below == EmptyView {
    init(layout: Binding<StageLayout>) { self.init(layout: layout, above: { EmptyView() }, below: { EmptyView() }) }
}
