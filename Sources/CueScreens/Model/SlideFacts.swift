import Foundation

// Words on a slide that come from where it is: {title}, {slide}, {slides}, {playlist} and {header}, and {next:Name}, the
// next slide's text with a text box's name ({next} is its main text). They are filled in as the slide is read to be shown, so renaming a song or moving it in the service changes them everywhere, and the slide
// itself keeps the braces. ({time}, {timer:...} and the like change by themselves and are filled as they are drawn:
// TextTokens.swift.)
//
// A theme's text box can have such words of its own (`ThemeBox.autoText`), for slides that have nothing for that box.

/// What a slide knows about itself where it is shown.
struct SlideFacts: Codable, Hashable {
    /// The presentation's name.
    var title = ""
    /// Its number in the order the presentation plays, from 1, and how many there are.
    var slide = 1
    var slides = 1
    /// The playlist it is shown from, and the header its item is under there. Empty outside a playlist.
    var playlist = ""
    var header = ""

    /// The next slide's texts by the key of their text box's name, its main text under "".
    var next: [String: String] = [:]
    /// For the editors and thumbnails: {video} has a time in it, since nothing would be there to see between videos.
    var standsIn = false
    /// There is no slide: every one of these words is empty, the numbers too.
    var slideless = false

    private static let pattern = try! NSRegularExpression(pattern: "\\{(title|slide|slides|playlist|header|next(?::[^}]+)?)\\}", options: .caseInsensitive)

    /// Whether a name in braces is one of these words.
    static func isLink(_ token: String) -> Bool {
        let s = "{\(token)}" as NSString, all = NSRange(location: 0, length: s.length)
        return pattern.firstMatch(in: s as String, range: all)?.range == all
    }

    static func usesNext(_ s: String) -> Bool { s.range(of: "{next", options: .caseInsensitive) != nil }

    /// What a theme's preview shows.
    static let sample = SlideFacts(title: "Amazing Grace", slide: 2, slides: 8, playlist: "Sunday Service", header: "Worship",
                                   next: ["": "I once was lost but now am found"], standsIn: true)

    /// A theme's own words as its preview shows them: the next slide has something in every box.
    static func preview(_ s: String) -> String {
        var f = sample
        let all = s as NSString
        for m in pattern.matches(in: s, range: NSRange(location: 0, length: all.length)) {
            let token = all.substring(with: m.range(at: 1))
            if token.lowercased().hasPrefix("next:") { f.next[TextBoxNames.key(String(token.dropFirst("next:".count)))] = f.next[""] }
        }
        return f.fill(s)
    }

    private func value(_ token: String) -> String {
        if slideless { return "" }
        return switch token.lowercased() {
        case "title": title
        case "slide": String(slide)
        case "slides": String(slides)
        case "playlist": playlist
        case "header": header
        default: next[TextBoxNames.key(String(token.dropFirst("next:".count)))] ?? ""
        }
    }

    /// Filled in one pass, so a name with braces in it stays as it is. Those in `keeping`, as they are written, are left alone.
    func fill(_ s: String, keeping: Set<String> = []) -> String {
        guard s.contains("{") else { return s }
        let all = s as NSString
        var out = "", at = 0
        for m in Self.pattern.matches(in: s, range: NSRange(location: 0, length: all.length)) {
            let token = all.substring(with: m.range(at: 1))
            out += all.substring(with: NSRange(location: at, length: m.range.location - at)) + (keeping.contains(token) ? "{\(token)}" : value(token))
            at = NSMaxRange(m.range)
        }
        out += all.substring(from: at)
        return standsIn ? out.replacingOccurrences(of: "{video}", with: "0:00", options: .caseInsensitive) : out
    }

