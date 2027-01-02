import Foundation

/// Playlists picked from a ProPresenter workspace, without ProPresenter open. `ProPresenterPlaylists` reads the file;
/// this finds what each item means here and makes the playlists.
///
/// Presentations that aren't in the library yet come in as `ProPresenterSongs` brings them, looking as they do there, and
/// as the type chosen for the library they are in. One that can't come in keeps its place as a placeholder, so the order
/// of the service is never lost.
enum ProPresenterPlaylistImport {
    enum Item: Hashable {
        case header(String, RGBA?)
        case presentation(name: String, file: URL, arrangement: UUID?)
        case placeholder(String)
        /// A presentation whose file isn't there. The library may still have it.
        case lost(String)
        /// Something other than a presentation, such as a video.
        case other(String)
    }

    struct Found: Identifiable, Hashable {
        /// Its place in the file, since two can have one name.
        var id: Int
        var name: String
        /// The folder it is in there, with those around it: "2026 / Advent". Empty for none.
        var folder: String
        var items: [Item]

        var files: [URL] { items.compactMap { if case .presentation(_, let f, _) = $0 { f } else { nil } } }
        var lost: [String] { items.compactMap { if case .lost(let n) = $0 { n } else { nil } } }
    }

    struct Report {
        var added: [String] = [], updated: [String] = [], skipped: [String] = []
        /// Places left as placeholders, as "playlist: item": the file wasn't there, its library was left out or it couldn't
        /// be read, and things that aren't presentations.
        var lost: [String] = [], left: [String] = [], others: [String] = []
        /// The presentations that came in with them.
        var songs = ProPresenterSongs.Report()
        var stopped = false
    }

    // MARK: Reading

    static func read(workspace: URL) -> [Found] {
        let fm = FileManager.default
        var there: [String: Bool] = [:]
        func exists(_ u: URL) -> Bool {
            if let b = there[u.path] { return b }
            var dir: ObjCBool = false
            let b = u.pathExtension.lowercased() == "pro" && fm.fileExists(atPath: u.path, isDirectory: &dir) && !dir.boolValue
            there[u.path] = b
            return b
        }
        return ProPresenterPlaylists.read(workspace: workspace).enumerated().map { i, entry in
            Found(id: i, name: entry.name.precomposedStringWithCanonicalMapping,
                  folder: entry.folders.joined(separator: " / ").precomposedStringWithCanonicalMapping,
                  items: entry.items.map { item in
                switch item {
                case .header(let name, let color): return .header(name, color)
                case .placeholder(let name): return .placeholder(name)
                case .other(let name): return .other(name)
                case .presentation(let name, let url, let relative, let arrangement):
                    // In this workspace first: a copied one still names the files of the computer it came from.
                    let files = [relative.map { workspace.appendingPathComponent(WorkspaceMedia.plain($0)) }, url.flatMap { $0.isFileURL ? $0 : nil }]
                    guard let file = files.compactMap({ $0?.standardizedFileURL }).first(where: exists) else { return .lost(name) }
                    return .presentation(name: name, file: file, arrangement: arrangement)
                }
            })
        }
    }

    private static func key(_ file: URL) -> String { ProPresenterSongs.name(of: file).lowercased() }
    /// A playlist item's name as the library here would have it, in lower case.
    static func key(_ name: String) -> String { ProPresenterImport.cleanTitle(name.precomposedStringWithCanonicalMapping).lowercased() }

