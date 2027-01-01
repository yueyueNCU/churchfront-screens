import SwiftUI

/// The Library's own folders in the sidebar (LibraryFolders.swift has the rules): a section header for each
/// folder, the Folder menu on a presentation, and the windows that name, rename and delete a folder. Sidebar
/// only places these, so the official sidebar changes as little as it can.

/// What the folder windows are asking, shared by every header and menu, and shown once by `libraryFolderPrompts()`.
@MainActor
@Observable
final class LibraryFolderPrompt {
    static let shared = LibraryFolderPrompt()

    /// A new folder being named, and what goes in it once it is made.
    var naming: [UUID]?
    /// The folder being renamed.
    var renaming: ItemCollection?
    /// The folder being deleted.
    var deleting: ItemCollection?
    var draft = ""

    /// A song or scripture being made for a folder, in its own window: whatever that window adds goes in the folder
    /// when it closes.
    var pending: (folder: UUID, before: Set<UUID>)?

    func askNew(filing ids: [UUID] = []) {
        guard UIState.shared.allows(.editLibrary) else { return }
        draft = ""; naming = ids
    }

    func askRename(_ f: ItemCollection) {
        guard UIState.shared.allows(.editLibrary) else { return }
        draft = f.name; renaming = f
    }

    /// A new presentation of a kind, put in a folder. A song starts from its lyrics and scripture from the Bible,
    /// in a window of their own, so those are filed when the window closes.
    func newPresentation(_ kind: PresentationKind, in folder: UUID) {
        let store = Store.shared, before = Set(store.presentations.map(\.id))
        NewItems.presentation(kind)
        let ui = UIState.shared
        if ui.showLyricPaste || ui.showBible {
            pending = (folder, before)
        } else {
            store.file(store.presentations.map(\.id).filter { !before.contains($0) }, inFolder: folder)
        }
    }

    /// Called when the song or Bible window closes.
    func windowClosed() {
        guard let p = pending, !UIState.shared.showLyricPaste, !UIState.shared.showBible else { return }
        pending = nil
        let store = Store.shared
        store.file(store.presentations.map(\.id).filter { !p.before.contains($0) }, inFolder: p.folder)
    }
}

