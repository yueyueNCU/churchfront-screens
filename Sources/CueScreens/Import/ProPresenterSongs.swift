import AppKit
import Foundation

/// Presentations from a church's ProPresenter 7 workspace, looking as they do there: every text box with its name, place,
/// font and size, the pictures on a slide, and a copy of each background. `ProPresenterImport` reads the rest of a file
/// (groups, arrangements, CCLI) and lets words follow a theme, which suits a file dropped on the window.
///
/// The files don't say what a library holds, so whoever imports them says it for each. They are only read, never changed.
///
/// Field numbers beside those in `ProPresenterImport` and `ProPresenterThemes`, as found in the church's own files:
///
///     Base slide      1 elements, the one in front first
///     Slide element   6 what fills in its words (4 a clock, 22 a slide number, 24 the presentation's name)
///     Graphics        5 opacity, 8 shape {3 {1 its kind, 1 for a rectangle}}, 9 fill {2 gradient {4 stops {1 color}}}
///     Action          9 type: 2 media, 11 slide (5 clear, 6 prop and 23 macro are in `WorkspaceProps`)
enum ProPresenterSongs {
    /// One library: a folder in Libraries.
    struct Folder: Identifiable, Hashable {
        var id: String { url.path }
        var url: URL
        var files: [URL]
        var name: String { url.lastPathComponent.precomposedStringWithCanonicalMapping }
    }

    /// What doesn't come in from a file, or can't look the same.
    enum Loss: Hashable, Comparable {
        case macros, actions, gradient, shape, effect, liveInput, link
        case media(String), prop(String)

        var title: String {
            switch self {
            case .media(let name): tr("Not found: \(name)")
            case .prop(let name): tr("Prop not found: \(name)")
            case .macros: tr("Runs a macro. What it does to props comes in, the rest doesn't.")
            case .actions: tr("Another action on a slide isn't brought in")
            case .gradient: tr("A gradient comes in as one color")
            case .shape: tr("A shape comes in as a rectangle")
            case .effect: tr("A blur or color effect is left out")
            case .liveInput: tr("A camera or other live input is left out")
            case .link: tr("Words that fill themselves in come in as they were last")
            }
        }
    }

    struct Found {
        var presentation: Presentation
        var losses: Set<Loss>
        var fonts: Set<String>
        /// The overlays its slides show.
        var props: [Prop] = []
    }

    struct Report {
        var added: [String] = [], updated: [String] = [], skipped: [String] = [], failed: [String] = []
        /// The presentations each loss is in.
        var losses: [Loss: [String]] = [:]
        var fonts: [String] = []
        /// The overlays that came in, and the workspace's props that nothing read here shows.
        var props: [String] = [], unusedProps: [String] = []
        /// The Library folders presentations were put in.
        var folders: [String] = []
        var stopped = false
    }

    // MARK: Finding them

