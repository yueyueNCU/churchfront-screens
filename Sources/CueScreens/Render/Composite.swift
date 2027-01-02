import SwiftUI

/// Everything one screen shows, layer by layer, following the current look.
/// Layers stack bottom to top: media, slide, announcements, props, messages.
struct ScreenComposite: View {
    var screenID: UUID
    @State private var live = Live.shared
    @State private var store = Store.shared

    var body: some View {
        let screen = store.show.screens.first { $0.id == screenID }
        Group {
            if screen?.role == .stage {
                StageComposite(layoutID: store.stageLayoutID(for: screen))
            } else {
                audience
            }
        }
        .environment(\.screenContext, screenID)
    }

    private var audience: some View {
        let look = store.liveLook(for: screenID)
        // A screen on a canvas shows its slice of the canvas's media; otherwise the main media layer.
        let screen = store.show.screens.first { $0.id == screenID }
        let fade = Animation.easeInOut(duration: (screen?.slideTransition ?? store.show.slideTransition).seconds)
        let canvas = store.mediaCanvas(forScreen: screen?.id)
        let shownMedia: MediaRef? = !look.layers.contains(.media) ? nil
            : canvas.map { live.media(onCanvas: $0) } ?? (live.media ?? (live.logo ? store.show.logo : nil))
        let ownCanvasMedia = canvas.map { live.canvasMedia[$0.id] != nil } ?? false
        let slideShown = slideItem(look)
        let announce = announcementItem(look)
        return ZStack {
            Color.black
            // The media layer covers the whole screen whatever its shape; the
            // words and overlays below stay on the 1920 by 1080 design, fitted.
            CanvasCover {
                // Each layer changes with its own transition.
                LayerTransition(key: shownMedia.map { AnyHashable($0.id) }, item: shownMedia,
                                transition: ownMedia ?? live.mediaTransitionNow, opaque: true) { m in
                    if let canvas {
                        CanvasPartView(media: m, canvas: canvas, part: screen?.canvasPart ?? CanvasPart(), ownMedia: ownCanvasMedia)
                    } else {
                        MediaLayerView(media: m, usesLivePlayer: m.id != store.show.logo?.id || live.media != nil)
                    }
                }
            }
            CanvasFit(background: .clear) {
            ZStack(alignment: .topLeading) {
                // A theme's background is what shows when there's no media: it
                // never covers the media a slide fires.
                LayerTransition(key: slideShown?.key, item: slideShown, transition: s_transition(slideShown), opaque: false,
                                exitLength: { $0.outLength }) { s in
                    if let lt = s.lowerThird {
                        LowerThirdView(design: lt, lines: s.lines).environment(\.buildStart, s.start)
                    } else {
                        SlideCanvas(slide: s.slide, theme: s.theme, drawThemeBackground: shownMedia == nil, live: true)
                            .environment(\.buildStart, s.start)
                            .environment(\.buildClicks, s.clicks)
                    }
                }
                LayerTransition(key: announce?.key, item: announce, transition: ownWords ?? live.announceTransitionNow, opaque: false,
                                exitLength: { $0.outLength }) { s in
                    SlideCanvas(slide: s.slide, theme: s.theme, drawThemeBackground: shownMedia == nil, live: true)
                        .environment(\.buildStart, s.start)
                }
                ForEach(live.shownProps(look)) { prop in
                    ZStack(alignment: .topLeading) {
                        ForEach(prop.elements) { e in ElementView(element: e, theme: store.defaultTheme, useThemeBox: false, live: true) }
                    }
                    .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
                    .transition(.opacity)
                }
                if look.layers.contains(.messages), let msg = live.message,
                   let def = store.show.messages.first(where: { $0.id == msg.id }) {
                    ElementView(element: SlideElement(text: live.messageText ?? msg.text, box: def.box, style: def.style, fill: def.fill),
                                theme: store.defaultTheme, useThemeBox: false)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(fade, value: live.props)
            .animation(fade, value: live.message)
            .overlay {
                if let k = TestPatterns.shared.active[screenID] { TestPatternView(kind: k, screenName: screen?.name ?? "") }
            }
            }
        }
    }

    /// The slide layer's picture, keyed by slide and theme so the same slide
    /// fired again doesn't fade.
    /// A lower third comes and goes with its own motion: no dissolve on top of it.
    private func s_transition(_ s: ShownSlide?) -> Transition { s?.lowerThird != nil ? .cut : ownWords ?? live.slideTransitionNow }

    /// This screen's own fades: they win over the show's, the presentation's and the slide's.
    private var ownWords: Transition? { store.show.screens.first { $0.id == screenID }?.slideTransition }
    private var ownMedia: Transition? { store.show.screens.first { $0.id == screenID }?.mediaTransition }

    private func slideItem(_ look: ScreenLook) -> ShownSlide? {
        guard look.layers.contains(.slide), let ps = live.currentSlide, let p = live.presentation(for: live.slide) else { return nil }
        if let lt = store.show.lowerThirds.first(where: { $0.id == look.lowerThirdID }) {
            return store.shown(ps.slide, of: p, in: lt, start: live.slideShownAt)
        }
        return store.shown(ps.slide, of: p, look: look).map {
            ShownSlide(slide: $0.slide, theme: $0.theme, start: live.slideShownAt, clicks: live.slideClicks)
        }
    }

    private func announcementItem(_ look: ScreenLook) -> ShownSlide? {
        guard look.layers.contains(.announcements), let ps = live.playSlide(live.announcement),
              let p = live.presentation(for: live.announcement) else { return nil }
        let t = store.theme(for: p, slide: ps.slide)
        return ShownSlide(slide: store.laidOut(ps.slide, in: t), theme: t, start: live.announceShownAt)
    }
}

/// A slide as one layer shows it.
struct ShownSlide: Equatable {
    var slide: Slide
    var theme: Theme
    /// When it went live, for text builds; nil draws it finished.
    var start: Date? = nil
    /// Next presses taken by its On Each Next builds.
    var clicks: [Date] = []
    /// Drawn as this lower third instead of a slide.
    var lowerThird: LowerThird? = nil
    /// The lower third's first and second line.
    var lines: [String]? = nil
    var key: AnyHashable { AnyHashable([AnyHashable(slide.id), AnyHashable(theme.id), AnyHashable(lowerThird?.id)]) }

    /// Seconds its words take to build out, the longest of its text boxes; 0 when none do.
    var outLength: Double {
        if let lt = lowerThird { return lt.outLength }
        return slide.elements.filter { $0.kind == .text }.compactMap { e -> Double? in
            guard let a = e.textStyle(theme.text).animation, a.buildOut else { return nil }
            return a.outLength(units: a.estimatedUnits(e.text))
        }.max() ?? 0
    }
}

// MARK: - Stage

struct StageComposite: View {
    var layoutID: UUID?
    @State private var live = Live.shared
    @State private var store = Store.shared

    var body: some View {
        let layout = store.stageLayout(layoutID) ?? store.show.stageLayouts.first ?? Defaults.stageLayout()
        CanvasFit(background: layout.background.color) {
            ZStack(alignment: .topLeading) {
                layout.background.color
                ForEach(layout.items) { item in
                    StageItemView(item: item, items: layout.items)
                        .frame(width: item.box.w, height: item.box.h)
                        .position(x: item.box.x + item.box.w / 2, y: item.box.y + item.box.h / 2)
                }
            }
        }
    }
}

private struct StageSampleKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// In the layout editor: with nothing on screen, custom text shows an example instead of nothing.
    var stageSample: Bool {
        get { self[StageSampleKey.self] }
        set { self[StageSampleKey.self] = newValue }
    }
}

struct StageItemView: View {
    var item: StageItem
    /// The layout it is in: its items share a slide's texts out.
    var items: [StageItem] = []
    @State private var live = Live.shared
    @State private var store = Store.shared

