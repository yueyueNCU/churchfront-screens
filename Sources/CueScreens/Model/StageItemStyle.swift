import Foundation

// A stage item's text settings, seen as a theme's text style, so that both are edited with the same controls and drawn
// the same way. The item keeps only what was changed: anything else is nil and draws in its kind's usual look.

extension StageItem {
    /// Whether it draws words of its own, and not a picture of a slide or a screen.
    var hasText: Bool { ![.currentSlide, .nextSlide, .screen].contains(kind) }

    /// Whether its words are sentences, which can have capitals and a list and can scroll. A clock or a countdown can't.
    var hasSentences: Bool { hasText && ![.clock, .timer, .videoCountdown, .playback].contains(kind) }

    /// Clocks, timers and messages sit centred; everything else reads from the top left (unless the item says).
    var isCentred: Bool { [.clock, .timer, .stageMessage, .videoCountdown, .screen].contains(kind) }

    /// Its text settings, with its kind's usual look for what it doesn't say. Setting it keeps what changed.
    var textStyle: TextStyle {
        get {
            var s = TextStyle()
            s.font = font ?? "Figtree"
            s.weight = weight ?? (kind == .playback ? 800 : 700)
            s.size = size
            s.color = color
            s.hAlign = hAlign ?? (isCentred ? .center : .leading)
            s.vAlign = vAlign ?? (isCentred ? .middle : .top)
            s.uppercase = uppercase ?? (kind == .playback)
            s.italic = italic ?? false
            s.lineSpacing = lineSpacing ?? 0
            s.tracking = tracking ?? 0
            s.shrinkToFit = shrinkToFit ?? true
            s.outline = outline ?? 0
            s.outlineColor = outlineColor ?? .black
            s.capitalization = capitalization ?? .asTyped
            s.list = list ?? .none
            s.shadow = shadow != nil
            s.shadowStyle = shadow
            s.glow = glow
            s.gradient = gradient
            s.lineBox = lineBox
            s.scroll = scroll
            return s
        }
        set {
            let old = textStyle
            if newValue.font != old.font { font = newValue.font }
            if newValue.weight != old.weight { weight = newValue.weight }
            if newValue.size != old.size { size = newValue.size }
            if newValue.color != old.color { color = newValue.color }
            if newValue.hAlign != old.hAlign { hAlign = newValue.hAlign }
            if newValue.vAlign != old.vAlign { vAlign = newValue.vAlign }
            if newValue.uppercase != old.uppercase { uppercase = newValue.uppercase }
            // Back at "none" they are nil again, so the item draws exactly as one that never had them.
            italic = newValue.italic ? true : nil
            lineSpacing = newValue.lineSpacing == 0 ? nil : newValue.lineSpacing
            tracking = newValue.tracking == 0 ? nil : newValue.tracking
            shrinkToFit = newValue.shrinkToFit ? nil : false
            outline = newValue.outline > 0 ? newValue.outline : nil
            if newValue.outlineColor != old.outlineColor { outlineColor = newValue.outlineColor }
            capitalization = newValue.capitalization == .asTyped ? nil : newValue.capitalization
            list = newValue.list == .none ? nil : newValue.list
            shadow = newValue.shadow ? newValue.shadowStyle ?? TextShadow() : nil
            glow = newValue.glow
            gradient = newValue.gradient
            lineBox = newValue.lineBox
            scroll = newValue.scroll
        }
    }

    /// The style to draw one of its lines in, with its capitals already applied. A line smaller than the item has its
    /// effects made smaller too; one with a colour of its own has no gradient; `usual` is its weight if the item says none.
    func drawnStyle(size line: Double? = nil, color own: RGBA? = nil, usual: Int = 700) -> TextStyle {
        var s = textStyle
        s.uppercase = false; s.capitalization = .asTyped
        if !hasSentences { s.list = .none }
        s.weight = weight ?? usual
        if let own { s.color = own; s.gradient = nil }
        if let line, size > 0 {
            let k = line / size
            s.size = line; s.tracking *= k; s.outline *= k; s.lineSpacing *= k
            if var sh = s.shadowStyle { sh.blur *= k; sh.x *= k; sh.y *= k; s.shadowStyle = sh }
            s.glow?.radius *= k; s.lineBox?.padding *= k; s.lineBox?.radius *= k
        }
        return s
    }

    /// Whether it has any of the settings that only `StyledText` draws. Without them it is drawn as it always was.
    var hasEffects: Bool {
        italic == true || (lineSpacing ?? 0) != 0 || (tracking ?? 0) != 0 || shrinkToFit == false || (outline ?? 0) > 0
            || (list ?? .none) != .none || shadow != nil || glow != nil || gradient != nil || lineBox != nil
    }

    /// Whether its words are running through its box.
    var scrolls: Bool { hasSentences && scroll != nil }
}
