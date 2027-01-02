// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// Playlists picked from a ProPresenter workspace written here: headers, folders, filled and empty placeholders, arrangements,
/// what isn't found, and a second import. Runs as part of the main suite (BugfixSelfTest).
@MainActor
enum PlaylistImportSelfTest {
    private typealias T = ThemeImportSelfTest
    private typealias S = SongImportSelfTest
    private typealias PB = ThemeImportSelfTest.PB

    private static func item(_ name: String, _ more: (Int, PB)...) -> (Int, PB) { (1, .msg([(1, .msg([(1, .str("i"))])), (2, .str(name))] + more)) }
    private static func linked(_ path: String, arrangement: String? = nil) -> (Int, PB) {
        (4, .msg([(1, T.file("C:\\x\\" + path, inside: "Libraries/" + path))] + (arrangement.map { [(2, .msg([(1, .str($0))]))] } ?? [])))
    }
    /// A placeholder, filled as a template's are.
    private static func slot(_ held: (Int, PB)? = nil) -> (Int, PB) { (8, .msg(held.map { [$0] } ?? [])) }
    private static func playlist(_ name: String, _ items: [(Int, PB)]) -> (Int, PB) { (1, .msg([(2, .str(name)), (13, .msg(items))])) }

    static func run(_ check: (String, Bool) -> Void) async {
        let fm = FileManager.default, store = Store.shared, before = Set(store.presentations.map(\.id)), show = store.show
        let root = fm.temporaryDirectory.appendingPathComponent("playlist-import-\(UUID().uuidString)")
        defer {
            try? fm.removeItem(at: root)
            for p in store.presentations where !before.contains(p.id) { store.delete(p.id) }
            store.editShow { $0 = show }
        }
        func write(_ path: String, _ d: Data) {
            let u = root.appendingPathComponent(path)
            try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: u)
        }
        func song(_ words: String) -> Data { S.song([S.cue("a", [S.text("", .full, words)])], ids: ["a"]) }
        let short = "0B5A3C52-7E43-4B0E-8C7B-1D1E6E1F0A01", first = "0B5A3C52-7E43-4B0E-8C7B-1D1E6E1F0A02"
        func arrangement(_ id: String, _ name: String) -> (Int, PB) { (11, .msg([(1, .msg([(1, .str(id))])), (2, .str(name)), (3, .msg([(1, .str("g"))]))])) }
        write("Media/Assets/x.txt", Data())
        write("Libraries/詩歌/Picked Song.pro", song("One") + T.bytes([arrangement(first, "Whole"), arrangement(short, "Short")]))
        write("Libraries/詩歌/Unpicked Song.pro", song("Two"))
        write("Libraries/版面/Picked Cover.pro", song("Three"))
        func write(_ playlists: [(Int, PB)]) {
            write("Playlists/Library", T.bytes([(3, .msg([(2, .str("PLAYLIST")), (12, .msg(playlists))]))]))
        }
        let sunday = playlist("Import Sunday", [
            item("Welcome", (3, .msg([(1, T.color(1, 0, 0))]))),
            item("Picked Cover", slot(item("Picked Cover", linked("版面/Picked Cover.pro")))),
            item("Picked Song", linked("詩歌/Picked Song.pro", arrangement: short)),
            item("Picked Song", slot(item("Picked Song", linked("詩歌/Picked Song.pro", arrangement: UUID().uuidString)))),
            item("Sermon", slot()), item("Gone", linked("詩歌/Gone.pro")), item("A video", (6, .msg([(1, .int(1))]))),
        ])
        write([sunday, (1, .msg([(2, .str("2026")), (12, .msg([playlist("Import Advent", [item("Unpicked Song", linked("詩歌/Unpicked Song.pro"))])]))]))])

        typealias I = ProPresenterPlaylistImport
        check("playlistImport.isWorkspace", ProPresenterPlaylists.isWorkspace(root))
        let found = I.read(workspace: root)
        guard found.count == 2, found[0].items.count == 7 else { check("playlistImport.read", false); return }
        check("playlistImport.read", found.map(\.name) == ["Import Sunday", "Import Advent"] && found.map(\.folder) == ["", "2026"])
        check("playlistImport.filledPlaceholder", found[0].files.map(\.lastPathComponent) == ["Picked Cover.pro", "Picked Song.pro", "Picked Song.pro"]
              && found[0].items[4] == .placeholder("Sermon"))
        check("playlistImport.notFound", found[0].lost == ["Gone"] && found[0].items[6] == .other("A video"))

        // Only what the picked one needs, each file once.
        let needed = I.needed(by: [found[0]], here: [], in: root)
        check("playlistImport.needed", Set(needed.map(\.name)) == ["版面", "詩歌"] && needed.allSatisfy { $0.files.count == 1 })
        check("playlistImport.hereAlready", I.needed(by: [found[0]], here: ["picked song", "picked cover"], in: root).isEmpty)
        guard let songs = needed.first(where: { $0.name == "詩歌" }) else { return }

