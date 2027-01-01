import Foundation

// The changes the windows make to a theme's layouts and to which layout a slide uses, apart from the views that ask for
// them. Each is one change to the library, so one undo step.

extension Theme {
    /// What people read for one of this theme's layouts. One without a name is called by its place.
    func title(of layout: UUID) -> String {
        let all = allLayouts, i = all.firstIndex { $0.id == layout } ?? 0
        return !all[i].layoutName.isEmpty ? all[i].layoutName : i == 0 ? tr("Main layout") : tr("Layout \(i + 1)")
    }

    /// The slide's own pick, if this theme has it.
    func ownLayout(of s: Slide) -> UUID? { layout(s.layoutID)?.id }

    /// "Title copy", then "Title copy 2"; "Layout 2" for a copy of one without a name. Layouts are matched by name
    /// between themes, so a new one never gets a name that is taken.
    func freeLayoutName(copying name: String) -> String {
        if name.isEmpty { return (2...).lazy.map { "Layout \($0)" }.first { layout(named: $0) == nil }! }
        let copy = name + " copy"
        return layout(named: copy) == nil ? copy : (2...).lazy.map { "\(copy) \($0)" }.first { layout(named: $0) == nil }!
    }

    /// Puts a copy of a layout right after it, and returns the copy's id. Nil when the theme doesn't have the layout.
    mutating func duplicateLayout(_ id: UUID) -> UUID? {
        guard var copy = layout(id) else { return nil }
        copy.name = freeLayoutName(copying: copy.layoutName)
        copy.id = UUID(); copy.layoutName = ""
        layouts.insert(copy, at: (layouts.firstIndex { $0.id == id } ?? -1) + 1)
        return copy.id
    }

    /// Renames a layout. False when the name is empty for one that needs a name, or another layout has it.
    mutating func renameLayout(_ id: UUID, to raw: String) -> Bool {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let other = layout(named: name), other.id != id { return false }
        if id == self.id { layoutName = name; return true }
        guard !name.isEmpty, let i = layouts.firstIndex(where: { $0.id == id }) else { return false }
        layouts[i].name = name
        return true
    }

    /// Takes a layout out. The main one is the theme itself and stays. Slides that used it need no change: a pick the
    /// theme doesn't have is passed over.
    mutating func deleteLayout(_ id: UUID) { layouts.removeAll { $0.id == id } }

    /// Moves a layout to where another one is. The main one is always first.
    mutating func moveLayout(_ id: UUID, to target: UUID) {
        guard let from = layouts.firstIndex(where: { $0.id == id }) else { return }
        let to = target == self.id ? 0 : layouts.firstIndex { $0.id == target }
        guard let to, to != from else { return }
        layouts.insert(layouts.remove(at: from), at: to)
    }

    /// The layout next to one, for moving it a step earlier or later. Nil where it can't go.
    func layout(beside id: UUID, _ step: Int) -> UUID? {
        layouts.firstIndex { $0.id == id }.flatMap { layouts.indices.contains($0 + step) ? layouts[$0 + step].id : nil }
    }
}

extension Presentation {
    /// Its layout picks after a change of theme: the new theme's layout with the same name, else none. A pick the new
    /// theme has already stays.
    mutating func matchLayoutPicks(from old: Theme, to new: Theme) {
        guard old.id != new.id else { return }
        func matched(_ id: UUID?) -> UUID? {
            new.layout(id)?.id ?? old.layout(id).flatMap { new.layout(named: $0.layoutName)?.id }
        }
        layoutID = matched(layoutID)
        for g in groups.indices { for s in groups[g].slides.indices { groups[g].slides[s].layoutID = matched(groups[g].slides[s].layoutID) } }
    }

    /// Sets the layout of some of its slides; nil follows the presentation.
    mutating func setLayout(_ id: UUID?, ofSlides slides: Set<UUID>) {
        for g in groups.indices { for s in groups[g].slides.indices where slides.contains(groups[g].slides[s].id) { groups[g].slides[s].layoutID = id } }
    }
}

extension Store {
    /// A presentation with another theme of its own, or nil for its type's, keeping its layouts by name.
    func changingTheme(of p: Presentation, to id: UUID?) -> Presentation {
        var q = p
        q.themeID = id
        q.matchLayoutPicks(from: baseTheme(for: p), to: baseTheme(for: q))
        return q
    }

    /// Changes a presentation as one undo step of its own, however soon it follows another change.
    func updateAsOneStep(_ id: UUID, _ change: (inout Presentation) -> Void) {
        guard let old = presentation(id) else { return }
        var p = old
        change(&p)
        guard p != old else { return }
        endUndoBurst()
        update(p)
        endUndoBurst()
    }

    /// How many slides are drawn with a layout as it is now, in how many presentations, by their own pick or their
    /// presentation's. Presentations with a copy of the theme aren't among them: nothing done to the layout reaches those.
    func usesOfLayout(_ id: UUID) -> (slides: Int, presentations: Int) {
        guard let theme = themeHolding(id) else { return (0, 0) }
        let counts = presentations.filter { $0.keptTheme == nil && baseTheme(for: $0).id == theme.id }.map { p in
            p.groups.flatMap(\.slides).filter { theme.layout(of: p, slide: $0).id == id }.count
        }
        return (counts.reduce(0, +), counts.filter { $0 > 0 }.count)
    }
}

/// Which slides are picked in a list of them, the way a Mac list works: a click picks one, Command adds or takes away,
/// Shift picks everything from the last one clicked.
struct SlidePicks: Equatable {
    private(set) var ids: Set<UUID> = []
    private var anchor: UUID?

    init(_ ids: [UUID] = []) { self.ids = Set(ids); anchor = ids.first }

    mutating func click(_ id: UUID, command: Bool, shift: Bool, in order: [UUID]) {
        if shift, let a = anchor.flatMap(order.firstIndex(of:)), let b = order.firstIndex(of: id) {
            let run = Set(order[min(a, b)...max(a, b)])
            ids = command ? ids.union(run) : run
            return
        }
        if command { if ids.remove(id) == nil { ids.insert(id) } } else { ids = [id] }
        anchor = id
    }

    /// A whole group: picks it alone, or with Command or Shift adds it, or takes it away when all of it is picked.
    mutating func click(group: [UUID], adding: Bool) {
        if !adding { ids = Set(group) } else if ids.isSuperset(of: group) { ids.subtract(group) } else { ids.formUnion(group) }
        anchor = group.first ?? anchor
    }

    mutating func selectAll(_ order: [UUID]) { ids = Set(order); anchor = order.first }

    /// Forgets slides that are gone, by an undo or a change from elsewhere.
    mutating func keep(_ order: [UUID]) { ids.formIntersection(order); if let a = anchor, !order.contains(a) { anchor = nil } }
}
