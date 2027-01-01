import AppKit
import Foundation

/// Themes in a church's ProPresenter 7 workspace: each is a folder in Themes with a file called
/// Theme, and its pictures in Assets. Every slide in it becomes a layout. The files are only read, never changed.
///
/// Field numbers, as found in the church's own files (the slides inside are laid out as in `ProPresenterImport`):
///
///     Theme file     3 slides (repeated)
///     Theme slide    1 base slide, 2 name, 3 actions (type 2 is the media behind it)
///     Base slide     1 elements, 4 draws its background color, 5 background color, 6 size
///     Slide element  1 graphics element, 4 what it is (bit 2 set for text), 6 what fills in its words
///                    (22 a slide number {1 is absent for this slide's, 2 for how many there are}, 24 the presentation's name)
///     Graphics       2 name, 3 bounds, 9 fill {1 color, 2 gradient, 3 media, 4 on, 5 effect}, 13 text
///     Text           3 attributes, 4 shadow {2 angle, 3 offset, 4 blur, 5 color, 6 opacity, 7 on}, 6 vertical alignment
///     Attributes     1 font, 3 color, 6 paragraph {1 alignment (0 left, 1 right, 2 center), 5 line height, 8 points
///                    between lines}, 7 letter spacing, 11 outline in percent of the size (negative keeps the letters filled), 12 its color
enum ProPresenterThemes {
    /// One theme as it would come in, its media still where ProPresenter keeps it.
    struct Found: Identifiable {
        var id: String { file.path }
        var file: URL
        var theme: Theme
        /// What won't look the same, in words.
        var notes: [String] = []
    }

    struct Report {
        var added: [String] = [], replaced: [String] = [], skipped: [String] = [], failed: [String] = []
        var layouts = 0
    }

    // MARK: Reading

    /// Every theme in a workspace, in its Themes folder, or in one theme's own folder.
    static func read(_ folder: URL) -> [Found] {
        let fm = FileManager.default
        let inWorkspace = folder.appendingPathComponent("Themes")
        let top = fm.fileExists(atPath: inWorkspace.path) ? inWorkspace : folder
        var files: [URL] = []
        if let e = fm.enumerator(at: top, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let u as URL in e where u.lastPathComponent == "Theme" && (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                files.append(u)
            }
        }
        let media = WorkspaceMedia(near: top)
        return files.compactMap { found($0, media: media) }
            .sorted { $0.theme.name.lowercased() < $1.theme.name.lowercased() }
    }

