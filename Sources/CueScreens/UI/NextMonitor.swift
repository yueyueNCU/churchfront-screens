import SwiftUI

/// The Next monitor: the main screen as it will look once Next is pressed, with the background that carries on, the
/// overlays and the look. Drawn finished and still, apart from media that is already playing.
struct NextMonitor: View {
    var up: Live.UpNext
    /// The screen it stands for, the one Program shows; nil with no screen to show.
    var screenID: UUID?
    private var store: Store { Store.shared }
    private var live: Live { Live.shared }

    var body: some View {
        let look = up.look(for: screenID)
        let canvas = store.mediaCanvas(forScreen: screenID)
        let media = up.shownMedia(look, canvas: canvas)
        ZStack {
            Color.black
            if let media { CanvasCover { background(media, canvas: canvas) } }
            CanvasFit(background: .clear) {
                ZStack(alignment: .topLeading) {
                    if look.layers.contains(.slide), let ps = live.playSlide(up.slide), let p = live.presentation(for: up.slide) {
                        words(ps.slide, of: p, look: look, overMedia: media != nil)
                    }
                    if look.layers.contains(.announcements), let ps = live.playSlide(up.announcement), let p = live.presentation(for: up.announcement) {
                        SlideCanvas(slide: ps.slide, theme: store.theme(for: p, slide: ps.slide), drawThemeBackground: media == nil)
                    }
                    ForEach(live.shownProps(look, up: up.props, on: up.slide)) { prop in
                        ForEach(prop.elements) { e in ElementView(element: e, theme: store.defaultTheme, useThemeBox: false) }
                    }
                    if look.layers.contains(.messages), let m = up.message, let def = store.show.messages.first(where: { $0.id == m.id }) {
                        ElementView(element: SlideElement(text: live.text(of: m, on: up.slide), box: def.box, style: def.style, fill: def.fill),
                                    theme: store.defaultTheme, useThemeBox: false)
                    }
                }
                .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
            }
        }
        .environment(\.screenContext, screenID)
    }

    @ViewBuilder private func words(_ s: Slide, of p: Presentation, look: ScreenLook, overMedia: Bool) -> some View {
        if let lt = store.show.lowerThirds.first(where: { $0.id == look.lowerThirdID }) {
            if let shown = store.shown(s, of: p, in: lt, start: nil) { LowerThirdView(design: lt, lines: shown.lines) }
        } else if let shown = store.shown(s, of: p, look: look) {
            SlideCanvas(slide: shown.slide, theme: shown.theme, drawThemeBackground: !overMedia)
        }
    }

    /// Media that carries on is the picture on air. Media still to come is a still: starting a video or camera only to
    /// preview it would cost the Mac that is running the screens.
    @ViewBuilder private func background(_ m: MediaRef, canvas: MediaCanvas?) -> some View {
        let part = store.show.screens.first { $0.id == screenID }?.canvasPart ?? CanvasPart()
        let own = canvas.map { up.canvasMedia[$0.id] != nil } ?? false
        let onAir = canvas.map { live.media(onCanvas: $0) } ?? live.media
        if m.showsSame(as: onAir) || m.kind == .image || m.kind == .color {
            if let canvas { CanvasPartView(media: m, canvas: canvas, part: part, ownMedia: own) } else { MediaLayerView(media: m) }
        } else if canvas != nil {
            let w = canvasSize.width / max(0.01, part.w), h = canvasSize.height / max(0.01, part.h)
            SlideMediaStill(media: m)
                .scaleEffect(max(w / canvasSize.width, h / canvasSize.height))
                .frame(width: w, height: h).clipped()
                .offset(x: -part.x * w, y: -part.y * h)
                .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        } else {
            SlideMediaStill(media: m)
        }
    }
}
