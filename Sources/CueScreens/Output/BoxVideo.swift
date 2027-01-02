import SwiftUI
import AVFoundation
import CoreImage

// Videos inside a box, for the video outputs: another screen, the current slide or a clip shown in an object or a
// stage item. The outputs draw words and boxes with `ImageRenderer`, which can't draw a player, so the newest frame
// of each video is drawn as a picture and the output draws again thirty times a second while one plays.

/// The newest frames of what is playing, as pictures.
@MainActor
enum BoxVideo {
    /// Media that moves by itself.
    nonisolated static func moves(_ m: MediaRef) -> Bool { m.kind == .video || FillFeeds.isFeed(m) }

    /// The main media layer's frame. A video that has no frame yet leaves the one before it up, so a change never
    /// flashes black.
    static func main(_ m: MediaRef) -> CGImage? {
        switch m.kind {
        case .video:
            let deck = MediaDeck.shared, now = CACurrentMediaTime()
            guard let slot = deck.slotIfShowing(m) else { return nil }
            return picture(slot.feed.frame(hostTime: now) ?? deck.slots.first { $0 !== slot }?.feed.frame(hostTime: now))
        case .camera: return picture(CameraFeed.shared.frame())
        case .ndi: return picture(NDIFeed.shared.frame())
        case .window: return picture(WindowFeed.shared.frame())
        default: return nil
        }
    }

    /// The frame of a clip a canvas plays on its own.
    static func canvas(_ m: MediaRef) -> CGImage? {
        m.kind == .video ? picture(CanvasPlayers.shared.frame(m.path, hostTime: CACurrentMediaTime())) : main(m)
    }

    /// The frame of a video placed in a box, which the output holds while it shows it.
    static func placed(_ m: MediaRef) -> CGImage? {
        picture(ElementPlayers.shared.feed(m)?.frame(hostTime: CACurrentMediaTime()))
    }

    /// The last few pictures made, so two boxes or two outputs showing one frame convert it once. Each keeps its
    /// buffer, so the player can't put a new frame in it meanwhile.
    private static var made: [(buffer: CVPixelBuffer, image: CGImage)] = []

    private static func picture(_ buffer: CVPixelBuffer?) -> CGImage? {
        guard let buffer else { return nil }
        if let hit = made.first(where: { $0.buffer === buffer }) { return hit.image }
        var img = CIImage(cvPixelBuffer: buffer)
        // A 4K clip is made no larger than the canvas.
        let s = canvasSize.width / max(1, img.extent.width)
        if s < 1 { img = img.transformed(by: CGAffineTransform(scaleX: s, y: s)) }
        guard let cg = FrameCompositor.context.createCGImage(img, from: img.extent.integral, format: .BGRA8, colorSpace: FrameCompositor.sRGB) else { return nil }
        made.append((buffer, cg))
        if made.count > 3 { made.removeFirst() }
        return cg
    }
}

/// What the boxes on an output need: the videos and live sources to keep running, and whether anything in them moves.
@MainActor
struct BoxContents {
    var videos: [(media: MediaRef, size: CGSize)] = []
    var feeds: [MediaRef] = []
    var moves = false

    /// An audience screen's own objects. The videos placed on its slides are left to the output, which lays them in itself.
    static func of(_ s: OverlaySnapshot) -> BoxContents {
        var out = BoxContents()
        out.add(s, depth: 0)
        return out
    }

    /// A stage layout's items.
    static func of(_ layout: StageLayout) -> BoxContents {
        var out = BoxContents()
        out.add(layout, depth: 0)
        return out
    }

    private mutating func add(_ s: OverlaySnapshot, depth: Int) {
        let slides = [s.slide, s.announcement].compactMap { $0 }.flatMap(\.slide.elements)
        let props = s.props.flatMap(\.elements)
        for e in slides + props { add(source: e.source, box: e.box, depth: depth) }
        for e in (depth > 0 ? slides : []) + props where e.kind == .media {
            if let m = e.media, m.kind == .video { add(video: m, e.box) }
        }
        feeds += s.feeds
        if !s.feeds.isEmpty { moves = true }
        if depth > 0, let until = s.movingUntil, until > Date() { moves = true }
    }