    static func found(_ file: URL, media: WorkspaceMedia) -> Found? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        let name = file.deletingLastPathComponent().lastPathComponent.precomposedStringWithCanonicalMapping
        return theme(named: name, from: data, file: file, media: media)
    }

    /// Nil when no slide in it has a text box: an effect alone makes no layout.
    static func theme(named name: String, from data: Data, file: URL, media: WorkspaceMedia) -> Found? {
        var layouts: [Theme] = [], notes: [String] = []
        for (i, slide) in PBMessage(data).messages(3).enumerated() {
            let title = ProPresenterImport.nonEmpty(slide.string(2))?.precomposedStringWithCanonicalMapping ?? "Layout \(i + 1)"
            guard var l = layout(slide, assets: file.deletingLastPathComponent().appendingPathComponent("Assets"), media: media, title: title, notes: &notes) else {
                notes.append(tr("\(title): left out, it has no text box"))
                continue
            }
            let taken = Set(layouts.map { TextBoxNames.key($0.name) })
            l.name = taken.contains(TextBoxNames.key(title)) ? (2...).lazy.map { "\(title) \($0)" }.first { !taken.contains(TextBoxNames.key($0)) }! : title
            layouts.append(l)
        }
        guard var t = layouts.first else { return nil }
        t.layoutName = t.name; t.name = name
        t.layouts = Array(layouts.dropFirst())
        return Found(file: file, theme: t, notes: notes)
    }

    private struct TextBox { var name: String; var autoText: String; var style: TextStyle; var box: Box }

    private static func layout(_ slide: PBMessage, assets: URL, media: WorkspaceMedia, title: String, notes: inout [String]) -> Theme? {
        guard let base = slide.message(1) else { return nil }
        let size = base.message(6)
        let sw = ProPresenterImport.positive(size?.double(1)) ?? canvasSize.width, sh = ProPresenterImport.positive(size?.double(2)) ?? canvasSize.height
        let sx = canvasSize.width / sw, sy = canvasSize.height / sh

        var texts: [TextBox] = [], numbers: [TextBox] = [], picture: MediaRef?, lost: [String] = []
        func lose(_ what: String) { if !lost.contains(what) { lost.append(what) } }
        for e in base.messages(1) {
            guard let g = e.message(1) else { continue }
            let b = g.message(3)
            let box = Box(x: (b?.message(1)?.double(1) ?? 0) * sx, y: (b?.message(1)?.double(2) ?? 0) * sy,
                          w: (b?.message(2)?.double(1) ?? 0) * sx, h: (b?.message(2)?.double(2) ?? 0) * sy)
            let fill = g.message(9), filled = fill?.bool(4) == true
            guard (e.int(4) ?? 0) & 2 != 0, let t = g.message(13) else {
                guard filled, box.w > 2, box.h > 2 else { continue }
                // A picture over the whole slide is the layout's background.
                if let m = fill?.message(3) {
                    guard let file = m.message(2) else { lose(tr("a camera or other live input")); continue }
                    guard let ref = media.find(file, assets: assets) else { lose(tr("a picture that wasn't found")); continue }
                    if picture == nil, box.w >= canvasSize.width * 0.95, box.h >= canvasSize.height * 0.95 { picture = ref } else { lose(tr("a picture")) }
                } else { lose(fill?.has(5) == true ? tr("a blur or color effect") : tr("a shape")) }
                continue
            }
            if filled { lose(tr("the color behind a text box")) }
            var tb = TextBox(name: ProPresenterImport.nonEmpty(g.string(2))?.precomposedStringWithCanonicalMapping ?? "",
                             autoText: "", style: style(t, scale: min(sx, sy)), box: box)
            let fixed = t.data(5).map(RTF.plainText) ?? "", link = e.message(6)
            if let n = link?.message(22) {
                tb.autoText = n.int(1) == 2 ? "{slides}" : "{slide}"
                if tb.name.isEmpty { tb.name = n.int(1) == 2 ? "Number of slides" : "Slide number" }
                numbers.append(tb)
            } else if fixed.contains(where: { !$0.isWhitespace }), !fixed.contains(where: { $0.isLetter || $0.isNumber }) {
                tb.autoText = fixed                                          // the line between two numbers, a quotation mark
                numbers.append(tb)
            } else {
                if link?.has(24) == true { tb.autoText = "{title}" }
                texts.append(tb)
            }
        }
        // The file doesn't say which box the words go in. The largest is taken to be it; of two about as large, the one with
        // the larger letters. The import window shows which, to change (`Theme.takeAsMain`), as it asks which boxes hold
        // another language.
        guard let widest = texts.map({ $0.box.w * $0.box.h }).max(),
              let main = texts.indices.filter({ texts[$0].box.w * texts[$0].box.h >= widest * 0.6 }).max(by: { texts[$0].style.size < texts[$1].style.size }) else { return nil }

        var l = Theme(name: title, text: texts[main].style, textBox: texts[main].box, background: .clear)
        l.boxName = texts[main].name
        if base.bool(4) == true, let c = base.message(5).flatMap(ProPresenterImport.color(from:)) { l.background = c }
        for t in texts.indices.filter({ $0 != main }).map({ texts[$0] }) + numbers {
            let name = t.name.isEmpty ? (t.autoText == "{title}" ? "Title" : "Text") : t.name
            let free = l.slot(name) == nil ? name : (2...).lazy.map { "\(name) \($0)" }.first { l.slot($0) == nil }!
            l.boxes.append(ThemeBox(name: free, isLanguage: false, text: t.style, box: t.box, autoText: t.autoText))
        }
        for a in slide.messages(3) where a.int(9) == 2 {
            guard let m = a.at(20, 5, 2) else { continue }
            if let ref = media.find(m, assets: assets) { picture = ref } else { lose(tr("a picture that wasn't found")) }
        }
        l.media = picture
        if !lost.isEmpty { notes.append(tr("\(title): without \(lost.joined(separator: ", "))")) }
        return l
    }

    /// A text box's look. It comes from the box's own attributes, since an empty one has no text to read it from.
    static func style(_ t: PBMessage, scale: Double) -> TextStyle {
        var st = TextStyle()
        st.shadow = false
        let a = t.message(3), font = a?.message(1)
        if let face = ProPresenterImport.nonEmpty(font?.string(1)) {
            st.font = ProPresenterImport.nonEmpty(font?.string(9)) ?? face
            if let f = NSFont(name: face, size: 12) {
                st.weight = RTF.weight(of: f)
                st.italic = f.fontDescriptor.symbolicTraits.contains(.italic)
            } else {
                st.weight = RTF.weight(named: face)
                st.italic = ["italic", "oblique"].contains { face.lowercased().contains($0) }
            }
        }
        let points = ProPresenterImport.positive(font?.double(2)) ?? 42
        st.size = max(8, (points * scale).rounded())
        st.color = a?.message(3).flatMap(ProPresenterImport.color(from:)) ?? .white
        switch a?.message(6)?.int(1) ?? 0 {
        case 1: st.hAlign = .trailing
        case 2: st.hAlign = .center
        default: st.hAlign = .leading
        }
        switch t.int(6) ?? 0 {
        case 0: st.vAlign = .top
        case 2: st.vAlign = .bottom
        default: st.vAlign = .middle
        }
        // Line height there is a multiple of the line, with points added to it or not; here it is points added.
        let multiple = ProPresenterImport.positive(a?.message(6)?.double(5)) ?? 1
        st.lineSpacing = (((multiple - 1) * points * 1.2 + (a?.message(6)?.double(8) ?? 0)) * scale).rounded()
        st.tracking = (a?.double(7) ?? 0) * scale
        let outline = abs(a?.double(11) ?? 0)
        if outline > 0 {
            st.outlineColor = a?.message(12).flatMap(ProPresenterImport.color(from:)) ?? .black
            st.outline = Self.outline(outline, of: st)
        }
        if let s = t.message(4), s.bool(7) == true {
            let angle = (s.double(2) ?? 315) * .pi / 180, offset = (s.double(3) ?? 0) * scale
            var shadow = TextShadow()
            shadow.x = (cos(angle) * offset).rounded(); shadow.y = (-sin(angle) * offset).rounded()
            shadow.blur = (s.double(4) ?? 0) * scale
            shadow.color = s.message(5).flatMap(ProPresenterImport.color(from:)) ?? .black
            shadow.color.a = s.double(6) ?? 1
            st.shadow = true; st.shadowStyle = shadow
        }
        return st
    }

    /// An outline there is drawn along the letter's edge, half of it inside; here all of it is outside. It is as wide as it
    /// was where it can be seen, and in the letters' own color it makes them only as heavy as they were.
    static func outline(_ percent: Double, of st: TextStyle) -> Double {
        percent * st.size / 100 * (st.outlineColor == st.color ? 0.5 : 1)
    }

    /// The fonts a theme uses that this Mac doesn't have.
    static func missingFonts(_ themes: [Theme]) -> [String] {
        let here = Set(NSFontManager.shared.availableFontFamilies)
        let used = Set(themes.flatMap { [$0] + $0.layouts }.flatMap { [$0.text.font] + $0.boxes.map(\.text.font) })
        return used.filter { !here.contains($0) && NSFont(name: $0, size: 12) == nil }.sorted()
    }

    // MARK: Bringing them in

    /// Adds themes to the library, with copies of their pictures, as one undo step. One with the name of a theme here is
    /// passed over, or takes its place: it keeps that theme's id and, by name, its layouts' ids, so what uses them still does.
    @MainActor
    static func add(_ found: [Found], replacing: Bool) -> Report {
        let store = Store.shared
        var r = Report(), themes = store.show.themes
        func here(_ name: String) -> Int? { themes.firstIndex { $0.name.caseInsensitiveCompare(name) == .orderedSame } }
        for f in found {
            let at = here(f.theme.name)
            if at != nil, !replacing { r.skipped.append(f.theme.name); continue }
            var t = f.theme
            do { try t.eachLayout { l in
                if let m = l.media { l.media?.path = try WorkspaceMedia.copy(m.url, into: store.mediaDir).path }
            } } catch { r.failed.append("\(t.name): \(error.localizedDescription)"); continue }
            if let at {
                let old = themes[at]
                t.id = old.id
                for i in t.layouts.indices { if let same = old.layout(named: t.layouts[i].name), same.id != old.id { t.layouts[i].id = same.id } }
                themes[at] = t
                r.replaced.append(t.name)
            } else {
                themes.append(t)
                r.added.append(t.name)
            }
            r.layouts += 1 + t.layouts.count
        }
        if themes != store.show.themes { store.endUndoBurst(); store.editShow { $0.themes = themes }; store.endUndoBurst() }
        return r
    }
}