/// A folder's section header: its name and count, a + for a new presentation in it, and a menu to rename or delete
/// it. Presentations dragged onto it go in.
struct LibraryFolderHeader: View {
    let folder: ItemCollection
    let count: Int
    var prompt = LibraryFolderPrompt.shared

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder").font(.system(size: 10)).foregroundStyle(Signal.inkSubtle)
            Text(folder.name).lineLimit(1)
            Text("\(count)").font(Signal.mono(10)).foregroundStyle(Signal.inkSubtle)
            Spacer()
            Menu {
                Button("Rename Folder…") { prompt.askRename(folder) }
                Divider()
                Button("Delete Folder…", role: .destructive) {
                    if UIState.shared.allows(.editLibrary) { prompt.deleting = folder }
                }
            } label: { Image(systemName: "ellipsis").font(.system(size: 10, weight: .semibold)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(Signal.inkMuted)
                .help("Rename or delete this folder")
            Menu {
                ForEach(PresentationKind.allCases, id: \.self) { k in
                    Button { prompt.newPresentation(k, in: folder.id) } label: { Label("New \(k.title)", systemImage: k.icon) }
                }
            } label: { Image(systemName: "plus").font(.system(size: 10, weight: .semibold)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(Signal.inkMuted)
                .help("New song, message, announcement, scripture or other in this folder")
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button("Rename Folder…") { prompt.askRename(folder) }
            Button("Delete Folder…", role: .destructive) {
                if UIState.shared.allows(.editLibrary) { prompt.deleting = folder }
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard UIState.shared.allows(.editLibrary) else { return false }
            let ids = LibraryFolderDrop.presentations(items)
            guard !ids.isEmpty else { return false }
            Store.shared.file(ids, inFolder: folder.id)
            return true
        }
    }
}

/// Presentations dragged onto a section header: the Library drags a presentation as its id.
enum LibraryFolderDrop {
    static func presentations(_ items: [String]) -> [UUID] {
        items.compactMap(UUID.init(uuidString:)).filter { Store.shared.presentation($0) != nil }
    }

    /// Dropped on a kind's header: out of its folder, and that kind. An announcement loops, as when its type is
    /// changed from the menu.
    @MainActor static func take(_ ids: [UUID], as kind: PresentationKind) {
        let store = Store.shared
        store.file(ids, inFolder: nil)
        for id in ids {
            guard var p = store.presentation(id), p.kind != kind else { continue }
            p.kind = kind
            if kind == .announcement { p.loops = true }
            store.update(p)
        }
    }
}

extension View {
    /// A kind's section header takes presentations dragged onto it out of their folder, as that kind.
    func takesPresentations(as kind: PresentationKind?) -> some View {
        dropDestination(for: String.self) { items, _ in
            guard let kind, UIState.shared.allows(.editLibrary) else { return false }
            let ids = LibraryFolderDrop.presentations(items)
            guard !ids.isEmpty else { return false }
            LibraryFolderDrop.take(ids, as: kind)
            return true
        }
    }

    /// The folder windows, once for the whole sidebar.
    func libraryFolderPrompts() -> some View { modifier(LibraryFolderPrompts()) }
}

/// The Folder menu for one or more presentations: which folder they are in, a new one, or none.
struct LibraryFolderMenu: View {
    let ids: [UUID]
    var store = Store.shared

    var body: some View {
        Menu("Folder") {
            let folders = store.libraryFolders
            let current = Set(ids.map { store.libraryFolder(of: $0)?.id })
            ForEach(folders) { f in
                Button { move(to: f.id) } label: {
                    if current == [f.id] { Label(f.name, systemImage: "checkmark") } else { Text(f.name) }
                }
            }
            if !folders.isEmpty { Divider() }
            Button("New Folder…") { LibraryFolderPrompt.shared.askNew(filing: ids) }
            if current.contains(where: { $0 != nil }) {
                Button("Out of Folder") { move(to: nil) }
            }
        }
    }

    private func move(to folder: UUID?) {
        guard UIState.shared.allows(.editLibrary) else { return }
        store.file(ids, inFolder: folder)
    }
}

/// The windows that name a new folder, rename one and ask before deleting one.
struct LibraryFolderPrompts: ViewModifier {
    @Bindable var prompt = LibraryFolderPrompt.shared
    var ui = UIState.shared

    func body(content: Content) -> some View {
        content
            .alert("New Folder", isPresented: Binding(get: { prompt.naming != nil }, set: { if !$0 { prompt.naming = nil } })) {
                TextField("Name", text: $prompt.draft)
                Button("Create") {
                    let ids = prompt.naming ?? []
                    let id = Store.shared.newLibraryFolder(prompt.draft)
                    Store.shared.file(ids, inFolder: id)
                    prompt.naming = nil
                }
                Button("Cancel", role: .cancel) { prompt.naming = nil }
            } message: { Text("A folder in the Library for songs and presentations you keep together. Their type stays the same.") }
            .alert("Rename Folder", isPresented: Binding(get: { prompt.renaming != nil }, set: { if !$0 { prompt.renaming = nil } })) {
                TextField("Name", text: $prompt.draft)
                Button("Rename") {
                    if let f = prompt.renaming { Store.shared.renameLibraryFolder(f.id, to: prompt.draft) }
                    prompt.renaming = nil
                }
                Button("Cancel", role: .cancel) { prompt.renaming = nil }
            }
            .confirmationDialog("Delete the folder \(prompt.deleting?.name ?? "")?",
                                isPresented: Binding(get: { prompt.deleting != nil }, set: { if !$0 { prompt.deleting = nil } })) {
                Button("Delete Folder", role: .destructive) {
                    if let f = prompt.deleting { Store.shared.deleteLibraryFolder(f.id) }
                    prompt.deleting = nil
                }
            } message: { Text("What is in it stays in the Library, under its type.") }
            .onChange(of: ui.showLyricPaste) { prompt.windowClosed() }
            .onChange(of: ui.showBible) { prompt.windowClosed() }
    }
}
