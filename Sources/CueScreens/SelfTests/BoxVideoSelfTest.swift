// Videos inside boxes on the video outputs. Debug builds only.
#if DEBUG
import AppKit
import AVFoundation
import CoreImage
import SwiftUI

/// CUESCREENS_BOXVIDEOTEST=<out.json>, and part of the main suite: a clip that turns from red to blue and back plays as
/// a slide's background, and the frames an output sends are read where a box shows it. Both colors must come by.
/// CUESCREENS_BOXVIDEOPICTURES=<folder> also saves one frame of each.
@MainActor
enum BoxVideoSelfTest {
    static func runIfAsked() {
        guard let out = ProcessInfo.processInfo.environment["CUESCREENS_BOXVIDEOTEST"] else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            var r: [String: Any] = [:]
            await run { r[$0] = $1 }
            r["milliseconds"] = cost
            r["failed"] = r.filter { ($0.value as? Bool) == false }.map(\.key).sorted()
            if let d = try? JSONSerialization.data(withJSONObject: r, options: [.prettyPrinted, .sortedKeys]) { try? d.write(to: URL(fileURLWithPath: out)) }
            NSApp.terminate(nil)
        }
    }

    /// Main thread time for one drawing of each output, in milliseconds.
    private static var cost: [String: Double] = [:]

    static func run(_ check: (String, Bool) -> Void) async {
        let store = Store.shared, live = Live.shared
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("box-video-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: clip) }
        guard await makeClip(clip) else { check("boxVideo.clip", false); return }

        let keep = (store.show.screens, store.show.looks, store.show.lookID, store.show.props, store.show.stageLayouts, store.show.themes)
        var theme = store.defaultTheme
        theme.id = UUID(); theme.name = "Box video"; theme.background = RGBA(r: 0, g: 1, b: 0)      // would cover the clip if drawn
        let front = ScreenConfig(name: "Box Front", role: .audience), stream = ScreenConfig(name: "Box Stream", role: .audience)
        // The box is the left half's middle; the words of the slide sit in the box's top left corner.
        let box = Box(x: 100, y: 200, w: 960, h: 540)
        let layoutScreen = StageLayout(name: "Box screen", items: [{ var i = StageItem(kind: .screen, box: box); i.screenID = front.id; return i }()])
        let layoutSlide = StageLayout(name: "Box slide", items: [StageItem(kind: .currentSlide, box: box)])
        let stageA = ScreenConfig(name: "Box Stage A", role: .stage, stageLayoutID: layoutScreen.id)
        let stageB = ScreenConfig(name: "Box Stage B", role: .stage, stageLayoutID: layoutSlide.id)
        func prop(_ name: String, _ source: FillSource) -> Prop {
            var e = SlideElement(text: ""); e.kind = .shape; e.box = box; e.source = source
            return Prop(name: name, elements: [e])
        }
        let other = MediaRef(path: clip.path, kind: .video, muted: true)
        let props = [prop("Box of a screen", .screen(front.id)), prop("Box of the slide", .currentSlide), prop("Box of a clip", .media(other))]
        var look = Look(name: "Box video")
        look.screens[front.id] = ScreenLook(layers: [.media, .slide])
        look.screens[stream.id] = ScreenLook(layers: [.props])
        store.editShow {
            $0.themes.append(theme); $0.screens += [front, stream, stageA, stageB]; $0.props += props
            $0.stageLayouts += [layoutScreen, layoutSlide]; $0.looks.append(look); $0.lookID = look.id
        }
        var mark = SlideElement(text: ""); mark.kind = .shape; mark.box = Box(x: 0, y: 0, w: 400, h: 200); mark.fill = .white
        var slide = Slide(elements: [mark])
        slide.media = MediaRef(path: clip.path, kind: .video, muted: true)
        var p = Presentation(name: "Box video", kind: .other, groups: [SlideGroup(name: "Part", color: .black, slides: [slide])])
        p.themeID = theme.id
        store.update(p)
        live.perform(.clearAll)
        defer {
            live.perform(.clearAll); store.delete(p.id)
            store.editShow { $0.screens = keep.0; $0.looks = keep.1; $0.lookID = keep.2; $0.props = keep.3; $0.stageLayouts = keep.4; $0.themes = keep.5 }
        }
        live.trigger(Live.Cue(presentationID: p.id, index: 0, playlistID: nil, itemIndex: nil))

        func watch(_ name: String, _ screen: ScreenConfig, showing: Prop? = nil, keying: Bool = false) async {
            live.props = showing.map { [$0.id] } ?? []
            let c = FrameCompositor(screenID: screen.id, width: 1920, height: 1080, frameRate: 30, keying: keying)
            c.start()
            defer { c.stop(); live.props = [] }
            var red = false, blue = false, outside = true, words = true
            let begin = Date()
            try? await Task.sleep(nanoseconds: 400_000_000)
            while Date().timeIntervalSince(begin) < 2.4, !(red && blue) {
                if let pb = c.renderFrame() {
                    let m = pixel(pb, 580, 470)
                    if m[0] > 150 && m[2] < 90 { red = true }
                    if m[2] > 150 && m[0] < 90 { blue = true }
                    if pixel(pb, 1500, 900).contains(where: { $0 > 40 }) { outside = false }
                    if pixel(pb, 180, 240).contains(where: { $0 < 200 }) { words = false }
                    save(pb, name)
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            let t = Date()
            for _ in 0..<10 { c.refreshOverlay() }
            cost[name] = Date().timeIntervalSince(t) * 100
            check("boxVideo.\(name).plays", red && blue)
            check("boxVideo.\(name).staysInside", outside)
            if name != "clip" { check("boxVideo.\(name).wordsOnTop", words) }
        }
        await watch("screen", stream, showing: props[0])
        await watch("screenAlpha", stream, showing: props[0], keying: true)
        await watch("slide", stream, showing: props[1])
        await watch("clip", stream, showing: props[2])
        await watch("stageScreen", stageA)
        await watch("stageSlide", stageB)
        check("boxVideo.stage.moves", BoxContents.of(layoutScreen).moves && BoxContents.of(layoutSlide).moves)
        live.perform(.clearAll)
        try? await Task.sleep(nanoseconds: 200_000_000)
        check("boxVideo.stage.rests", !BoxContents.of(layoutScreen).moves && !BoxContents.of(layoutSlide).moves)
        let c = FrameCompositor(screenID: stageA.id, width: 1920, height: 1080, frameRate: 30, keying: false)
        c.refreshOverlay()
        check("boxVideo.stage.cleared", c.renderFrame().map { pixel($0, 580, 470).allSatisfy { $0 < 40 } } == true)
    }

    private static func pixel(_ pb: CVPixelBuffer, _ x: Int, _ y: Int) -> [Int] {
        CVPixelBufferLockBaseAddress(pb, .readOnly); defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let p = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self) + y * CVPixelBufferGetBytesPerRow(pb) + x * 4
        return [Int(p[2]), Int(p[1]), Int(p[0])]
    }

    private static func save(_ pb: CVPixelBuffer, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["CUESCREENS_BOXVIDEOPICTURES"] else { return }
        let ci = CIImage(cvPixelBuffer: pb)
        guard let cg = FrameCompositor.context.createCGImage(ci, from: ci.extent) else { return }
        try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    /// Two seconds at 1080p: red and blue by turns, half a second each.
    private static func makeClip(_ url: URL) async -> Bool {
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let size = [kCVPixelBufferWidthKey as String: 1920, kCVPixelBufferHeightKey as String: 1080]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1920, AVVideoHeightKey: 1080])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes:
            size.merging([kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA), kCVPixelBufferMetalCompatibilityKey as String: 1]) { a, _ in a })
        w.add(input)
        guard w.startWriting() else { return false }
        w.startSession(atSourceTime: .zero)
        for f in 0..<60 {
            while !input.isReadyForMoreMediaData { try? await Task.sleep(nanoseconds: 5_000_000) }
            var pb: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb) == kCVReturnSuccess, let pb else { return false }
            let color = (f / 15) % 2 == 0 ? CIColor(red: 1, green: 0, blue: 0) : CIColor(red: 0, green: 0, blue: 1)
            FrameCompositor.context.render(CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 1920, height: 1080)), to: pb)
            guard adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 30)) else { return false }
        }
        input.markAsFinished()
        await w.finishWriting()
        return w.status == .completed
    }
}
#endif
