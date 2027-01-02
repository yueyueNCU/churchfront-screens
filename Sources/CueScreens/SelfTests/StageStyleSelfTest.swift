// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// A stage item's text settings (StageItemStyle.swift): only what was changed is kept, and every setting the editor
/// offers reaches the picture, on plain words and on lines with chords. Runs as part of the main suite (BugfixSelfTest).
@MainActor
enum StageStyleSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        stored(check)
        capitals(check)
        drawn(check)
    }

    /// Every setting, one at a time.
    private static let changes: [(name: String, change: (inout TextStyle) -> Void)] = [
        ("font", { $0.font = "Courier New" }), ("weight", { $0.weight = 300 }), ("italic", { $0.italic = true }), ("size", { $0.size = 40 }),
        ("color", { $0.color = .refresh }), ("hAlign", { $0.hAlign = .trailing }), ("vAlign", { $0.vAlign = .bottom }), ("uppercase", { $0.uppercase = true }),
        ("lineSpacing", { $0.lineSpacing = 30 }), ("tracking", { $0.tracking = 12 }), ("outline", { $0.outline = 5; $0.outlineColor = .refresh }),
        ("shadow", { $0.shadow = true; $0.shadowStyle = TextShadow(); $0.shadowStyle?.color = .white }), ("glow", { $0.glow = TextGlow() }),
        ("lineBox", { $0.lineBox = LineBox(); $0.lineBox?.color = .refresh }), ("capitalization", { $0.capitalization = .lower }),
        ("gradient", { $0.gradient = TextGradient(); $0.gradient?.color = RGBA(r: 1, g: 0, b: 0) }), ("list", { $0.list = .number }),
    ]

    private static func stored(_ check: (String, Bool) -> Void) {
        for kind in StageItemKind.allCases {
            let it = StageItem(kind: kind, box: .safe)
            var same = it
            same.textStyle = it.textStyle
            if same != it { check("stageStyle.untouched.\(kind.rawValue)", false) }
        }
        var bad: [String] = []
        let plain = StageItem(kind: .currentText, box: .safe)
        for c in changes + [("scroll", { $0.scroll = TextScroll() }), ("shrinkToFit", { $0.shrinkToFit = false })] {
            var it = plain, want = plain.textStyle
            c.change(&want); it.textStyle = want
            let back = (try? JSONEncoder().encode(it)).flatMap { try? JSONDecoder().decode(StageItem.self, from: $0) }
            if it.textStyle != want || back != it || it == plain { bad.append(c.name) }
        }
        check("stageStyle.stored", bad.isEmpty)
        // Turned on and off again, an effect leaves nothing behind.
        var it = plain
        it.textStyle.shadow = true; it.textStyle.glow = TextGlow(); it.textStyle.outline = 4; it.textStyle.tracking = 3
        let on = it.hasEffects
        it.textStyle.shadow = false; it.textStyle.glow = nil; it.textStyle.outline = 0; it.textStyle.tracking = 0
        check("stageStyle.off", on && !it.hasEffects && it == plain)
        let keys = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(plain))) as? [String: Any]
        check("stageStyle.olderLayout", keys != nil && ["shadow", "glow", "outline", "tracking", "list", "scroll"].allSatisfy { keys?[$0] == nil })

        // A timer's small label has its effects made smaller with it, and a colour that says something has no gradient.
        var timer = StageItem(kind: .timer, box: .safe, size: 100)
        timer.textStyle.outline = 10; timer.textStyle.gradient = TextGradient()
        let label = timer.drawnStyle(size: 30, color: .black)
        check("stageStyle.smallLine", label.size == 30 && abs(label.outline - 3) < 0.001 && label.gradient == nil && timer.drawnStyle().gradient != nil)
    }

    /// Capitals change the words, never the chords, and a chord in the middle of a word doesn't start a new one.
    private static func capitals(_ check: (String, Bool) -> Void) {
        func line(_ change: (inout TextStyle) -> Void) -> [String] {
            var s = TextStyle(); change(&s)
            return ChordLines.cased(ChordChart.segments("[Am]made u[F#m7]p words"), s).map { ($0.chord ?? "") + "|" + $0.text }
        }
        check("stageStyle.chords.allCaps", line { $0.uppercase = true } == ["Am|MADE U", "F#m7|P WORDS"])
        check("stageStyle.chords.title", line { $0.capitalization = .title } == ["Am|Made U", "F#m7|p Words"])
        check("stageStyle.chords.asTyped", line { _ in } == ["Am|made u", "F#m7|p words"])
    }

    /// Each setting changes what is drawn.
    private static func drawn(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared, was = (live.slide, live.slideShownAt)
        var p = Presentation(name: "Style Song", groups: [SlideGroup(name: "Verse", color: .white, slides: [.text("Made up words\nfor the test"), .text("Made up words\nfor the test")])])
        p.groups[0].slides[0].chords = "[Am]Made up [G]words\nfor the [C]test"
        store.update(p)
        defer { live.slide = was.0; live.slideShownAt = was.1; store.delete(p.id) }

        func picture(_ it: StageItem, at now: Date? = nil) -> Data? {
            let r = ImageRenderer(content: StageItemView(item: it, items: [it]).frame(width: it.box.w, height: it.box.h).background(Color.gray).environment(\.buildNow, now))
            return r.cgImage?.dataProvider?.data as Data?
        }
        // Scrolling words move from one frame of an output to the next; a clock takes no notice of it.
        live.slide = Live.Cue(presentationID: p.id, index: 1)
        var ticker = StageItem(kind: .currentText, box: Box(x: 0, y: 0, w: 700, h: 400)), clock = StageItem(kind: .clock, box: .safe)
        ticker.scroll = TextScroll(); clock.scroll = TextScroll()
        let now = Date(timeIntervalSinceReferenceDate: 1000)
        check("stageStyle.scrolls", ticker.scrolls && !clock.scrolls && picture(ticker, at: now) != nil && picture(ticker, at: now) != picture(ticker, at: now.addingTimeInterval(0.5)))

        let chordless = ["gradient", "list"]
        for (name, kind, slide) in [("words", StageItemKind.currentText, 1), ("chords", .currentText, 0), ("timer", .timer, 1)] {
            live.slide = Live.Cue(presentationID: p.id, index: slide)
            var base = StageItem(kind: kind, box: Box(x: 0, y: 0, w: 700, h: 400), timerID: store.show.timers.first?.id)
            base.size = 60
            base.font = "Helvetica Neue"      // with a light weight and an italic, and on every Mac
            guard let first = picture(base), picture(base) == first else { check("stageStyle.drawn.\(name)", false); continue }
            let skip = kind == .timer ? ["uppercase", "capitalization", "list", "lineSpacing"] : slide == 0 ? chordless : []
            let missing = changes.filter { c in
                guard !skip.contains(c.name) else { return false }
                var it = base; c.change(&it.textStyle)
                return picture(it) == first
            }.map(\.name)
            if !missing.isEmpty { print("STAGESTYLE \(name) draws the same with: \(missing)") }
            check("stageStyle.drawn.\(name)", missing.isEmpty)
        }
    }
}
#endif
