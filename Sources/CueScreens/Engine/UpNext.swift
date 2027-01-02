import Foundation

// What the screens will show once Next is pressed, worked out without changing anything, for the Next monitor.

extension Live {
    /// Every layer as it will be right after a slide goes live.
    struct UpNext: Equatable {
        /// The slide that goes live; its actions can clear it again, so the layers below say what shows.
        var cue: Cue
        var slide: Cue?
        var announcement: Cue?
        var media: MediaRef?
        var canvasMedia: [UUID: MediaRef]
        var logo: Bool
        var props: Set<UUID>
        var message: LiveMessage?
        var lookID: UUID?
    }

    /// The state Next leads to: the slide after the live one, or with nothing live the first one of what the operator has
    /// selected. Nil when there is nothing to go to.
    var upNext: UpNext? {
        if slide != nil { return step(from: slide, by: 1, crossItems: true).flatMap(after) }
        guard let p = store.presentation(focusPresentationID), let first = p.ordered().first(where: { $0.slide.enabled }) else { return nil }
        return after(Cue(presentationID: p.id, index: first.index, playlistID: focusPlaylistID, itemIndex: focusItemIndex))
    }

    /// The state after `cue` goes live, by the same rules as `trigger`: a slide without media of its own keeps what is
    /// playing, overlays stay until something clears them, and the slide's own actions run.
    func after(_ cue: Cue) -> UpNext? {
        guard let p = store.presentation(cue.presentationID) else { return nil }
        let order = p.ordered()
        guard order.indices.contains(cue.index) else { return nil }
        let s = order[cue.index].slide
        var up = UpNext(cue: cue, slide: slide, announcement: announcement, media: media, canvasMedia: canvasMedia, logo: false,
                        props: props, message: message, lookID: store.show.lookID)
        if p.kind == .announcement {
            up.announcement = cue
        } else {
            if announcement != nil {
                up.announcement = nil
                // The announcement's card leaves with it.
                if let card = announcementMedia, card.showsSame(as: media) { up.media = nil }
            }
            up.slide = cue
        }
        if let m = s.media { up.play(m) }
        run(s.actions, on: &up)
        return up
    }

    /// Runs the actions that change a layer, as far as the first wait: the preview is the moment the slide goes live.
    /// Actions that jump to another slide are left out, so it stays on the slide Next goes to.
    private func run(_ actions: [Action], on up: inout UpNext) {
        // A macro starts after the actions beside it, as in `run`, and may run itself: each one counts once.
        var waiting = [actions], ran: Set<UUID> = []
        while !waiting.isEmpty {
            for a in waiting.removeFirst() {
                if case .wait = a { break }
                switch a {
                case .clearAll, .clearToLogo:
                    waiting = []                 // macros already started stop
                    up.slide = nil; up.announcement = nil; up.media = nil; up.props = []; up.message = nil
                    if a == .clearAll { up.canvasMedia = [:]; up.logo = false } else { up.logo = store.show.logo != nil }
                case .clear(let layer):
                    switch layer {
                    case .slide: up.slide = nil
                    case .announcements: up.announcement = nil
                    case .media: up.media = nil; up.canvasMedia = [:]
                    case .props: up.props = []
                    case .messages: up.message = nil
                    }
                case .macro(let id):
                    if ran.insert(id).inserted, let m = store.show.macros.first(where: { $0.id == id }) { waiting.append(m.actions) }
                case .setLook(let id): if store.look(id) != nil { up.lookID = id }
                case .showProp(let id): if store.show.props.contains(where: { $0.id == id }) { up.props.insert(id) }
                case .toggleProp(let id):
                    if up.props.contains(id) { up.props.remove(id) }
                    else if store.show.props.contains(where: { $0.id == id }) { up.props.insert(id) }
                case .showMessage(let id, let values):
                    if let def = store.show.messages.first(where: { $0.id == id }) { up.message = LiveMessage(id: id, text: def.render(values)) }
                case .hideMessage: up.message = nil
                case .playMedia(let m): up.play(m)
                case .canvasMedia(let canvas, let m): up.canvasMedia[canvas] = m
                default: break
                }
            }
        }
    }
}

extension Live.UpNext {
    /// The same file already playing carries on, so it stays the one on air.
    fileprivate mutating func play(_ m: MediaRef) {
        if m.kind != .audio, !m.showsSame(as: media) { media = m }
    }

    /// What a screen's media layer shows then, from its canvas when it is on one.
    @MainActor func shownMedia(_ look: ScreenLook, canvas: MediaCanvas?) -> MediaRef? {
        guard look.layers.contains(.media) else { return nil }
        let main = media ?? (logo ? Store.shared.show.logo : nil)
        guard let canvas else { return main }
        return canvasMedia[canvas.id] ?? (canvas.followsMain ? main : nil)
    }

    /// The look a screen has then, as `Store.liveLook` works it out for now.
    @MainActor func look(for screenID: UUID?) -> ScreenLook {
        let store = Store.shared
        guard let screenID else { return ScreenLook() }
        var l = (store.look(lookID) ?? store.currentLook).look(for: screenID)
        if l.songsWordsOnly, store.presentation(slide?.presentationID)?.kind == .song { l.layers.remove(.media) }
        return l
    }
}