    /// The libraries of a workspace, of its Libraries folder, or one library by itself. Files in no folder are together.
    static func folders(in folder: URL) -> [Folder] {
        let fm = FileManager.default
        let inWorkspace = folder.appendingPathComponent("Libraries")
        let top = (fm.fileExists(atPath: inWorkspace.path) ? inWorkspace : folder).standardizedFileURL
        guard let e = fm.enumerator(at: top, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var files: [String: [URL]] = [:]
        for case let u as URL in e where u.pathExtension.lowercased() == "pro" {
            let inside = u.standardizedFileURL.pathComponents.dropFirst(top.pathComponents.count)
            files[inside.count > 1 ? inside.first! : "", default: []].append(u)
        }
        return files.map { name, list in
            Folder(url: name.isEmpty ? top : top.appendingPathComponent(name),
                   files: list.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending })
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// What a file's presentation is called here.
    static func name(of file: URL) -> String {
        ProPresenterImport.cleanTitle(file.deletingPathExtension().lastPathComponent.precomposedStringWithCanonicalMapping)
    }

    // MARK: Reading

    /// `copy` puts a file it uses in the library.
    static func read(_ file: URL, media: WorkspaceMedia, props: WorkspaceProps = WorkspaceProps(in: nil), copy: @escaping (MediaRef) throws -> MediaRef) throws -> Found {
        let data: Data
        do { data = try Data(contentsOf: file) } catch { throw ImportError.unreadable(file.lastPathComponent) }
        var losses = Set<Loss>(), failure: Error?, overlays: [UUID: Prop?] = [:]
        func bring(_ url: PBMessage?) -> MediaRef? {
            guard let ref = media.find(url) else {
                losses.insert(.media(WorkspaceMedia.names(url).first ?? tr("a file without a name")))
                return nil
            }
            do { return try copy(ref) } catch { failure = error; return nil }
        }
        var p = try ProPresenterImport.presentation(from: data, url: file) { cue, slide in
            slide.media = nil
            let effect = props.effect(of: cue.messages(10))
            losses.formUnion(effect.missing.map(Loss.prop))
            if effect.otherMacros { losses.insert(.macros) }
            if effect.clears { slide.actions.append(.clear(.props)) }
            for id in effect.shows {
                if overlays[id] == nil { overlays[id] = .some(props.overlay(id, losses: &losses, bring: bring)) }
                if overlays[id] != .some(nil) { slide.actions.append(.showProp(id)) }
            }
            for a in cue.messages(10) {
                switch a.int(9) ?? 0 {
                case 11:
                    guard let base = a.at(23, 2, 1) else { continue }
                    slide.elements = elements(of: base, losses: &losses, bring: bring)
                    if base.bool(4) == true { slide.background = base.message(5).flatMap(ProPresenterImport.color(from:)) }
                case 2:
                    guard let m = a.at(20, 5) else { continue }
                    if let url = m.message(2) { if slide.media == nil { slide.media = bring(url) } } else { losses.insert(.liveInput) }
                case 6, 23: break
                case 5 where a.message(26)?.int(2) == 4: break
                default: losses.insert(.actions)
                }
            }
        }
        if let failure { throw failure }
        p.name = name(of: file)
        let shown = overlays.values.compactMap { $0 }
        let styles = p.groups.flatMap(\.slides).flatMap(\.elements) + shown.flatMap(\.elements)
        return Found(presentation: p, losses: losses,
                     fonts: Set(styles.compactMap { $0.style?.font } + styles.flatMap { $0.spans ?? [] }.compactMap(\.font)), props: shown)
    }

    static func elements(of base: PBMessage, losses: inout Set<Loss>, bring: (PBMessage?) -> MediaRef?) -> [SlideElement] {
        let size = base.message(6)
        let sx = canvasSize.width / (ProPresenterImport.positive(size?.double(1)) ?? canvasSize.width)
        let sy = canvasSize.height / (ProPresenterImport.positive(size?.double(2)) ?? canvasSize.height)
        var out: [SlideElement] = []
        for e in base.messages(1).reversed() {                               // here the last is in front
            guard let g = e.message(1) else { continue }
            let b = g.message(3)
            var box = Box(x: (b?.message(1)?.double(1) ?? 0) * sx, y: (b?.message(1)?.double(2) ?? 0) * sy,
                          w: (b?.message(2)?.double(1) ?? 0) * sx, h: (b?.message(2)?.double(2) ?? 0) * sy)
            guard box.w > 2, box.h > 2 else { continue }
            if box == .safe { box.h -= 1 }                                   // `.safe` itself means "in the theme's box"
            let name = ProPresenterImport.nonEmpty(g.string(2))?.precomposedStringWithCanonicalMapping ?? ""
            let opacity = g.double(5) ?? 0                                   // left out when it is 0

            if let fill = g.message(9), fill.bool(4) == true {
                var back = SlideElement(kind: .shape, box: box)
                back.name = name; back.opacity = opacity
                if g.at(8, 3)?.int(1) ?? 1 != 1 { losses.insert(.shape) }
                if let m = fill.message(3) {
                    back.kind = .media
                    if let url = m.message(2) { back.media = bring(url) } else { losses.insert(.liveInput) }
                } else if let stops = fill.message(2)?.messages(4).compactMap({ $0.message(1).flatMap(ProPresenterImport.color(from:)) }), !stops.isEmpty {
                    let n = Double(stops.count)
                    back.fill = RGBA(r: stops.map(\.r).reduce(0, +) / n, g: stops.map(\.g).reduce(0, +) / n,
                                     b: stops.map(\.b).reduce(0, +) / n, a: stops.map(\.a).reduce(0, +) / n)
                    losses.insert(.gradient)
                } else if fill.has(1) {
                    back.fill = fill.message(1).flatMap(ProPresenterImport.color(from:)) ?? .black
                } else { losses.insert(.effect) }
                if back.media != nil || back.fill != nil { out.append(back) }
            }

            guard (e.int(4) ?? 0) & 2 != 0, let t = g.message(13) else { continue }
            var text = words(t, scale: min(sx, sy))
            if let link = e.message(6) {
                let token = link.message(22).map { $0.int(1) == 2 ? "{slides}" : "{slide}" } ?? (link.has(24) ? "{title}" : link.has(4) ? "{time}" : nil)
                if let token { text.text = token; text.spans = nil } else if !text.text.isEmpty { losses.insert(.link) }
            }
            guard !text.text.isEmpty else { continue }
            text.name = name; text.box = box; text.opacity = opacity
            text.box = room(for: text)
            out.append(text)
        }
        // Words in a row hide nothing of each other, so they go in the order they are read.
        var at = 0
        while at < out.count {
            let end = out[at...].firstIndex { $0.kind != .text } ?? out.count
            out.replaceSubrange(at..<end, with: out[at..<end].enumerated()
                .sorted { ($0.element.box.y, $0.element.box.x, $0.offset) < ($1.element.box.y, $1.element.box.x, $1.offset) }.map(\.element))
            at = end + 1
        }
        return out
    }

    /// The words of a text box and their look. The box's attributes say how the whole is set; the words have their own
    /// font, size and color, which are what is seen when the two disagree.
    private static func words(_ t: PBMessage, scale: Double) -> SlideElement {
        var style = ProPresenterThemes.style(t, scale: scale)
        guard let rtf = t.data(5) else { return SlideElement(style: style) }
        guard let a = RTF.attributed(rtf), let first = RTF.style(a, scale: scale) else {
            return SlideElement(text: RTF.plainText(rtf), style: style)
        }
        // With a font this Mac lacks, the words come with another in its place, which says nothing of theirs.
        let known = fontNames(in: rtf).allSatisfy(isHere)
        style.size = first.size; style.hAlign = first.hAlign
        // Black is read as no color at all. The first words without one have the box's.
        let ns = a.string as NSString, mac = rtf.range(of: Data("\\cocoartf".utf8)) != nil
        let start = ns.rangeOfCharacter(from: .whitespacesAndNewlines.inverted).location
        let ink = start == NSNotFound ? nil : color(a.attributes(at: start, effectiveRange: nil), mac: mac)
        if let ink { style.color = ink }
        let plain = ink == nil ? style.color : .black
        if style.outline > 0 { style.outline = ProPresenterThemes.outline(abs(t.message(3)?.double(11) ?? 0), of: style) }
        if known { style.font = first.font; style.weight = first.weight; style.italic = first.italic }

        var spans: [TextSpan] = []
        a.enumerateAttributes(in: NSRange(location: 0, length: a.length)) { attrs, range, _ in
            var span = TextSpan(text: ns.substring(with: range))
            defer { spans.append(span) }
            guard span.text.contains(where: { !$0.isWhitespace }),
                  let run = RTF.style(a.attributedSubstring(from: range), scale: scale) else { return }
            if abs(run.size - first.size) >= 1 { span.scale = run.size / first.size }
            let color = color(attrs, mac: mac) ?? plain
            if color != style.color { span.color = color }
            if ((attrs[.underlineStyle] as? NSNumber)?.intValue ?? 0) != 0 { span.underline = true }
            if ((attrs[.strikethroughStyle] as? NSNumber)?.intValue ?? 0) != 0 { span.strike = true }
            guard known else { return }
            if run.font != first.font { span.font = run.font }
            if (run.weight >= 600) != (first.weight >= 600) { span.bold = run.weight >= 600 }
            if run.italic, !first.italic { span.italic = true }
        }
        var e = SlideElement(text: RTF.text(a), style: style)
        let fitted = RichText.fit(spans, to: e.text)
        if fitted.contains(where: { !$0.look.isPlain }) { e.spans = fitted }
        return e
    }

    /// The color words are in, nil when they have none. A Mac writes a color table in its older color space
    /// and is read right; Windows writes plain sRGB numbers, which would come out lighter.
    private static func color(_ attrs: [NSAttributedString.Key: Any], mac: Bool) -> RGBA? {
        guard let c = (attrs[.foregroundColor] as? NSColor)?.usingColorSpace(mac ? .sRGB : .genericRGB) else { return nil }
        return RGBA(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent), a: Double(c.alphaComponent))
    }

    /// The names in the font table.
    static func fontNames(in rtf: Data) -> [String] {
        let s = String(decoding: rtf, as: UTF8.self)
        guard let table = s.range(of: "{\\fonttbl") else { return [] }
        var depth = 0, out: [String] = [], current = ""
        for c in s[table.lowerBound...] {
            switch c {
            case "{": depth += 1; current = ""
            case "}", ";":
                let name = current.split(separator: " ", maxSplits: 1).last.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if current.contains(" "), !name.isEmpty { out.append(name) }
                current = ""
                if c == "}" { depth -= 1 }
            default: current.append(c)
            }
            if depth == 0 { break }
        }
        return out
    }

    static func isHere(_ font: String) -> Bool {
        NSFont(name: font, size: 12) != nil || NSFontManager.shared.availableFontFamilies.contains(font)
    }

    /// ProPresenter lets words run over the edge of a box that is too small, where this app makes them smaller. To keep
    /// their size, the box takes the room they need, as far as the slide goes, away from the side they are held to.
    static func room(for e: SlideElement) -> Box {
        guard let style = e.style, !e.text.contains("{") else { return e.box }
        let need = height(of: e.text, spans: e.spans, style: style, width: e.box.w)
        var b = e.box
        guard need > b.h else { return b }
        let bottom = b.y + b.h
        switch style.vAlign {
        case .top: b.h = need
        case .bottom: b.y = bottom - need; b.h = need
        default: b.y -= (need - b.h) / 2; b.h = need
        }
        let top = min(e.box.y, max(0, b.y)), end = max(bottom, min(canvasSize.height, b.y + b.h))
        return Box(x: b.x, y: top, w: b.w, h: end - top)
    }

    private static func height(of text: String, spans: [TextSpan]?, style: TextStyle, width: Double) -> Double {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = max(0, style.lineSpacing)
        let out = NSMutableAttributedString()
        for s in spans ?? [TextSpan(text: text)] {
            let size = style.size * (s.scale ?? 1), heavy = s.bold ?? (style.weight >= 600)
            let d = NSFontDescriptor(fontAttributes: [.family: s.font ?? style.font, .traits: [NSFontDescriptor.TraitKey.weight: heavy ? 0.4 : 0]])
            out.append(NSAttributedString(string: s.text, attributes: [.font: NSFont(descriptor: d, size: size) ?? .systemFont(ofSize: size),
                                                                       .kern: style.tracking, .paragraphStyle: para]))
        }
        let r = out.boundingRect(with: CGSize(width: width, height: 100_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return (r.height * 1.04).rounded(.up)
    }

    // MARK: Bringing them in

    /// The media files copied so far, so one that many songs share is looked at once.
    private final class Copies: @unchecked Sendable {
        let dir: URL
        private var done: [String: String] = [:]
        init(_ dir: URL) { self.dir = dir }
        func copy(_ m: MediaRef) throws -> MediaRef {
            var m = m
            if let to = done[m.path] { m.path = to; return m }
            let to = try WorkspaceMedia.copy(m.url, into: dir).path
            done[m.path] = to
            m.path = to
            return m
        }
    }

    /// Adds the presentations of each folder as the type chosen for it. One whose name is here already is passed over, or
    /// gets the file's slides and keeps the rest (its id, theme and transitions), so playlists still have it. `progress` is told how
    /// many files are done and says whether to go on.
    ///
    /// The props their slides show come in as overlays, once each. One that is here already stays as it is, or is made like
    /// the file's when updating.
    ///
    /// The presentations of a library in `keeping` (by `Folder.id`) go in a Library folder with its name, the same one
    /// each time (LibraryFolders.swift). One passed over stays where it is.
    @MainActor
    static func add(_ folders: [(Folder, PresentationKind)], updating: Bool, keeping: Set<String> = [],
                    progress: (Int) -> Bool = { _ in true }) async -> Report {
        let store = Store.shared
        var r = Report(), fonts = Set<String>(), done = 0, here: [String: UUID] = [:], now = Set<String>()
        for p in store.presentations { here[p.name.lowercased()] = p.id }
        guard let first = folders.first?.0.url else { return r }
        let media = await Task.detached { WorkspaceMedia(near: first) }.value, copies = Copies(store.mediaDir)
        let workspace = await Task.detached { WorkspaceProps(in: media.root) }.value
        var shown = Set<UUID>()
        for (folder, kind) in folders {
            var into: UUID?
            for file in folder.files {
                guard progress(done) else { r.stopped = true; break }
                done += 1
                let name = name(of: file), key = name.lowercased(), old = here[key]
                if now.contains(key) || (old != nil && !updating) { r.skipped.append(name); continue }
                let result = await Task.detached { Result { try read(file, media: media, props: workspace) { try copies.copy($0) } } }.value
                switch result {
                case .failure(let e): r.failed.append("\(file.lastPathComponent): \(e.localizedDescription)")
                case .success(let f):
                    var p = f.presentation
                    // Read again: it may have changed while the file was read.
                    if let old, var was = store.presentation(old) {
                        was.groups = p.groups; was.arrangements = p.arrangements; was.arrangementID = p.arrangementID; was.ccli = p.ccli
                        p = was
                        r.updated.append(name)
                    } else {
                        p.id = UUID()
                        r.added.append(name)
                    }
                    p.kind = kind
                    store.endUndoBurst()
                    for prop in f.props where shown.insert(prop.id).inserted {
                        let at = store.show.props.firstIndex { $0.id == prop.id }
                        guard at == nil || updating else { continue }
                        r.props.append(prop.name)
                        store.editShow { s in
                            guard let at else { s.props.append(prop); return }
                            s.props[at].name = prop.name; s.props[at].elements = prop.elements
                        }
                    }
                    store.endUndoBurst()
                    store.update(p)
                    if keeping.contains(folder.id) {
                        if into == nil { into = store.libraryFolder(named: folder.name); r.folders.append(folder.name) }
                        store.file([p.id], inFolder: into)
                    }
                    now.insert(key)
                    for l in f.losses { r.losses[l, default: []].append(name) }
                    fonts.formUnion(f.fonts)
                }
            }
        }
        _ = progress(done)
        // Files passed over weren't read, so what they showed when they came in counts too.
        let used = shown.union(store.show.props.map(\.id))
        if !now.isEmpty { r.unusedProps = workspace.props.filter { !used.contains($0.key) }.map(\.value.name).sorted() }
        r.fonts = fonts.filter { !isHere($0) }.sorted()
        return r
    }
}