    /// The libraries that hold what these playlists need and the library here doesn't have (`here`: names, in lower case),
    /// each with only those files. They are named and sorted as in the library import.
    static func needed(by playlists: [Found], here: Set<String>, in workspace: URL) -> [ProPresenterSongs.Folder] {
        let top = workspace.appendingPathComponent("Libraries").standardizedFileURL.pathComponents
        var seen = Set<String>(), files: [URL: [URL]] = [:]
        for f in playlists.flatMap(\.files) where !here.contains(key(f)) && seen.insert(key(f)).inserted {
            let parts = f.pathComponents
            let inside = parts.starts(with: top) && parts.count > top.count + 1
            files[inside ? workspace.appendingPathComponent("Libraries").appendingPathComponent(parts[top.count]) : f.deletingLastPathComponent(), default: []].append(f)
        }
        return files.map { ProPresenterSongs.Folder(url: $0, files: $1) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Bringing them in

    /// Adds the playlists, in the file's order. One whose name is here already is passed over, or gets the file's items and
    /// keeps its id, date and folder. `songs` are the libraries of `needed` to bring in, with their types; `keeping` and
    /// `progress` are as in `ProPresenterSongs.add`. Stopping makes no playlists.
    @MainActor
    static func add(_ playlists: [Found], songs: [(ProPresenterSongs.Folder, PresentationKind)], updating: Bool, keeping: Set<String> = [],
                    progress: (Int) -> Bool = { _ in true }) async -> Report {
        let store = Store.shared
        var r = Report()
        r.songs = await ProPresenterSongs.add(songs, updating: false, keeping: keeping, progress: progress)
        if r.songs.stopped { r.stopped = true; return r }

        var library: [String: Presentation] = [:]
        for p in store.presentations where library[p.name.lowercased()] == nil { library[p.name.lowercased()] = p }
        var show = store.show, now = Set<String>()
        for found in playlists {
            let name = found.name.lowercased()
            let at = show.playlists.firstIndex { $0.name.lowercased() == name }
            guard now.insert(name).inserted, at == nil || updating else { r.skipped.append(found.name); continue }
            func place(_ item: String) -> String { "\(found.name): \(item)" }
            let items = found.items.map { item -> PlaylistItem in
                switch item {
                case .header(let name, let color): return PlaylistItem(kind: .header(name), color: color)
                case .placeholder(let name): return PlaylistItem(kind: .placeholder(name))
                case .lost(let name):
                    if let p = library[key(name)] { return PlaylistItem(kind: .presentation(p.id)) }
                    r.lost.append(place(name))
                    return PlaylistItem(kind: .placeholder(name))
                case .other(let name): r.others.append(place(name)); return PlaylistItem(kind: .placeholder(name))
                case .presentation(let name, let file, let arrangement):
                    guard let p = library[key(file)] else { r.left.append(place(name)); return PlaylistItem(kind: .placeholder(name)) }
                    return PlaylistItem(kind: .presentation(p.id), arrangementID: p.arrangements.first { $0.id == arrangement }?.id)
                }
            }
            if let at {
                show.playlists[at].items = keepingIDs(items, from: show.playlists[at].items)
                r.updated.append(found.name)
            } else {
                let pl = Playlist(name: found.name, items: items)
                show.playlists.append(pl)
                if !found.folder.isEmpty {
                    let i = show.playlistFolders.firstIndex { $0.name.lowercased() == found.folder.lowercased() } ?? show.playlistFolders.endIndex
                    if i == show.playlistFolders.endIndex { show.playlistFolders.append(ItemCollection(name: found.folder)) }
                    show.playlistFolders[i].items.append(pl.id)
                }
                r.added.append(found.name)
            }
        }
        guard !r.added.isEmpty || !r.updated.isEmpty else { return r }
        // One change, so one Undo takes the playlists away again.
        store.endUndoBurst()
        store.editShow { $0.playlists = show.playlists; $0.playlistFolders = show.playlistFolders }
        store.endUndoBurst()
        return r
    }

    /// The new items with the ids of the old ones they match, so what is live stays on its item.
    private static func keepingIDs(_ items: [PlaylistItem], from old: [PlaylistItem]) -> [PlaylistItem] {
        var left = old
        return items.map { item in
            guard let i = left.firstIndex(where: { $0.kind == item.kind }) else { return item }
            var item = item
            item.id = left.remove(at: i).id
            return item
        }
    }
}