    @Environment(\.stageSample) private var sample

    private var alignment: Alignment {
        let h = item.hAlign ?? (item.isCentred ? .center : .leading)
        let v = item.vAlign ?? (item.isCentred ? .middle : .top)
        switch (v, h) {
        case (.top, .leading): return .topLeading
        case (.top, .center): return .top
        case (.top, .trailing): return .topTrailing
        case (.middle, .leading): return .leading
        case (.middle, .center): return .center
        case (.middle, .trailing): return .trailing
        case (.bottom, .leading): return .bottomLeading
        case (.bottom, .center): return .bottom
        case (.bottom, .trailing): return .bottomTrailing
        }
    }
    private var textAlign: TextAlignment {
        switch item.hAlign ?? (item.isCentred ? .center : .leading) { case .leading: .leading; case .center: .center; case .trailing: .trailing }
    }
    private var pad: CGFloat { CGFloat(item.padding ?? 8) }
    private var family: String { item.font ?? "Figtree" }

    /// The item's font at a size, in its weight or the kind's usual one.
    func font(_ size: Double, _ usual: Font.Weight = .bold) -> Font {
        Font.custom(family, size: size).weight(item.weight.map(Self.weight) ?? usual)
    }

    static func weight(_ w: Int) -> Font.Weight {
        switch w {
        case ..<150: .ultraLight
        case ..<250: .thin
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        case ..<850: .heavy
        default: .black
        }
    }

