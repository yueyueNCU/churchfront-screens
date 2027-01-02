import Foundation

// Overlays with words that come from the slide on screen, such as {title}: one overlay shows the name of whichever song is live.

extension Live {
    /// The overlays a screen shows, with those words filled in. With no slide on screen they are left out.
    ///
    /// As with a slide's own texts, a screen with a theme or lower third of its own leaves out text that only fills itself in,
    /// unless the theme has a text box with its name. An overlay with no words left goes with it.
    func shownProps(_ look: ScreenLook) -> [Prop] { shownProps(look, up: props, on: slide) }

    /// The same for other overlays over another slide, such as those Next leads to.
    func shownProps(_ look: ScreenLook, up props: Set<UUID>, on slide: Cue?) -> [Prop] {
        guard look.layers.contains(.props), !props.isEmpty else { return [] }
        let replaced = look.themeID != nil || look.lowerThirdID != nil
        return store.show.props.filter { props.contains($0.id) }.compactMap { prop in
            guard let filled = filled(prop, on: slide) else { return prop }
            var p = filled
            if replaced {
                let theme = look.lowerThirdID == nil ? store.theme(presentation(for: slide)?.streamThemeID) ?? store.theme(look.themeID) : nil
                p.elements.removeAll { e in
                    e.fillsIn == true && (TextBoxNames.key(e.name).isEmpty || theme?.allLayouts.contains { $0.slot(e.name) != nil } != true)
                }
            }
            return p.elements.contains { $0.kind == .text } ? p : nil
        }
    }

    /// A prop filled in from a slide; nil when it has nothing to fill in.
    private func filled(_ prop: Prop, on slide: Cue?) -> Prop? {
        func fills(_ e: SlideElement) -> Bool { e.kind == .text && SlideFacts.removed(from: e.text) != e.text }
        guard prop.elements.contains(where: fills) else { return nil }
        var p = prop
        if let cue = slide, let on = presentation(for: cue) {
            let words = Slide(elements: prop.elements)
            var facts = store.facts(of: on, index: cue.index, count: on.ordered().count, playlist: cue.playlistID, item: cue.itemIndex)
            facts.next = store.nextTexts(after: cue, for: words)
            p.elements = facts.fill(words).elements
        } else {
            p.elements.removeAll(where: fills)
        }
        return p
    }

    /// For a picture of an overlay in a list: what is on screen now, or an example.
    func preview(_ prop: Prop) -> Prop {
        if slide != nil { return filled(prop, on: slide) ?? prop }
        var p = prop
        p.elements = SlideFacts.sample.fill(Slide(elements: prop.elements)).elements
        return p
    }
}
