// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// CUESCREENS_THEMEIMPORTSHOTS=<dir> with CUESCREENS_THEMEIMPORT_FROM=<workspace> (with CUESCREENS_TOOLTEST, on a throwaway
/// library): reads the themes there, brings them in, and draws the import window and every layout, to look at.
@MainActor
enum ThemeImportPictures {
    static func run(_ dir: URL) async -> [String: Any] {
        guard let from = ProcessInfo.processInfo.environment["CUESCREENS_THEMEIMPORT_FROM"] else { return [:] }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let folder = URL(fileURLWithPath: from)
        let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 860, height: 760), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: ThemeImportSheet(folder: folder).preferredColorScheme(.dark))
        w.orderFront(nil)
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        picture(of: w, to: dir.appendingPathComponent("import.png"))
        w.close()
        let found = ProPresenterThemes.read(folder)
        let r = ProPresenterThemes.add(found, replacing: false)
        for t in Store.shared.show.themes where r.added.contains(t.name) {
            let all = t.allLayouts
            let sheet = LazyVGrid(columns: Array(repeating: GridItem(.fixed(300), spacing: 10), count: 4), spacing: 10) {
                ForEach(all) { l in
                    VStack(alignment: .leading, spacing: 3) {
                        LayoutPicture(slide: ThemeCanvas.slide(.song, in: l), layout: l).frame(width: 300, height: 169)
                        Text(verbatim: l.layoutName).font(.system(size: 12))
                    }
                }
            }.padding(12).background(Color(white: 0.35))
            let v = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 1254, height: CGFloat((all.count + 3) / 4) * 205 + 24), styleMask: [.borderless], backing: .buffered, defer: false)
            v.isReleasedWhenClosed = false
            v.contentView = NSHostingView(rootView: sheet)
            v.orderFront(nil)
            try? await Task.sleep(nanoseconds: 900_000_000)
            picture(of: v, to: dir.appendingPathComponent("theme-\(t.name).png"))
            v.close()
        }
        // What is asked about the themes with the most places for words, open.
        func places(_ t: Theme) -> Int { t.allLayouts.map(\.wordBoxes.count).max() ?? 0 }
        for t in Store.shared.show.themes.sorted(by: { places($0) > places($1) }).prefix(3) {
            let v = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 620, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
            v.isReleasedWhenClosed = false
            v.contentView = NSHostingView(rootView: ThemeImportChoices(theme: .constant(t), open: true).padding(14).frame(maxHeight: .infinity, alignment: .top)
                .background(Signal.bg).foregroundStyle(Signal.ink).preferredColorScheme(.dark))
            v.orderFront(nil)
            try? await Task.sleep(nanoseconds: 700_000_000)
            picture(of: v, to: dir.appendingPathComponent("choices-\(t.name).png"))
            v.close()
        }
        // The theme editor's text boxes, with one that fills itself in picked.
        if let l = Store.shared.show.themes.flatMap(\.allLayouts).first(where: { $0.boxes.contains { $0.autoText == "{slides}" } }) {
            DesignWindow.shared.box = l.boxes.first { $0.autoText == "{title}" }?.id
            let v = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 360, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
            v.isReleasedWhenClosed = false
            v.contentView = NSHostingView(rootView: ThemeBoxesInspector(theme: .constant(l)).padding(14).frame(maxHeight: .infinity, alignment: .top)
                .background(Signal.bg).foregroundStyle(Signal.ink).preferredColorScheme(.dark))
            v.orderFront(nil)
            try? await Task.sleep(nanoseconds: 900_000_000)
            picture(of: v, to: dir.appendingPathComponent("boxes.png"))
            v.close()
            DesignWindow.shared.box = nil
        }
        return ["added": r.added, "skipped": r.skipped, "failed": r.failed, "layouts": r.layouts,
                "notes": Dictionary(found.map { ($0.theme.name, $0.notes) }, uniquingKeysWith: { a, _ in a }),
                "missing_fonts": ProPresenterThemes.missingFonts(found.map(\.theme))]
    }

    private static func picture(of w: NSWindow, to url: URL) {
        guard let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
