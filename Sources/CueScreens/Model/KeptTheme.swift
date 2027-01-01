import Foundation

// A presentation that is given a theme keeps a copy of it, so a theme changed later for another song doesn't change the
// ones already made. The copy is the theme's main layout and the layouts the presentation uses (`Presentation.keptTheme`),
// under the theme's own ids. The other layouts are still offered from the theme, and one is copied as it is when it is
// picked. Taking the theme again brings the copy up to date, and only when asked.
//
// A presentation that was never given a theme has no copy: it follows its type's.

extension Presentation {
    /// The layouts picked by it and by its slides.
    var layoutPicks: Set<UUID> { Set([layoutID].compactMap { $0 } + groups.flatMap(\.slides).compactMap(\.layoutID)) }

    /// Its copy of the theme it is set to.
    fileprivate var ownTheme: Theme? { keptTheme.flatMap { $0.id == themeID ? $0 : nil } }
}

extension Store {
    /// Makes sure a presentation has its copy, with every layout it uses in it and no others. What is in it stays as it is,
    /// or with `again` becomes what the theme is now. A theme or layout that has been deleted lives on in the copy.
    func keepTheme(in p: inout Presentation, again: Bool = false) {
        let had = p.ownTheme, here = theme(p.themeID)
        guard var kept = again ? here ?? had : had ?? here else { p.keptTheme = nil; return }
        let (first, second) = again ? (here, had) : (had, here)
        let used = p.layoutPicks, order = (here?.layouts ?? []).map(\.id) + (had?.layouts ?? []).map(\.id)
        var seen = Set<UUID>()
        kept.layouts = order.filter { used.contains($0) && seen.insert($0).inserted }
            .compactMap { id in first?.layouts.first { $0.id == id } ?? second?.layouts.first { $0.id == id } }
        kept.name = here?.name ?? kept.name
        p.keptTheme = kept
    }

    /// The theme as a presentation has it: its copy, and after that what else the theme offers now. Nil when it has none.
    func keptTheme(of p: Presentation) -> Theme? {
        guard var t = p.ownTheme else { return nil }
        guard let here = theme(t.id) else { return t }
        let kept = t.layouts
        t.name = here.name
        t.layouts = here.layouts.map { l in kept.first { $0.id == l.id } ?? l } + kept.filter { k in !here.layouts.contains { $0.id == k.id } }
        return t
    }

    /// The theme has been changed since the presentation took it, in a layout the presentation uses.
    func themeHasChanged(since p: Presentation) -> Bool {
        guard let kept = p.ownTheme, theme(kept.id) != nil else { return false }
        var now = p
        keepTheme(in: &now, again: true)
        return now.keptTheme?.layouts != kept.layouts || now.keptTheme?.allLayouts[0] != kept.named(now.keptTheme?.name ?? "").allLayouts[0]
    }

    /// The presentations set to a theme, and the ones of them it has been changed since.
    func presentations(setTo theme: UUID) -> (all: [Presentation], behind: [Presentation]) {
        let all = presentations.filter { $0.themeID == theme }
        return (all, all.filter(themeHasChanged))
    }
}

extension Theme {
    fileprivate func named(_ name: String) -> Theme { var t = self; t.name = name; return t }

    /// Gives a text box another name in every layout. False when none has it.
    @discardableResult
    mutating func renameBox(_ old: String, to new: String) -> Bool {
        let k = TextBoxNames.key(old), before = self
        eachLayout { t in
            if TextBoxNames.key(t.boxName) == k { t.boxName = new }
            for j in t.boxes.indices where TextBoxNames.key(t.boxes[j].name) == k { t.boxes[j].name = new }
            for j in t.boxes.indices { t.boxes[j].autoText = t.boxes[j].autoText.renamingNext(old, to: new) }
            for j in t.languageOrder.indices where TextBoxNames.key(t.languageOrder[j]) == k { t.languageOrder[j] = new }
        }
        return self != before
    }
}
