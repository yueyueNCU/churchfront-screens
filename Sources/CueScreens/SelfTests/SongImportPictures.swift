// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// CUESCREENS_SONGIMPORTSHOTS=<dir> with CUESCREENS_SONGIMPORT_FROM=<workspace> and CUESCREENS_SONGIMPORT_KINDS=<library=type,…>
/// (with CUESCREENS_TOOLTEST, on a throwaway library): brings those libraries in, those in CUESCREENS_SONGIMPORT_KEEP=<library,…>
/// as Library folders, draws the import window before and after,
/// the slides of every CUESCREENS_SONGIMPORT_EVERY-th presentation (20), and the screens along CUESCREENS_SONGIMPORT_WALK, to look at.
@MainActor
enum SongImportPictures {
    static func run(_ dir: URL) async -> [String: Any] {
        let env = ProcessInfo.processInfo.environment
        guard let from = env["CUESCREENS_SONGIMPORT_FROM"] else { return [:] }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let folder = URL(fileURLWithPath: from), folders = ProPresenterSongs.folders(in: folder)
        var kinds: [String: PresentationKind] = [:]
        for pair in (env["CUESCREENS_SONGIMPORT_KINDS"] ?? "").split(separator: ",").map({ $0.split(separator: "=").map(String.init) }) where pair.count == 2 {
            if let f = folders.first(where: { $0.name == pair[0].precomposedStringWithCanonicalMapping }) { kinds[f.id] = PresentationKind(rawValue: pair[1]) }
        }
        let keepNames = Set((env["CUESCREENS_SONGIMPORT_KEEP"] ?? "").split(separator: ",").map { String($0).precomposedStringWithCanonicalMapping })
        let keeping = Set(folders.filter { keepNames.contains($0.name) }.map(\.id))
        func draw(_ view: some View, _ size: NSSize, wait: Double, to name: String) async {
            let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: 60, y: 60), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: view.preferredColorScheme(.dark))
            w.orderFront(nil)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            if let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name))
            }
            w.close()
        }
        await draw(SongImportSheet(folder: folder, kinds: kinds, keeping: keeping), NSSize(width: 760, height: 640), wait: 1.5, to: "choose.png")
        let start = Date()
        let r = await ProPresenterSongs.add(folders.compactMap { f in kinds[f.id].map { (f, $0) } }, updating: false, keeping: keeping)
        let seconds = Date().timeIntervalSince(start)
        await draw(SongImportSheet(folder: folder, report: r), NSSize(width: 760, height: 640), wait: 1, to: "done.png")

        let store = Store.shared, came = r.added.compactMap { n in store.presentations.first { $0.name == n } }
        let every = Int(env["CUESCREENS_SONGIMPORT_EVERY"] ?? "") ?? 20
        for (i, p) in came.enumerated() where i % every == 0 || (env["CUESCREENS_SONGIMPORT_NAMES"] ?? "").split(separator: ",").contains(Substring(p.name)) {
            let slides = Array(store.filledOrder(p).prefix(8))
            var under: MediaRef?
            let shown = slides.map { ps -> Slide in var s = ps.slide; under = s.media ?? under; s.media = under; return s }
            await draw(LazyVGrid(columns: Array(repeating: GridItem(.fixed(400), spacing: 8), count: 4), spacing: 8) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, s in
                    CanvasFit { SlideCanvas(slide: s, theme: store.theme(for: p, slide: s), showsSlideMedia: true) }.frame(width: 400, height: 225)
                }
            }.padding(8).background(Color(white: 0.3)), NSSize(width: 1640, height: 474), wait: 1.2, to: "song-\(p.name).png")
        }
        // The screens as the service would go: each of CUESCREENS_SONGIMPORT_WALK ("name:slide", from 1) in turn.
        var walk: [String] = []
        for (i, step) in (env["CUESCREENS_SONGIMPORT_WALK"] ?? "").split(separator: ",").map({ $0.split(separator: ":").map(String.init) }).enumerated() where step.count == 2 {
            guard let p = store.presentations.first(where: { $0.name == step[0] }), let n = Int(step[1]) else { walk.append("no \(step[0])"); continue }
            Live.shared.trigger(Live.Cue(presentationID: p.id, index: n - 1))
            try? await Task.sleep(nanoseconds: 100_000_000)
            let up = store.show.props.filter { Live.shared.props.contains($0.id) }.map(\.name)
            walk.append("\(step[0]):\(n) \(up) " + Live.shared.shownProps(ScreenLook(layers: [.props])).flatMap(\.elements).map(\.text).joined(separator: "|"))
            await draw(HStack(spacing: 8) { ForEach(store.show.screens) { s in
                if s.role == .stage { ScreenComposite(screenID: s.id).frame(width: 640, height: 360).clipped() } else {
                    // What the outputs draw, over a still of the video, which doesn't draw in a picture.
                    ZStack {
                        Color.black
                        if store.liveLook(for: s.id).layers.contains(.media) {
                            CanvasFit { SlideCanvas(slide: { var b = Slide(elements: []); b.media = Live.shared.media; return b }(), theme: store.defaultTheme, showsSlideMedia: true) }
                        }
                        CanvasFit(background: .clear) { SnapshotOverlay(snapshot: .take(screenID: s.id)) }
                    }.frame(width: 640, height: 360).clipped()
                }
            } }.padding(8).background(Color(white: 0.3)),
                       NSSize(width: 1944, height: 376), wait: 1.5, to: "walk-\(i + 1)-\(step[0])-\(n).png")
        }
        let slides = came.flatMap(\.groups).flatMap(\.slides), texts = slides.flatMap(\.elements).filter { $0.kind == .text }
        // Words that would be made smaller than they were, in spite of the room made for them.
        var smaller: [String] = []
        for p in came { for e in p.groups.flatMap(\.slides).flatMap(\.elements) where e.kind == .text && !e.text.contains("{") {
            guard let st = e.style else { continue }
            let h = NSHostingController(rootView: StyledText(text: e.text, style: st, spans: e.spans)).sizeThatFits(in: NSSize(width: e.box.w, height: 20_000)).height
            if h > e.box.h + 1 { smaller.append("\(p.name): \(Int(h)) > \(Int(e.box.h))") }
        } }
        return ["smaller": smaller.count, "smallerWhere": Array(smaller.prefix(12)), "seconds": seconds, "added": r.added.count, "walk": walk, "props": r.props, "unusedProps": r.unusedProps, "skipped": r.skipped, "failed": r.failed, "fonts": r.fonts,
                "losses": Dictionary(uniqueKeysWithValues: r.losses.map { ($0.key.title, $0.value.count) }),
                "missing": r.losses.filter { if case .media = $0.key { true } else { false } }.map { "\($0.key.title): \($0.value.joined(separator: ", "))" },
                "withBackground": came.filter { $0.ordered().contains { $0.slide.media != nil || $0.slide.elements.contains { $0.kind == .media } } }.count,
                "withoutBackground": came.filter { !$0.ordered().contains { $0.slide.media != nil || $0.slide.elements.contains { $0.kind == .media } } }.map(\.name),
                "blankSlides": slides.filter { $0.elements.isEmpty && $0.media == nil }.count, "slides": slides.count, "texts": texts.count,
                "formatted": texts.filter { $0.spans != nil }.count, "title": texts.filter { $0.text == "{title}" }.count,
                "kinds": Dictionary(grouping: came, by: \.kind.rawValue).mapValues(\.count)]
    }
}
#endif
