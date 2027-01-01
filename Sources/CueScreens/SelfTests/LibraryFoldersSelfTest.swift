// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// The Library's own folders (LibraryFolders.swift): filing, the rules for ids that are gone or given twice, what
/// deleting a folder leaves, the upgrade to the version that has them, and the drag onto a kind's header. Runs as part
/// of the main suite (BugfixSelfTest), on small libraries of its own in a temporary folder.
@MainActor
enum LibraryFoldersSelfTest {
    private static let fm = FileManager.default

    static func run(_ check: (String, Bool) -> Void) {
        rules(check)
        upgrade(check)
        kindDrop(check)
        tools(check)
    }

    private static func folder() -> URL {
        let root = fm.temporaryDirectory.appendingPathComponent("library-folders-\(UUID().uuidString)")
        try? fm.createDirectory(at: root.appendingPathComponent("Presentations"), withIntermediateDirectories: true)
        return root
    }

    private static func rules(_ check: (String, Bool) -> Void) {
        let root = folder(); defer { try? fm.removeItem(at: root) }
        let s = Store(root: root)
        let song = Presentation(name: "Folder Test Song"), talk = Presentation(name: "Folder Test Talk", kind: .message)
        s.update(song); s.update(talk)

        let a = s.newLibraryFolder("  Hymns  "), b = s.newLibraryFolder(" ")
        check("folders.new.named", s.libraryFolders.map(\.name) == ["Hymns", "New Folder"])

        s.file([song.id, talk.id, song.id], inFolder: a)
        let inA: Set<UUID> = Set(s.presentations(inFolder: a, of: s.presentations).map(\.id))
        let both: Set<UUID> = [song.id, talk.id]
        check("folders.file", s.libraryFolder(of: song.id)?.id == a && s.libraryFolder(of: talk.id)?.id == a
              && s.libraryFolders[0].items == [song.id, talk.id] && inA == both)
        // Into another folder: out of the first, and its kind stays.
        s.file([song.id], inFolder: b)
        check("folders.move", s.libraryFolder(of: song.id)?.id == b && s.libraryFolders[0].items == [talk.id]
              && s.presentation(song.id)?.kind == .song && s.filedPresentations == [song.id, talk.id])
        s.file([talk.id], inFolder: nil)
        check("folders.out", s.libraryFolder(of: talk.id) == nil && s.libraryFolders[0].items.isEmpty)
        // A folder that isn't there changes nothing.
        s.file([talk.id], inFolder: UUID())
        check("folders.noFolder", s.libraryFolder(of: talk.id) == nil)

        // Given twice (by Claude, or a file from elsewhere): listed in the first folder only.
        s.editShow { $0.presentationFolders[0].items = [song.id] }
        check("folders.twice.first", s.presentations(inFolder: a, of: s.presentations).map(\.id) == [song.id]
              && s.presentations(inFolder: b, of: s.presentations).isEmpty && s.libraryFolder(of: song.id)?.id == a)
        s.file([song.id], inFolder: b)
        check("folders.twice.filed", s.libraryFolders.map(\.items) == [[], [song.id]])

        // A presentation that is gone is passed over, and is in its folder again when it comes back.
        let old = s.presentation(song.id)!
        s.delete(song.id)
        check("folders.gone.passed", s.presentations(inFolder: b, of: s.presentations).isEmpty && s.libraryFolders[1].items == [song.id])
        s.update(old)
        check("folders.gone.back", s.presentations(inFolder: b, of: s.presentations).map(\.id) == [song.id])

        s.renameLibraryFolder(a, to: "   ")
        s.renameLibraryFolder(b, to: " Kids ")
        check("folders.rename", s.libraryFolders.map(\.name) == ["Hymns", "Kids"])
        check("folders.undoName", ChangeEntry.describe(ShowConfig(), { var c = ShowConfig(); c.presentationFolders = s.libraryFolders; return c }()) == tr("Changed ") + tr("Library folders"))

        // Kept when the library is saved and opened again.
        s.saveNow()
        let again = Store(root: root)
        check("folders.saved", again.libraryFolders.map(\.name) == ["Hymns", "Kids"] && again.libraryFolder(of: song.id)?.id == b)

        // Deleting a folder keeps what was in it.
        let count = s.presentations.count
        s.deleteLibraryFolder(b)
        check("folders.delete.keeps", s.libraryFolders.map(\.id) == [a] && s.presentation(song.id) != nil
              && s.libraryFolder(of: song.id) == nil && s.presentations.count == count)
    }

    /// A library from the version before: folders are new, nothing else changes, and an app from before doesn't save over them.
    private static func upgrade(_ check: (String, Bool) -> Void) {
        let root = folder(); defer { try? fm.removeItem(at: root) }
        let p = Presentation(name: "Upgrade Folder Song")
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        var o = (try? JSONSerialization.jsonObject(with: e.encode(ShowConfig()))) as? [String: Any] ?? [:]
        o["presentationFolders"] = nil
        o[LibraryUpgrade.versionKey] = 6
        try? JSONSerialization.data(withJSONObject: o).write(to: root.appendingPathComponent("show.json"))
        try? e.encode(p).write(to: root.appendingPathComponent("Presentations/Upgrade Folder Song.json"))

        let s = Store(root: root)
        func version() -> Int { LibraryUpgrade.version(ofShow: try? Data(contentsOf: root.appendingPathComponent("show.json"))) }
        check("folders.upgrade", LibraryUpgrade.current >= 7 && version() == LibraryUpgrade.current && s.refusal == nil
              && s.presentation(p.id)?.name == p.name && s.libraryFolders.isEmpty)
        let f = s.newLibraryFolder("Upgrade Folder")
        s.file([p.id], inFolder: f)
        s.saveNow()
        check("folders.upgrade.kept", Store(root: root).libraryFolder(of: p.id)?.name == "Upgrade Folder")
        let older = LibraryUpgrade.open(root, canWrite: true, steps: Array(LibraryUpgrade.steps.prefix(6)))
        check("folders.upgrade.olderApp", older.refusal == .newer(LibraryUpgrade.current, app: 6))
    }

    /// Dropped on a kind's header: out of its folder and that kind. On the app's own library, put back after.
    private static func kindDrop(_ check: (String, Bool) -> Void) {
        let store = Store.shared, show = store.show, before = Set(store.presentations.map(\.id))
        defer {
            for p in store.presentations where !before.contains(p.id) { store.delete(p.id) }
            store.editShow { $0 = show }
        }
        let p = Presentation(name: "Folder Drop Song")
        store.update(p)
        let f = store.newLibraryFolder("Drop Folder")
        store.file([p.id], inFolder: f)
        check("folders.drop.ids", LibraryFolderDrop.presentations([p.id.uuidString, UUID().uuidString, "not an id"]) == [p.id])
        LibraryFolderDrop.take([p.id], as: .announcement)
        check("folders.drop.kind", store.libraryFolder(of: p.id) == nil && store.presentation(p.id)?.kind == .announcement
              && store.presentation(p.id)?.loops == true)
    }

    /// Claude reads and writes folders with get_object and set_object, under the key they are stored with.
    private static func tools(_ check: (String, Bool) -> Void) {
        var c = ShowConfig(); c.presentationFolders = [ItemCollection(name: "Tool Folder")]
        let o = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(c))) as? [String: Any] ?? [:]
        let entry = ObjectTools.collections.first { $0.kind == "library_folder" }
        check("folders.tool", entry?.key == "presentationFolders" && (o["presentationFolders"] as? [Any])?.count == 1)
    }
}
#endif