/// Finds the files ProPresenter's documents point to. A workspace that has moved between computers points to places on all
/// of them, Windows ones too, so the file is looked for by its place in the workspace and then by its name.
struct WorkspaceMedia {
    /// The folder with Libraries, Media and Themes in it.
    let root: URL?
    /// Files in Media by name; a name two different files have isn't there, since either could be meant.
    private let byName: [String: URL]

    init(near folder: URL) {
        let fm = FileManager.default
        var dir = folder.standardizedFileURL, found: URL?
        while dir.path != "/" {
            if fm.fileExists(atPath: dir.appendingPathComponent("Media").path) { found = dir; break }
            dir = dir.deletingLastPathComponent()
        }
        root = found
        var names: [String: URL] = [:], twice = Set<String>()
        if let found, let e = fm.enumerator(at: found.appendingPathComponent("Media"), includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let u as URL in e where (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                let k = Self.key(u.lastPathComponent)
                if names.updateValue(u, forKey: k) != nil { twice.insert(k) }
            }
        }
        byName = names.filter { !twice.contains($0.key) }
    }

    /// `url` is ProPresenter's: 1 the whole path, 4 {2 the path inside the workspace}.
    func find(_ url: PBMessage?, assets: URL? = nil) -> MediaRef? {
        guard let url else { return nil }
        let whole = url.string(1).map(Self.plain), inside = url.message(4)?.string(2).map(Self.plain), names = Self.names(url)
        var tries: [URL] = []
        if let assets { tries += names.map { assets.appendingPathComponent($0) } }
        if let root, let inside { tries.append(root.appendingPathComponent(inside)) }
        if let whole, whole.hasPrefix("/") { tries.append(URL(fileURLWithPath: whole)) }
        tries += names.compactMap { byName[Self.key($0)] }
        var dir: ObjCBool = false
        return tries.first { FileManager.default.fileExists(atPath: $0.path, isDirectory: &dir) && !dir.boolValue }.flatMap(MediaRef.from(url:))
    }