    /// A slide with its words filled in, and what its theme's boxes need to fill in theirs.
    func fill(_ slide: Slide) -> Slide {
        var s = slide
        s.facts = self
        s.notes = fill(s.notes)
        if s.elements.contains(where: { $0.kind == .text && Self.removed(from: $0.text) != $0.text }) {
            // The marks between two numbers go with them.
            for i in s.elements.indices where s.elements[i].kind == .text && !s.elements[i].text.isEmpty
                && !Self.removed(from: s.elements[i].text).contains(where: { $0.isLetter || $0.isNumber }) { s.elements[i].fillsIn = true }
        }
        for i in s.elements.indices where s.elements[i].kind == .text && s.elements[i].text.contains("{") {
            let e = s.elements[i], text = fill(e.text)
            guard text != e.text else { continue }
            if let spans = e.spans {
                let filled = RichText.fit(spans, to: e.text).map { sp in var sp = sp; sp.text = fill(sp.text); return sp }
                // Braces formatted in two ways can't be told apart run by run: the right words matter more than the format.
                s.elements[i].spans = filled.map(\.text).joined() == text ? filled : nil
            }
            s.elements[i].text = text
        }
        return s
    }

    /// Text without these words, for what listens to or looks for what is sung.
    static func removed(from s: String) -> String {
        s.contains("{") ? pattern.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "") : s
    }
}

extension String {
    /// With {next:old} naming a text box's new name.
    func renamingNext(_ old: String, to new: String) -> String {
        guard SlideFacts.usesNext(self), let r = try? NSRegularExpression(pattern: "\\{next:([^}]+)\\}", options: .caseInsensitive) else { return self }
        let all = self as NSString
        var out = self
        for m in r.matches(in: self, range: NSRange(location: 0, length: all.length)).reversed()
        where TextBoxNames.key(all.substring(with: m.range(at: 1))) == TextBoxNames.key(old) {
            out = (out as NSString).replacingCharacters(in: m.range(at: 1), with: new)
        }
        return out
    }
}

extension Playlist {
    /// The header an item is under: the last one above it.
    func header(above item: Int) -> String {
        for i in items.indices.prefix(item).reversed() { if case .header(let name) = items[i].kind { return name } }
        return ""
    }
}

extension Slide {
    /// The words people sing or say, without the ones filled in.
    var spokenText: String { SlideFacts.removed(from: plainText) }

    /// The text box whose words are edited as the slide's: the first that holds more than words filled in, such as the
    /// song's name above them. An empty one comes before those too.
    var wordsIndex: Int? {
        let texts = elements.indices.filter { elements[$0].kind == .text }
        return texts.first { SlideFacts.removed(from: elements[$0].text).contains { $0.isLetter || $0.isNumber } }
            ?? texts.first { elements[$0].text.allSatisfy(\.isWhitespace) } ?? texts.first
    }

    /// Without the texts that only say where the slide is, such as the song's name over every verse, for a lower third or
    /// the stage, where they would run into the words. `keeping` is for those asked for by name. A slide with nothing else keeps them.
    func withoutFillIns(keeping: (SlideElement) -> Bool = { _ in false }) -> Slide {
        func has(_ e: SlideElement) -> Bool { e.kind == .text && !e.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard elements.contains(where: { $0.fillsIn == true }), elements.contains(where: { has($0) && $0.fillsIn != true }) else { return self }
        var s = self
        s.elements.removeAll { $0.fillsIn == true && !keeping($0) }
        return s
    }
}

extension Live {
    /// Words that are on no slide, such as a message or the stage's, filled in from the slide on screen. With none on
    /// screen they are left out. `keeping` is names that are something else here (a message's own fields).
    func filled(_ s: String, keeping: Set<String> = []) -> String { filled(s, keeping: keeping, on: slide) }

    private func filled(_ s: String, keeping: Set<String>, on slide: Cue?) -> String {
        guard s.contains("{") else { return s }
        guard let cue = slide, let p = presentation(for: cue) else {
            return SlideFacts(slideless: true).fill(s, keeping: keeping)
        }
        var facts = store.facts(of: p, index: cue.index, count: p.ordered().count, playlist: cue.playlistID, item: cue.itemIndex)
        facts.next = store.nextTexts(after: cue, for: .text(s))
        return facts.fill(s, keeping: keeping)
    }

    /// A stage layout's own words. With no slide on screen, words about the slide would leave their marks behind (the "/"
    /// of "{slide} / {slides}"), so there is nothing, or in the layout editor (`sample`) an example.
    func customText(_ s: String, sample: Bool = false) -> String {
        guard slide == nil, SlideFacts.removed(from: s) != s else { return filled(s) }
        return sample ? SlideFacts.preview(s) : ""
    }