    /// Words in the item's look, in the capitals they are given in. Without effects they are a plain text, so that an
    /// older layout draws exactly as it did. `size` is for the smaller lines beside the main one, whose effects shrink
    /// with them. `color` is for a line whose colour says something, which a gradient would hide.
    @ViewBuilder private func words(_ s: String, size: Double? = nil, color: Color? = nil, usual: Int = 700, digits: Bool = false) -> some View {
        if item.hasEffects {
            StyledText(text: s, style: item.drawnStyle(size: size, color: color.map { RGBA($0) }, usual: usual), evenDigits: digits)
        } else {
            let f = font(size ?? item.size, Self.weight(usual))
            Text(s).font(digits ? f.monospacedDigit() : f).foregroundStyle(color ?? item.color.color)
        }
    }

    var body: some View {
        content
            .background {
                if let f = item.fill { RoundedRectangle(cornerRadius: item.cornerRadius ?? 0).fill(f.color) }
            }
            .overlay {
                if let b = item.borderColor, item.kind != .currentSlide, item.kind != .nextSlide {
                    RoundedRectangle(cornerRadius: item.cornerRadius ?? 0).stroke(b.color, lineWidth: item.borderWidth ?? 2)
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .currentSlide: slidePicture(live.currentSlide, cue: live.slide, playing: live.currentSlide?.slide.media.flatMap { live.playing($0) })
        case .nextSlide: slidePicture(live.nextSlide, cue: live.slide)
        case .currentText: lyrics(live.currentSlide)
        case .nextText: lyrics(live.nextSlide)
        case .notes: ticking(live.currentSlide?.slide.notes ?? "")
        case .clock:
            text(Self.clock(item.clockFormat ?? "h:mm:ss").string(from: live.now), mono: true)
        case .timer:
            let def = store.show.timers.first { $0.id == item.timerID }
            let v = live.timerValue(item.timerID)
            VStack(alignment: textAlign == .leading ? .leading : (textAlign == .trailing ? .trailing : .center), spacing: 2) {
                if let def, item.showLabel ?? true {
                    words(def.name.uppercased(), size: item.size * 0.3, color: item.labelColor?.color ?? .gray)
                }
                words(Live.format(seconds: v), color: v < 0 ? item.overrunColor?.color ?? .red : nil, digits: true)
            }
            .minimumScaleFactor(0.3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(pad)
        case .stageMessage:
            if let m = live.stageMessage {
                ticking(live.filled(m))
                    .background {
                        // The classic outline, unless the item sets its own border.
                        if item.borderColor == nil && item.fill == nil {
                            RoundedRectangle(cornerRadius: item.cornerRadius ?? 16).stroke(item.color.color, lineWidth: item.borderWidth ?? 4)
                        }
                    }
            }
        case .text:
            ticking(live.customText(item.text ?? "", sample: sample))
        case .groupName:
            // The song's key rides with the section when it has a chord chart.
            let key = live.presentation(for: live.slide).flatMap { $0.playKey ?? $0.chartKey }
            let showKey = (item.showKey ?? true) && live.currentSlide?.slide.chords != nil
            text((item.prefix ?? "") + (live.currentSlide?.group.name ?? "") + (showKey ? (key.map { "  ·  Key \($0)" } ?? "") : ""))
        case .nextGroup:
            let cur = live.currentSlide, next = live.nextSlide
            text(next.map { $0.group.id != cur?.group.id ? (item.prefix ?? "Next: ") + $0.group.name : "" } ?? "")
        case .playlistItem: text((item.prefix ?? "") + (live.presentation(for: live.slide)?.name ?? ""))
        case .videoCountdown:
            if let r = live.videoRemaining { text(Live.format(seconds: r), mono: true) }
        case .screen:
            if let id = item.screenID {
                FillSourceView(source: .screen(id), size: CGSize(width: item.box.w, height: item.box.h), live: true)
            }
        case .playback:
            // From the playback app: where the band is, and what comes next.
            let sync = PlaybackSync.shared
            if sync.song != nil {
                VStack(alignment: textAlign == .leading ? .leading : (textAlign == .trailing ? .trailing : .center), spacing: item.size * 0.12) {
                    HStack(alignment: .firstTextBaseline) {
                        words(item.textStyle.cased(sync.currentSection ?? ""), usual: 800)
                        Spacer(minLength: 0)
                        words(SyncTool.time(sync.position) + (sync.length.map { " / " + SyncTool.time($0) } ?? ""),
                              size: item.size * 0.55, color: item.labelColor?.color ?? .gray, digits: true)
                    }
                    if let n = sync.nextSection {
                        words(tr("\(n.name) in \(SyncTool.time(max(0, n.start - sync.position)))"), size: item.size * 0.55,
                              color: item.accentColor?.color ?? Color(red: 0.31, green: 0.85, blue: 0.77), usual: 600)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                .padding(pad)
            }
        }
    }

    private static var clocks: [String: DateFormatter] = [:]
    static func clock(_ format: String) -> DateFormatter {
        if let f = clocks[format] { return f }
        let f = DateFormatter(); f.dateFormat = format; clocks[format] = f
        return f
    }

    /// Words, with chords above them when the slide has a chart and the item shows chords.
    @ViewBuilder private func lyrics(_ ps: PlaySlide?) -> some View {
        let p = live.presentation(for: live.slide)
        let words = ps.map { ps in item.words(of: ps.slide, among: items) { store.textBoxNames(own: p.map { store.theme(for: $0, slide: ps.slide) } ?? store.defaultTheme) } }
        if item.showChords, let chords = ps?.slide.chords, words?.chords == true {
            let shown = chords.components(separatedBy: "\n").map {
                Transpose.line($0, from: p?.chartKey, to: p?.playKey ?? p?.chartKey, numbers: item.numbers)
            }.joined(separator: "\n")
            ChordLines(text: shown, size: item.size, color: item.color.color,
                       chordColor: item.chordColor?.color, family: family, weight: item.weight,
                       chordScale: item.chordScale ?? 0.7, align: textAlign, place: alignment, style: item.textStyle)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                .padding(pad)
        } else {
            let w = words?.text ?? ""
            ticking(w)
        }
    }

    /// Words that may have a clock or countdown in them.
    private func ticking(_ s: String) -> some View { text(TextTokens.ticks(s) ? TextTokens.fill(s, now: live.now) : s) }

    @ViewBuilder private func text(_ s: String, mono: Bool = false) -> some View {
        if item.scrolls, let scroll = item.scroll {
            // Still in the layout editor, where it would run away from the mouse.
            ScrollingText(element: SlideElement(text: s), style: item.textStyle, scroll: scroll,
                          size: CGSize(width: max(1, item.box.w - 2 * pad), height: max(1, item.box.h - 2 * pad)), live: !sample)
                .padding(pad)
        } else {
            words(item.textStyle.cased(s), digits: mono)
                .minimumScaleFactor(0.3)
                .multilineTextAlignment(textAlign)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                .padding(pad)
        }
    }

    @ViewBuilder private func slidePicture(_ ps: PlaySlide?, cue: Live.Cue?, playing: MediaRef? = nil) -> some View {
        let edge = RoundedRectangle(cornerRadius: item.cornerRadius ?? 4)
        let border = item.borderColor?.color ?? Color.gray.opacity(0.5)
        if let ps, let p = live.presentation(for: cue) {
            ZStack {
                // The slide's own picture behind its words, so a graphics slide isn't blank on stage.
                Color.black
                if let playing {
                    CanvasFit { PlayingSlideMedia(media: playing) }
                } else if let m = ps.slide.media, let img = StagePicture.image(m) {
                    Image(nsImage: img).resizable().aspectRatio(16 / 9, contentMode: .fit)
                }
                CanvasFit(background: .clear) { SlideCanvas(slide: ps.slide, theme: store.theme(for: p, slide: ps.slide), drawThemeBackground: playing == nil) }   // CanvasFit fills black by default, which hid the picture
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay(edge.stroke(border, lineWidth: item.borderWidth ?? 1))
        } else {
            Color.black.overlay(edge.stroke(border, lineWidth: item.borderWidth ?? 1))
        }
    }
}



/// Lyrics with each chord set above the syllable it lands on, scaled down
/// as a whole when a line would not fit its box. The size is measured from
/// the fonts up front, so it fits in a single pass (the Blackmagic output
/// draws each change once).
struct ChordLines: View {
    var text: String
    var size: Double
    var color: Color
    /// The chords' own colour; nil keeps the usual accent.
    var chordColor: Color? = nil
    /// The stage item's font, weight, chord size and alignment.
    var family = "Figtree"
    var weight: Int? = nil
    var chordScale: Double = 0.7
    var align: TextAlignment = .leading
    /// Where the block sits in its box.
    var place: Alignment = .topLeading
    /// The item's other text settings. A gradient, a list and scrolling don't work on words in pieces and are left out.
    var style: TextStyle? = nil

    private var tracking: CGFloat { style?.tracking ?? 0 }
    private var rowGap: CGFloat { size * 0.18 + (style?.lineSpacing ?? 0) }

    private func lyricSwiftFont(_ size: CGFloat) -> Font {
        let f = Font.custom(family, size: size).weight(lyricWeight)
        return style?.italic == true ? f.italic() : f
    }
    private var lyricWeight: Font.Weight { weight.map(StageItemView.weight) ?? .bold }
    private var nsWeight: Int { let w = weight ?? 700; return max(1, min(14, Int((Double(w) - 400) / 100 * 1.4 + 5))) }

    private var lines: [[ChordChart.Segment]] { text.components(separatedBy: "\n").map { Self.cased(ChordChart.segments($0), style) } }

    /// A line's words in the style's capitals, its chords as they are. The line is cased as a whole, because a chord in
    /// the middle of a word would start a new one.
    static func cased(_ segs: [ChordChart.Segment], _ style: TextStyle?) -> [ChordChart.Segment] {
        guard let style, style.uppercase || style.capitalization != .asTyped else { return segs }
        let words = segs.map(\.text).joined(), cased = style.cased(words)
        // A letter can become two in capitals (ß): then each piece by itself.
        guard cased.count == words.count else { return segs.map { .init(chord: $0.chord, text: style.cased($0.text)) } }
        var rest = Substring(cased)
        return segs.map { s in
            defer { rest = rest.dropFirst(s.text.count) }
            return .init(chord: s.chord, text: String(rest.prefix(s.text.count)))
        }
    }

    private var lyricFont: NSFont {
        NSFontManager.shared.font(withFamily: family, traits: style?.italic == true ? .italicFontMask : [], weight: nsWeight, size: size)
            ?? NSFont(name: "Figtree-Bold", size: size) ?? .boldSystemFont(ofSize: size)
    }
    private var chordFont: NSFont {
        NSFontManager.shared.font(withFamily: family, traits: [], weight: 11, size: size * chordScale)
            ?? NSFont(name: "Figtree-ExtraBold", size: size * chordScale) ?? .boldSystemFont(ofSize: size * chordScale)
    }

    private func width(_ s: String, _ f: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }

    /// The natural size of the whole block.
    private var natural: CGSize {
        let lineHeight = lyricFont.ascender - lyricFont.descender + chordFont.ascender - chordFont.descender
        let widest = lines.map { segs in
            segs.reduce(CGFloat(0)) { (sum: CGFloat, seg: ChordChart.Segment) -> CGFloat in
                let words: CGFloat = width(seg.text.isEmpty ? " " : seg.text, lyricFont) + tracking * CGFloat(seg.text.count)
                return sum + max(words, width((seg.chord ?? "") + " ", chordFont))
            }
        }.max() ?? 0
        let rows = CGFloat(max(1, lines.count))
        return CGSize(width: widest, height: rows * lineHeight + (rows - 1) * rowGap)
    }

    var body: some View {
        GeometryReader { geo in
            let n = natural
            let scale = style?.shrinkToFit == false ? 1 : min(1, geo.size.width / max(1, n.width), geo.size.height / max(1, n.height))
            Group {
                if let style, style.shadow || style.glow != nil || style.outline > 0 || style.lineBox != nil { effects(style, scale: scale) } else { content(scale: scale) }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: place)
        }
    }

    /// The outline, shadow and glow, the way `StyledText` draws them.
    private func effects(_ style: TextStyle, scale: CGFloat) -> some View {
        let sh = style.shadowStyle ?? TextShadow(), n = style.outline > 4 ? 16 : 8
        return ZStack(alignment: .topLeading) {
            if let b = style.lineBox { content(scale: scale, tint: .clear, box: b) }
            ZStack(alignment: .topLeading) {
                if style.outline > 0 {
                    ForEach(0..<n, id: \.self) { k in
                        let a = Double(k) * 2 * .pi / Double(n)
                        content(scale: scale, tint: style.outlineColor.color).offset(x: cos(a) * style.outline * scale, y: sin(a) * style.outline * scale)
                    }
                }
                content(scale: scale)
            }
            .compositingGroup()
            .shadow(color: style.shadow ? sh.color.color : .clear, radius: style.shadow ? sh.blur : 0, x: sh.x, y: sh.y)
            .shadow(color: style.glow?.color.color ?? .clear, radius: (style.glow?.radius ?? 0) / 2)
            .shadow(color: style.glow?.color.color ?? .clear, radius: style.glow?.radius ?? 0)
        }
    }

    /// A chord the way a chart prints it: the root (and minor) full size, the
    /// extension raised and smaller (Am⁷, Gadd⁴, C²), sharps and flats as
    /// ♯ and ♭, the bass after a slash full size. Nashville numbers alike.
    static func chordText(_ chord: String?, size: CGFloat, family: String = "Figtree") -> Text {
        let font = Font.custom(family, size: size).weight(.heavy)
        guard let chord, !chord.isEmpty else { return Text(" ").font(font) }
        func glyphs(_ s: String) -> String { s.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(of: "b", with: "♭") }
        var main = chord, bass = ""
        if let slash = chord.lastIndex(of: "/") { main = String(chord[..<slash]); bass = String(chord[slash...]) }
        // The root: a letter or degree, with its accidental.
        var i = main.startIndex
        if i < main.endIndex, "b#".contains(main[i]) { i = main.index(after: i) }          // ♭7, ♯4
        if i < main.endIndex, main[i].isLetter || main[i].isNumber { i = main.index(after: i) }
        if i < main.endIndex, "b#".contains(main[i]) { i = main.index(after: i) }          // B♭, F♯
        var root = String(main[..<i])
        var ext = String(main[i...])
        if ext.hasPrefix("m"), !ext.hasPrefix("maj") { root += "m"; ext.removeFirst() }
        // Accidentals in the root are spelled as glyphs; "b" in the extension (b5, b9) too, "add" left alone.
        let rootShown = root.prefix(1) == "b" ? "♭" + root.dropFirst() : String(root.first.map(String.init) ?? "") + glyphs(String(root.dropFirst()))
        var t = Text(rootShown).font(font)
        if !ext.isEmpty {
            let shownExt = ext.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(of: #"b(?=\d)"#, with: "♭", options: .regularExpression)
            t = t + Text(shownExt).font(Font.custom(family, size: size * 0.68).weight(.heavy)).baselineOffset(size * 0.38)
        }
        if !bass.isEmpty { t = t + Text("/" + glyphs(String(bass.dropFirst()))).font(font) }
        return t + Text(" ").font(font)
    }

    /// `tint` draws everything in one colour, for the outline; `box` goes behind each line.
    private func content(scale: CGFloat, tint: Color? = nil, box: LineBox? = nil) -> some View {
        VStack(alignment: align == .center ? .center : (align == .trailing ? .trailing : .leading), spacing: rowGap * scale) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, segs in
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    ForEach(Array(segs.enumerated()), id: \.offset) { _, seg in
                        VStack(alignment: .leading, spacing: 0) {
                            Self.chordText(seg.chord, size: size * chordScale * scale, family: family)
                                .foregroundStyle(tint ?? chordColor ?? Color(red: 0.792, green: 0.906, blue: 0.976))
                            Text(seg.text.isEmpty ? " " : seg.text)
                                .font(lyricSwiftFont(size * scale))
                                .tracking(tracking * scale)
                                .foregroundStyle(tint ?? color)
                        }
                        .fixedSize()
                    }
                }
                .background {
                    if let box, segs.contains(where: { $0.chord != nil || !$0.text.isEmpty }) {
                        RoundedRectangle(cornerRadius: box.radius * scale).fill(box.color.color)
                            .padding(.horizontal, -box.padding * scale).padding(.vertical, -box.padding / 2 * scale)
                    }
                }
            }
        }
    }
}