    /// What the file is called in each path to it, mostly the same.
    static func names(_ url: PBMessage?) -> [String] {
        [url?.string(1), url?.message(4)?.string(2)].compactMap { $0.map(plain)?.split(separator: "/").last.map(String.init) }
    }

    /// A path with forward slashes, from a file URL or a Windows path.
    static func plain(_ s: String) -> String {
        if s.hasPrefix("file:") { return URL(string: s)?.path ?? s.dropFirst("file://".count).removingPercentEncoding ?? s }
        return s.replacingOccurrences(of: "\\", with: "/")
    }

    /// Cloud drives change marks a Windows file name can't have, so those don't count.
    private static func key(_ name: String) -> String {
        String(name.precomposedStringWithCanonicalMapping.lowercased().map { "'’\"“”:?*<>|".contains($0) ? "_" : $0 })
    }

    /// Copies a file into the library's Media folder, unless it is there already. Another file with its name gets a number.
    static func copy(_ file: URL, into media: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: media, withIntermediateDirectories: true)
        var dest = media.appendingPathComponent(file.lastPathComponent), n = 2
        func stamp(_ u: URL) -> [AnyHashable] {
            let a = try? fm.attributesOfItem(atPath: u.path)
            return [a?[.size] as? Int, a?[.modificationDate] as? Date]
        }
        while fm.fileExists(atPath: dest.path) {
            // A copy keeps its file's date, so large videos aren't read again to find out.
            if stamp(dest) == stamp(file) { return dest }
            if fm.contentsEqual(atPath: dest.path, andPath: file.path) { return dest }
            dest = media.appendingPathComponent("\(file.deletingPathExtension().lastPathComponent) \(n).\(file.pathExtension)")
            n += 1
        }
        try fm.copyItem(at: file, to: dest)
        return dest
    }
}

