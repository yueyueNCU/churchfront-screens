#if DEBUG
import AppKit
import SwiftUI

/// The Next monitor: what it works out is what the screens show once the slide goes live.
@MainActor
enum UpNextSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared, show = store.show, before = Set(store.presentations.map(\.id))
        let was = (live.slide, live.announcement, live.media, live.props, live.message)
        let focus = (live.focusPresentationID, live.focusPlaylistID, live.focusItemIndex)
        defer {
            store.editShow { $0 = show }
            (live.slide, live.announcement, live.media, live.props, live.message) = was
            (live.focusPresentationID, live.focusPlaylistID, live.focusItemIndex) = focus
            for p in store.presentations where !before.contains(p.id) { store.delete(p.id) }
        }
        let red = MediaRef(path: "#FF0000", kind: .color), blue = MediaRef(path: "#0000FF", kind: .color)
        let title = Prop(name: "Next title", elements: [.init(text: "{title} {slide}")]), other = Prop(name: "Next other", elements: [.init(text: "Up")])
        let late = Macro(name: "Next late", actions: [.showProp(other.id), .wait(5), .clear(.media)])
        let words = Look(name: "Next words", screens: Dictionary(uniqueKeysWithValues: show.screens.map { ($0.id, ScreenLook(layers: [.slide])) }))
        store.editShow { $0.props += [title, other]; $0.macros.append(late); $0.looks.append(words) }

        func slide(_ text: String, _ media: MediaRef? = nil, _ actions: [Action] = []) -> Slide {
            var s = Slide.text(text); s.media = media; s.actions = actions; return s
        }
        let p = Presentation(name: "Next Song", groups: [SlideGroup(name: "Verse", color: .refresh, slides: [
            slide("one", red), slide("two"), slide("three", blue), slide("four", nil, [.clear(.props), .macro(late.id)]),
            slide("five", nil, [.clear(.media), .setLook(words.id)]), slide("six", nil, [.clearAll, .showProp(title.id)]),
        ])])
        store.update(p)
        live.announcement = nil; live.media = nil; live.props = []; live.message = nil
        live.slide = nil; live.focusPresentationID = p.id; live.focusPlaylistID = nil; live.focusItemIndex = nil
        check("upnext.nothingLive", live.upNext?.slide?.index == 0 && live.upNext?.media == red)

        live.slide = .init(presentationID: p.id, index: 0); live.media = red; live.props = [title.id]
        let second = live.upNext
        check("upnext.backgroundCarriesOn", second?.slide?.index == 1 && second?.media == red)
        check("upnext.overlayFollows", second.map { live.shownProps(ScreenLook(), up: $0.props, on: $0.slide).first?.elements.first?.text } == "Next Song 2")
        check("upnext.changesNothing", live.slide?.index == 0 && live.media == red && live.props == [title.id])
        check("upnext.pictureHasBackground", second.map { corner(NextMonitor(up: $0)) }.map { $0.redComponent > 0.8 && $0.blueComponent < 0.3 } == true)

        func after(_ i: Int) -> Live.UpNext? { live.after(.init(presentationID: p.id, index: i)) }
        check("upnext.ownMedia", after(2)?.media == blue)
        check("upnext.actions", after(3)?.props == [other.id])
        check("upnext.stopsAtWait", after(3)?.media == red)
        let fifth = after(4)
        check("upnext.clearsMedia", fifth != nil && fifth?.media == nil)
        check("upnext.look", fifth?.look(for: show.screens.first?.id).layers == [.slide])
        let sixth = after(5)
        check("upnext.clearAll", sixth != nil && sixth?.slide == nil && sixth?.media == nil && sixth?.props == [title.id])
        live.slide = .init(presentationID: p.id, index: 5)
        check("upnext.nothingNext", live.upNext == nil)
    }

    /// The colour in the corner of the picture, where there are no words.
    private static func corner(_ v: some View) -> NSColor {
        let r = ImageRenderer(content: v.frame(width: 320, height: 180))
        guard let cg = r.cgImage else { return .black }
        return NSBitmapImageRep(cgImage: cg).colorAt(x: 6, y: 6)?.usingColorSpace(.sRGB) ?? .black
    }
}
#endif