    /// The message on screen, as it reads there. {time} and the like are filled as it is drawn.
    var messageText: String? { message.map { text(of: $0, on: slide) } }

    /// A message as it reads with a slide on screen.
    func text(of m: LiveMessage, on slide: Cue?) -> String {
        filled(m.text, keeping: store.show.messages.first { $0.id == m.id }?.ownFields ?? [], on: slide)
    }
}

extension Store {
    func facts(of p: Presentation, index: Int, count: Int, playlist: UUID?, item: Int?) -> SlideFacts {
        let pl = self.playlist(playlist)
        return SlideFacts(title: p.name, slide: index + 1, slides: count, playlist: pl?.name ?? "",
                          header: pl.flatMap { pl in item.map { pl.header(above: $0) } } ?? "")
    }

    /// The texts of the slide Next would show after this one, when something here shows them: the slide, or a text box of
    /// any theme a screen could put it in. They are what its boxes would show; one it has nothing for gives nothing.
    @MainActor func nextTexts(after cue: Live.Cue, for slide: Slide) -> [String: String] {
        guard SlideFacts.usesNext(slide.notes) || slide.elements.contains(where: { $0.kind == .text && SlideFacts.usesNext($0.text) })
                || show.themes.contains(where: { ([$0] + $0.layouts).contains { $0.boxes.contains { SlideFacts.usesNext($0.autoText) } } }),
              let to = Live.shared.step(from: cue, by: 1, crossItems: true), let p = presentation(to.presentationID) else { return [:] }
        let order = p.ordered()
        guard order.indices.contains(to.index) else { return [:] }
        // Without a next of its own: one slide ahead is as far as it looks.
        let facts = facts(of: p, index: to.index, count: order.count, playlist: to.playlistID, item: to.itemIndex)
        let next = facts.fill(order[to.index].slide), own = theme(for: p, slide: next), names = textBoxNames(own: own)
        var out: [String: String] = [:]
        func add(_ key: String, _ text: String) {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            out[key] = out[key].map { $0 + "\n" + text } ?? text
        }
        let main = TextBoxNames.key(names.main)
        for e in next.elements where e.kind == .text {
            add(names.isLanguage(e.name) != nil ? TextBoxNames.key(e.name) : main, e.text)
        }
        guard !out.isEmpty else { return [:] }
        // As on the slide itself, another language stands in for a main one it lacks.
        if out[main] == nil, own.boxIsLanguage, !own.showsOnlyNamed {
            out[main] = (own.languageOrder + names.order).first { names.isLanguage($0) == true && out[TextBoxNames.key($0)] != nil }.flatMap { out[TextBoxNames.key($0)] }
        }
        out[""] = out[main]
        for b in own.boxes where out[TextBoxNames.key(b.name)] == nil { add(TextBoxNames.key(b.name), facts.fill(b.autoText)) }
        return out
    }

    /// For the editors and pickers: what a slide knows now, in the playlist the operator is in when the presentation is in it.
    @MainActor func facts(of p: Presentation, slide: UUID) -> SlideFacts {
        let order = p.ordered(), ui = UIState.shared
        let item = Live.shared.itemIndex(of: p.id, in: ui.playlistID, near: ui.itemIndex)
        let at = order.firstIndex { $0.slide.id == slide } ?? 0, pl = item == nil ? nil : ui.playlistID
        var f = facts(of: p, index: at, count: order.count, playlist: pl, item: item)
        f.standsIn = true
        if order.indices.contains(at) {
            f.next = nextTexts(after: Live.Cue(presentationID: p.id, index: at, playlistID: pl, itemIndex: item), for: order[at].slide)
        }
        return f
    }

    @MainActor func filled(_ s: Slide, of p: Presentation) -> Slide { facts(of: p, slide: s.id).fill(s) }

    /// The slides in the order they play, filled in, for remotes.
    func filledOrder(_ p: Presentation) -> [PlaySlide] {
        let order = p.ordered()
        return order.map { ps in
            var ps = ps
            ps.slide = facts(of: p, index: ps.index, count: order.count, playlist: nil, item: nil).fill(ps.slide)
            return ps
        }
    }
}
