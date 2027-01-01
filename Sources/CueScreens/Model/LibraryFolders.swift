import Foundation

/// The Library's own folders, made and named by the operator, beside the fixed sections for each kind
/// (songs, messages and so on). They are kept in show.json as `ShowConfig.presentationFolders`, the way
/// playlist folders are, so no presentation file changes when one is filed.
///
/// A presentation is in one folder at most and is listed there instead of under its kind. Its kind stays what
/// it was, and still picks its theme and how it plays. Ids of presentations that are gone are passed over
/// rather than removed, so a presentation put back from the Trash (or by Undo) is in its folder again.
extension Store {
    var libraryFolders: [ItemCollection] { show.presentationFolders }

    /// The folder a presentation is listed in: the first that names it, if one was given twice.
    func libraryFolder(of id: UUID) -> ItemCollection? {
        show.presentationFolders.first { $0.items.contains(id) }
    }

    /// Every presentation that is in a folder.
    var filedPresentations: Set<UUID> { Set(show.presentationFolders.flatMap(\.items)) }

    /// The presentations in a folder, of those given, in the Library's order. Those listed in an earlier folder
    /// as well are left to it.
    func presentations(inFolder id: UUID, of all: [Presentation]) -> [Presentation] {
        var earlier = Set<UUID>()
        for f in show.presentationFolders {
            if f.id == id {
                let mine = Set(f.items).subtracting(earlier)
                return all.filter { mine.contains($0.id) }
            }
            earlier.formUnion(f.items)
        }
        return []
    }

    /// A new folder, at the end. The name is trimmed, and a blank one is "New Folder".
    @discardableResult func newLibraryFolder(_ name: String) -> UUID {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let f = ItemCollection(name: n.isEmpty ? "New Folder" : n)
        editShow { $0.presentationFolders.append(f) }
        return f.id
    }

    /// The folder with this name, case ignored, made at the end when there is none, so importing the same library
    /// again fills the same folder.
    func libraryFolder(named name: String) -> UUID {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let f = show.presentationFolders.first(where: { $0.name.compare(n, options: [.caseInsensitive, .widthInsensitive]) == .orderedSame }) { return f.id }
        return newLibraryFolder(n)
    }

    func renameLibraryFolder(_ id: UUID, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let f = show.presentationFolders.first(where: { $0.id == id }), f.name != n else { return }
        editShow { s in if let i = s.presentationFolders.firstIndex(where: { $0.id == id }) { s.presentationFolders[i].name = n } }
    }

    /// Deletes the folder only: what was in it goes back under its kind.
    func deleteLibraryFolder(_ id: UUID) {
        guard show.presentationFolders.contains(where: { $0.id == id }) else { return }
        editShow { $0.presentationFolders.removeAll { $0.id == id } }
    }

    /// Puts presentations in a folder, taking them out of any other, or out of every folder with nil.
    /// One change, so one Undo.
    func file(_ ids: [UUID], inFolder folder: UUID?) {
        guard !ids.isEmpty, folder == nil || show.presentationFolders.contains(where: { $0.id == folder }) else { return }
        let moving = Set(ids)
        var s = show
        for i in s.presentationFolders.indices { s.presentationFolders[i].items.removeAll { moving.contains($0) } }
        if let folder, let i = s.presentationFolders.firstIndex(where: { $0.id == folder }) {
            var seen = Set<UUID>()
            s.presentationFolders[i].items += ids.filter { seen.insert($0).inserted }
        }
        guard s.presentationFolders != show.presentationFolders else { return }
        editShow { $0.presentationFolders = s.presentationFolders }
    }
}