// MARK: - What the file doesn't say

extension Theme {
    /// A layout's boxes that wait for a slide's words, apart from the main one.
    var wordBoxes: [ThemeBox] { boxes.filter(\.autoText.isEmpty) }

    /// The layouts with more than one place for a slide's words, where the operator has something to choose.
    var layoutsToChoose: [Theme] { allLayouts.filter { !$0.wordBoxes.isEmpty } }

    /// Another box becomes this layout's main one, and the main one takes its place in the list.
    mutating func takeAsMain(_ box: UUID) {
        guard let i = boxes.firstIndex(where: { $0.id == box }), boxes[i].autoText.isEmpty else { return }
        let b = boxes[i]
        var old = ThemeBox(id: b.id, name: boxName, isLanguage: false, text: text, box: textBox)
        boxName = b.name; text = b.text; textBox = b.box
        if old.name.isEmpty { old.name = (["Text"] + (2...99).map { "Text \($0)" }).first { n in n != boxName && slot(n).map { $0 == i + 1 } ?? true } ?? "Text" }
        boxes[i] = old
    }

    /// Whether a box of that name holds another language, in every layout that has it.
    mutating func setLanguage(_ on: Bool, named name: String) {
        eachLayout { l in
            for i in l.boxes.indices where l.boxes[i].autoText.isEmpty && TextBoxNames.key(l.boxes[i].name) == TextBoxNames.key(name) { l.boxes[i].isLanguage = on }
        }
    }

    /// Chosen as they are in a theme here already, so bringing in a newer version of it asks nothing twice.
    mutating func choose(as here: Theme) {
        eachLayout { l in
            guard let was = here.layout(named: l.layoutName.isEmpty ? l.name : l.layoutName) else { return }
            if !was.boxName.isEmpty, let b = l.wordBoxes.first(where: { TextBoxNames.key($0.name) == TextBoxNames.key(was.boxName) }) { l.takeAsMain(b.id) }
            for i in l.boxes.indices where l.boxes[i].autoText.isEmpty {
                if let s = was.slot(l.boxes[i].name), s > 0 { l.boxes[i].isLanguage = was.boxes[s - 1].isLanguage }
            }
        }
    }
}