        // The cover's library is left out.
        let r = await I.add([found[0]], songs: [(songs, .song)], updating: false)
        guard let pl = store.show.playlists.first(where: { $0.name == "Import Sunday" }), pl.items.count == 7,
              let p = store.presentations.first(where: { $0.name == "Picked Song" }) else { check("playlistImport.added", false); return }
        check("playlistImport.added", r.added == ["Import Sunday"] && r.songs.added == ["Picked Song"] && !store.show.playlists.contains { $0.name == "Import Advent" }
              && !store.presentations.contains { $0.name == "Unpicked Song" })
        check("playlistImport.order", pl.items.map(\.kind) == [.header("Welcome"), .placeholder("Picked Cover"), .presentation(p.id), .presentation(p.id),
                                                               .placeholder("Sermon"), .placeholder("Gone"), .placeholder("A video")])
        check("playlistImport.headerColor", pl.items[0].color == RGBA(r: 1, g: 0, b: 0))
        check("playlistImport.arrangement", p.arrangements.first { $0.id == pl.items[2].arrangementID }?.name == "Short" && pl.items[3].arrangementID == nil)
        check("playlistImport.says", r.lost == ["Import Sunday: Gone"] && r.left == ["Import Sunday: Picked Cover"] && r.others == ["Import Sunday: A video"])

        // Again: passed over, or given the file's items with its own id and those of the items it still has.
        let passed = await I.add([found[0]], songs: [], updating: false)
        check("playlistImport.passedOver", passed.skipped == ["Import Sunday"] && store.show.playlists.first { $0.id == pl.id } == pl)
        let cover = I.needed(by: [found[0]], here: ["picked song"], in: root)
        store.editShow { s in if let i = s.playlists.firstIndex(where: { $0.id == pl.id }) { s.playlists[i].items.removeLast(3) } }
        let again = await I.add([found[0]], songs: cover.map { ($0, .other) }, updating: true), now = store.show.playlists.first { $0.id == pl.id }
        check("playlistImport.updated", again.updated == ["Import Sunday"] && again.left.isEmpty && now?.items.count == 7
              && now?.items[2].id == pl.items[2].id && now?.items[3].id == pl.items[3].id && store.show.playlists.filter { $0.name == "Import Sunday" }.count == 1)
        if case .presentation? = now?.items[1].kind { check("playlistImport.placeholderFilled", true) } else { check("playlistImport.placeholderFilled", false) }

        // Stopping makes no playlist. Then its folder comes with it, and a file that is gone is found by name in the library.
        let advent = I.needed(by: [found[1]], here: [], in: root).map { ($0, PresentationKind.song) }
        let stopped = await I.add([found[1]], songs: advent, updating: false) { _ in false }
        check("playlistImport.stop", stopped.stopped && !store.show.playlists.contains { $0.name == "Import Advent" })
        _ = await I.add([found[1]], songs: advent, updating: false)
        let folder = store.show.playlistFolders.first { $0.name == "2026" }
        check("playlistImport.folder", folder?.items == store.show.playlists.filter { $0.name == "Import Advent" }.map(\.id))
        try? fm.removeItem(at: root.appendingPathComponent("Libraries/詩歌/Unpicked Song.pro"))
        let gone = await I.add([I.read(workspace: root)[1]], songs: [], updating: true)
        check("playlistImport.goneButHere", gone.lost.isEmpty && store.show.playlists.first { $0.name == "Import Advent" }?.items.count == 1)
    }

    /// CUESCREENS_PLAYLISTIMPORTSHOTS=<dir> with CUESCREENS_PLAYLISTIMPORT_FROM=<workspace> (with CUESCREENS_TOOLTEST, on a
    /// throwaway library): draws the window with the last playlist picked, brings it in with every library as Other, and draws the end.
    static func pictures(_ dir: URL) async -> [String: Any] {
        guard let from = ProcessInfo.processInfo.environment["CUESCREENS_PLAYLISTIMPORT_FROM"] else { return [:] }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let folder = URL(fileURLWithPath: from), found = ProPresenterPlaylistImport.read(workspace: folder)
        guard let last = found.last else { return ["playlists": 0] }
        func draw(_ view: some View, to name: String) async {
            let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 760, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: view.preferredColorScheme(.dark))
            w.orderFront(nil)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name))
            }
            w.close()
        }
        await draw(ImportSheet(), to: "import.png")
        await draw(PlaylistImportSheet(folder: folder, picked: [last.id]), to: "choose.png")
        let needed = ProPresenterPlaylistImport.needed(by: [last], here: [], in: folder)
        let r = await ProPresenterPlaylistImport.add([last], songs: needed.map { ($0, .other) }, updating: false)
        await draw(PlaylistImportSheet(folder: folder, report: r), to: "done.png")
        let items = Store.shared.show.playlists.first { $0.name == last.name }?.items ?? []
        return ["playlists": found.map(\.items.count), "needed": needed.map(\.files.count), "added": r.songs.added.count, "failed": r.songs.failed,
                "items": items.count, "presentations": items.filter { if case .presentation = $0.kind { true } else { false } }.count,
                "lost": r.lost, "left": r.left, "others": r.others]
    }
}
#endif