    private mutating func add(_ layout: StageLayout, depth: Int) {
        for item in layout.items {
            switch item.kind {
            case .screen: add(source: item.screenID.map { .screen($0) }, box: item.box, depth: depth)
            case .currentSlide: add(source: .currentSlide, box: item.box, depth: depth)
            default: if item.scrolls { moves = true }
            }
        }
    }

    private mutating func add(video m: MediaRef, _ box: Box) {
        videos.append((m, CGSize(width: box.w, height: box.h)))
        moves = true
    }

    private mutating func add(source: FillSource?, box: Box, depth: Int) {
        let live = Live.shared, store = Store.shared
        switch source {
        case .media(let m)?:
            if m.kind == .video { add(video: m, box) }
        case .currentSlide?:
            if let m = live.currentSlide?.slide.media, live.playing(m) != nil { moves = true }
        case .screen(let id)?:
            // One screen inside another, at most two deep, as `FillSourceView` draws them.
            guard depth < 2, let screen = store.show.screens.first(where: { $0.id == id }) else { return }
            if screen.role == .stage {
                if let l = store.stageLayout(store.stageLayoutID(for: screen)) ?? store.show.stageLayouts.first { add(l, depth: depth + 1) }
            } else {
                if let m = live.shownMedia(onScreen: id), BoxVideo.moves(m) { moves = true }
                add(OverlaySnapshot.take(screenID: id), depth: depth + 1)
            }
        default: break
        }
    }
}

extension Live {
    /// What a screen's media layer shows, following its look and its canvas.
    func shownMedia(onScreen id: UUID) -> MediaRef? {
        let store = Store.shared
        guard store.liveLook(for: id).layers.contains(.media) else { return nil }
        if let c = store.mediaCanvas(forScreen: id) { return media(onCanvas: c) }
        return media ?? (logo ? store.show.logo : nil)
    }

    /// The main media layer's video or live source, when it is the one a slide fires.
    func playing(_ m: MediaRef) -> MediaRef? {
        guard BoxVideo.moves(m), let now = media, now.showsSame(as: m) else { return nil }
        return now
    }
}

/// A screen's media layer inside a box on a video output: a picture or color as it is, anything that moves as its
/// newest frame, and only its slice when the screen is part of a canvas.
struct BoxMediaLayer: View {
    var screenID: UUID
    @State private var live = Live.shared
    @State private var store = Store.shared

    var body: some View {
        if let m = live.shownMedia(onScreen: screenID) {
            if let canvas = store.mediaCanvas(forScreen: screenID) {
                let part = store.show.screens.first { $0.id == screenID }?.canvasPart ?? CanvasPart()
                let w = canvasSize.width / max(0.01, part.w), h = canvasSize.height / max(0.01, part.h)
                picture(m, own: live.canvasMedia[canvas.id] != nil, CGSize(width: w, height: h))
                    .offset(x: -part.x * w, y: -part.y * h)
                    .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
                    .clipped()
            } else if BoxVideo.moves(m), BoxVideo.main(m) != nil {
                picture(m, own: false, canvasSize)
            } else {
                OverlayMediaView(media: m)      // a picture, a color, or a video logo as its still
            }
        }
    }

    @ViewBuilder private func picture(_ m: MediaRef, own: Bool, _ size: CGSize) -> some View {
        if BoxVideo.moves(m) {
            if let cg = own ? BoxVideo.canvas(m) : BoxVideo.main(m) { BoxFrame(image: cg, size: size, fit: m.kind == .window) }
        } else if m.kind == .color {
            (RGBA(hex: m.path) ?? .black).color.frame(width: size.width, height: size.height)
        } else if m.kind == .image, let img = ImageCache.shared.image(m.path) {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: size.width, height: size.height).clipped()
        }
    }
}

/// One frame filling a box, or fitted inside it.
struct BoxFrame: View {
    var image: CGImage
    var size: CGSize
    var fit = false

    var body: some View {
        Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            .frame(width: size.width, height: size.height).clipped()
    }
}

/// The video or live source the current slide fired, playing, on the canvas.
struct PlayingSlideMedia: View {
    var media: MediaRef
    @Environment(\.buildNow) private var outputFrame

    var body: some View {
        if outputFrame == nil {
            MediaLayerView(media: media)
        } else if let cg = BoxVideo.main(media) {
            BoxFrame(image: cg, size: canvasSize, fit: media.kind == .window)
        } else {
            OverlayMediaView(media: media)
        }
    }
}
