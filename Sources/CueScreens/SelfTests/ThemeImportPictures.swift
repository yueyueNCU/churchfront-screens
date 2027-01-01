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
