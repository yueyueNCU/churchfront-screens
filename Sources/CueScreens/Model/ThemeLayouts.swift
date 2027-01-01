import Foundation

// A theme can have more than one layout: a title page, a verse in two languages, words over a picture. The theme itself
// is the first one, its main layout, so a theme made before layouts is a theme with one. The others are in
// `Theme.layouts`, each a whole theme of its own. A presentation picks the layout its slides use, and a slide can pick
// another.
//
// What a slide is drawn with is its layout on its own (`Store.theme(for:slide:)`): a theme without `layouts`, which
// everything that takes a theme can use as it is. It has the layout's `id`, so a change goes back to the right layout,
// the theme's `name`, which is what people know it by, and the layout's name in `layoutName`.

extension Theme {
    /// The main layout on its own.
    private var mainLayout: Theme {
        var t = self
        t.layouts = []
        return t
    }

    private func onItsOwn(_ l: Theme) -> Theme {
        var t = l
        t.layoutName = l.name; t.name = name; t.layouts = []
        return t
    }

    /// Every layout on its own, the main one first.
    var allLayouts: [Theme] { [mainLayout] + layouts.map(onItsOwn) }

    /// The layout with an id, on its own. The theme's own id is its main layout's. Nil when the theme doesn't have it.
    func layout(_ id: UUID?) -> Theme? {
        guard let id else { return nil }
        return id == self.id ? mainLayout : layouts.first { $0.id == id }.map(onItsOwn)
    }

    /// The layout with a name, on its own. Names match as text box names do, and a layout without one matches none.
    func layout(named name: String) -> Theme? {
        let k = TextBoxNames.key(name)
        guard !k.isEmpty else { return nil }
        if TextBoxNames.key(layoutName) == k { return mainLayout }
        return layouts.first { TextBoxNames.key($0.name) == k }.map(onItsOwn)
    }

    /// The layout a slide uses: its own pick, else its presentation's, else the main one. A pick this theme doesn't have,
    /// left from another theme or a deleted layout, is passed over.
    func layout(of p: Presentation, slide s: Slide?) -> Theme { layout(s?.layoutID) ?? layout(p.layoutID) ?? mainLayout }

    /// The layout to use in place of one of another theme's: the one with the same name, else the main one. When it is
    /// this theme's own, that one.
    func layout(inPlaceOf other: Theme) -> Theme { layout(other.id) ?? layout(named: other.layoutName) ?? mainLayout }

    /// Changes every layout, the main one included.
    mutating func eachLayout(_ change: (inout Theme) throws -> Void) rethrows {
        try change(&self)
        for i in layouts.indices { try change(&layouts[i]) }
    }

    /// What is stored has no layouts inside a layout, and no two with the same id, or a pick could mean either.
    mutating func tidyLayouts() {
        var seen: Set<UUID> = [id]
        for i in layouts.indices {
            layouts[i].layouts = []
            if !seen.insert(layouts[i].id).inserted { layouts[i].id = UUID(); seen.insert(layouts[i].id) }
        }
    }

    /// A copy to keep beside this theme: it and its layouts get ids of their own.
    func copied(as name: String) -> Theme {
        var t = self
        t.name = name
        t.eachLayout { $0.id = UUID() }
        return t
    }

    /// The paths of the pictures and videos behind its layouts.
    mutating func mapPaths(_ f: (String) -> String) { eachLayout { $0.media.mapPaths(f) } }
}

extension Presentation {
    /// Points its layout picks at the same layouts of a copy of its theme, which has them in the same order.
    mutating func moveLayoutPicks(from old: Theme, to new: Theme) {
        let ids = Dictionary(zip([old.id] + old.layouts.map(\.id), [new.id] + new.layouts.map(\.id)), uniquingKeysWith: { a, _ in a })
        func moved(_ id: UUID?) -> UUID? { id.map { ids[$0] ?? $0 } }
        layoutID = moved(layoutID)
        keptTheme?.eachLayout { $0.id = moved($0.id) ?? $0.id }
        for g in groups.indices { for s in groups[g].slides.indices { groups[g].slides[s].layoutID = moved(groups[g].slides[s].layoutID) } }
    }
}

extension Store {
    /// The layout a slide is drawn with, with its presentation's build. Without a slide, the one the presentation's
    /// slides use unless they pick another.
    func theme(for p: Presentation, slide s: Slide?) -> Theme { withBuild(baseTheme(for: p, slide: s), of: p) }

    /// The same as it is stored, before the presentation's build is put on it.
    func baseTheme(for p: Presentation, slide s: Slide?) -> Theme { baseTheme(for: p).layout(of: p, slide: s) }

    /// The theme a layout is in. A theme's own id finds the theme.
    func themeHolding(_ layout: UUID) -> Theme? {
        theme(layout) ?? show.themes.first { $0.layouts.contains { $0.id == layout } }
    }

    /// Changes one layout of a theme where it is stored: the theme itself for its own id.
    func editLayout(_ id: UUID, of theme: UUID, _ change: (inout Theme) -> Void) {
        editShow { s in
            guard let t = s.themes.firstIndex(where: { $0.id == theme }) else { return }
            if id == theme { change(&s.themes[t]) }
            else if let l = s.themes[t].layouts.firstIndex(where: { $0.id == id }) { change(&s.themes[t].layouts[l]) }
        }
    }
}
