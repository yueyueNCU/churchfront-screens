import SwiftUI

/// Playlists from ProPresenter's own files, picked one by one (ProPresenterPlaylistImport.swift). Presentations they need
/// that aren't here yet come along, once it is said what their libraries hold.
struct PlaylistImportButton: View {
    @State private var open = false
    var body: some View {
        Button("Import ProPresenter playlists") { if UIState.shared.allows(.editLibrary), UIState.shared.allows(.editPlaylist) { open = true } }
            .help("Pick which playlists to bring in. ProPresenter doesn't have to be open.")
            .sheet(isPresented: $open) { PlaylistImportSheet() }
    }
}

struct PlaylistImportSheet: View {
    /// What to do with the presentations of one library.
    enum Choice: Hashable { case leave, bring(PresentationKind) }

    @State var folder: URL?
    @State private var found: [ProPresenterPlaylistImport.Found] = []
    @State private var picked: Set<Int>
    @State private var choices: [String: Choice] = [:]
    @State private var keeping: Set<String> = []
    @State private var updating = false
    @State private var reading = false
    /// Presentations done, while it runs.
    @State private var done: Int?
    @State private var total = 0
    @State private var stopping = false
    @State private var report: ProPresenterPlaylistImport.Report?
    var store = Store.shared
    @Environment(\.dismiss) private var dismiss

    init(folder: URL? = nil, picked: Set<Int> = [], report: ProPresenterPlaylistImport.Report? = nil) {
        let open = ProPresenterPlaylists.activeWorkspace
        _folder = State(initialValue: folder ?? (ProPresenterPlaylists.isWorkspace(open) ? open : nil))
        _picked = State(initialValue: picked)
        _report = State(initialValue: report)
    }

    private var playlistsHere: Set<String> { Set(store.show.playlists.map { $0.name.lowercased() }) }
    /// The picked ones that will be made or updated.
    private func wanted(_ here: Set<String>) -> [ProPresenterPlaylistImport.Found] {
        found.filter { picked.contains($0.id) && (updating || !here.contains($0.name.lowercased())) }
    }
    private func needed(_ wanted: [ProPresenterPlaylistImport.Found]) -> [ProPresenterSongs.Folder] {
        guard let folder else { return [] }
        return ProPresenterPlaylistImport.needed(by: wanted, here: Set(store.presentations.map { $0.name.lowercased() }), in: folder)
    }

    var body: some View {
        let here = playlistsHere, wanted = wanted(here), needed = needed(wanted)
        VStack(alignment: .leading, spacing: 0) {
            header.padding(18)
            Hairline()
            content(here, needed).frame(maxWidth: .infinity, maxHeight: .infinity)
            Hairline()
            footer(wanted, needed).padding(.horizontal, 18).padding(.vertical, 12)
        }
        .frame(minWidth: 680, idealWidth: 760, minHeight: 460, idealHeight: 620)
        .background(Signal.bg).foregroundStyle(Signal.ink).font(Signal.body)
        .interactiveDismissDisabled(done != nil)
        .task(id: folder) { await read() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Import ProPresenter playlists").font(Signal.subheading)
                Text("Tick the playlists to bring in. Each keeps its order, headers and arrangements. Nothing in ProPresenter changes.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
                if let folder {
                    Text(verbatim: (folder.path as NSString).abbreviatingWithTildeInPath).font(Signal.mono(11)).foregroundStyle(Signal.inkSubtle)
                        .lineLimit(1).truncationMode(.middle).help(folder.path)
                }
            }
            Spacer()
            PillButton(title: tr("Choose folder…")) { choose() }.disabled(done != nil)
                .help("The ProPresenter folder, with Libraries and Playlists in it")
        }
    }

    @ViewBuilder private func content(_ here: Set<String>, _ needed: [ProPresenterSongs.Folder]) -> some View {
        if let report {
            ScrollView { summary(report).padding(18) }
        } else if let done {
            VStack(spacing: 10) {
                ProgressView(value: Double(min(done, total)), total: Double(max(total, 1))).frame(width: 320)
                Text("\(done) of \(total)").font(Signal.mono(12)).foregroundStyle(Signal.inkMuted)
                Text("Backgrounds are copied too, so large videos take a while.").font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
            }
        } else if reading {
            ProgressView().controlSize(.small)
        } else if found.isEmpty {
            Text(folder == nil ? "Choose the ProPresenter folder to see its playlists." : "No playlists in this folder. Choose the one with Libraries and Playlists in it.")
                .foregroundStyle(Signal.inkMuted)
        } else {
            ScrollView {
                let names = Set(store.presentations.map { $0.name.lowercased() })
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(picked.count) of \(found.count) picked").font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
                        Spacer()
                        PillButton(title: picked.count == found.count ? tr("Pick none") : tr("Pick all"), quiet: true) {
                            picked = picked.count == found.count ? [] : Set(found.map(\.id))
                        }
                    }
                    // In the file's order, with each folder's name over the playlists in it.
                    ForEach(Array(found.enumerated()), id: \.element.id) { i, f in
                        if !f.folder.isEmpty, i == 0 || found[i - 1].folder != f.folder {
                            Label { Text(verbatim: f.folder) } icon: { Image(systemName: "folder") }
                                .font(Signal.sans(12, .semibold)).foregroundStyle(Signal.inkMuted).padding(.top, 6)
                        }
                        row(f, here: here.contains(f.name.lowercased()),
                            lost: f.lost.filter { !names.contains(ProPresenterPlaylistImport.key($0)) }).padding(.leading, f.folder.isEmpty ? 0 : 16)
                    }
                    if !needed.isEmpty {
                        Text("Presentations to bring in with them").font(Signal.sans(13, .semibold)).padding(.top, 12)
                        Text("These aren't in your library yet. Say what each ProPresenter library holds; the type decides which theme new slides get.")
                            .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
                        ForEach(needed) { library($0) }
                    }
                }
                .padding(18)
            }
        }
    }

    private func row(_ f: ProPresenterPlaylistImport.Found, here: Bool, lost: [String]) -> some View {
        Toggle(isOn: Binding(get: { picked.contains(f.id) }, set: { on in if on { picked.insert(f.id) } else { picked.remove(f.id) } })) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: f.name).font(Signal.sans(13, .semibold))
                HStack(spacing: 8) {
                    Text("\(f.items.count) items")
                    if here { Text(updating ? "Already here, to update" : "Already here, to pass over") }
                    if !lost.isEmpty {
                        Text("\(lost.count) not found").foregroundStyle(Signal.warning).help(lost.joined(separator: "\n"))
                    }
                }
                .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6).contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Signal.rMD).fill(Signal.surface))
    }

    private func library(_ f: ProPresenterSongs.Folder) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: f.name).font(Signal.sans(13, .semibold))
                Text("\(f.files.count) presentations").font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
                    .help(f.files.map(ProPresenterSongs.name(of:)).joined(separator: "\n"))
            }
            Spacer(minLength: 0)
            Toggle("Keep as a folder", isOn: Binding(get: { keeping.contains(f.id) },
                                                set: { on in if on { keeping.insert(f.id) } else { keeping.remove(f.id) } }))
                .toggleStyle(.checkbox).fixedSize().disabled(kind(f) == nil)
                .help("Puts them in a Library folder called \(f.name), made if there isn't one. Importing again uses the same folder.")
            Picker("", selection: Binding<Choice?>(get: { choices[f.id] }, set: { choices[f.id] = $0 })) {
                if choices[f.id] == nil { Text("Choose a type").tag(Choice?.none) }
                ForEach(PresentationKind.allCases, id: \.self) { Text(verbatim: $0.title).tag(Choice?.some(.bring($0))) }
                Divider()
                Text("Leave as placeholders").tag(Choice?.some(.leave))
            }
            .labelsHidden().fixedSize().accessibilityLabel(f.name)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Signal.rMD).fill(Signal.surface))
    }

    private func kind(_ f: ProPresenterSongs.Folder) -> PresentationKind? {
        if case .bring(let k)? = choices[f.id] { k } else { nil }
    }

    private func summary(_ r: ProPresenterPlaylistImport.Report) -> some View {
        let s = r.songs
        return VStack(alignment: .leading, spacing: 8) {
            if r.stopped {
                Text("Stopped before the end, so no playlists were made. The presentations that came in are in the library.").foregroundStyle(Signal.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Playlists: added \(r.added.count), updated \(r.updated.count), passed over \(r.skipped.count) with a name already here.")
                    .font(Signal.sans(13, .semibold)).fixedSize(horizontal: false, vertical: true)
            }
            Text("Presentations that came in with them: \(s.added.count)")
            ForEach(s.failed, id: \.self) { Text(verbatim: $0).font(Signal.bodySm).foregroundStyle(Signal.warning) }
            if !s.fonts.isEmpty {
                Text("Fonts this Mac doesn't have: \(s.fonts.joined(separator: ", "))").font(Signal.bodySm).foregroundStyle(Signal.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !(r.lost.isEmpty && r.left.isEmpty && r.others.isEmpty && s.losses.isEmpty) {
                Text("To check").font(Signal.sans(12, .semibold)).padding(.top, 6)
                if !r.lost.isEmpty { ImportNames(title: tr("File not found, now a placeholder"), names: r.lost) }
                if !r.left.isEmpty { ImportNames(title: tr("Not brought in, now a placeholder"), names: r.left) }
                if !r.others.isEmpty { ImportNames(title: tr("Not a presentation, now a placeholder"), names: r.others) }
                ForEach(s.losses.keys.sorted(), id: \.self) { l in ImportNames(title: l.title, names: s.losses[l] ?? []) }
            }
            if !r.added.isEmpty { ImportNames(title: tr("Playlists added"), names: r.added) }
            if !r.updated.isEmpty { ImportNames(title: tr("Playlists updated"), names: r.updated) }
            if !r.skipped.isEmpty { ImportNames(title: tr("Playlists passed over"), names: r.skipped) }
            if !s.added.isEmpty { ImportNames(title: tr("Presentations added"), names: s.added) }
            if !s.folders.isEmpty { ImportNames(title: tr("In Library folders"), names: s.folders) }
            if !s.props.isEmpty { ImportNames(title: tr("Props, now overlays"), names: s.props) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func footer(_ wanted: [ProPresenterPlaylistImport.Found], _ needed: [ProPresenterSongs.Folder]) -> some View {
        let undecided = needed.contains { choices[$0.id] == nil }
        return HStack(spacing: 10) {
            if report == nil {
                Toggle("Update playlists with the same name", isOn: $updating).toggleStyle(.checkbox).disabled(done != nil)
                    .help("Their items become the file's, and changes made to them here are lost")
            }
            Spacer()
            if report != nil {
                PillButton(title: tr("Done"), prominent: true) { dismiss() }.keyboardShortcut(.defaultAction)
            } else if done != nil {
                PillButton(title: tr("Stop"), quiet: true) { stopping = true }.disabled(stopping)
            } else {
                if undecided { Text("Choose a type for each library").font(Signal.bodySm).foregroundStyle(Signal.warning) }
                PillButton(title: tr("Cancel"), quiet: true) { dismiss() }.keyboardShortcut(.cancelAction)
                PillButton(title: tr("Import \(wanted.count)"), prominent: true) { bring(wanted, needed) }
                    .disabled(wanted.isEmpty || undecided || reading)
            }
        }
    }

    // MARK: Doing it

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.directoryURL = folder
        if panel.runModal() == .OK, let u = panel.url, u != folder {
            report = nil; found = []; picked = []; choices = [:]; keeping = []; folder = u
        }
    }

    private func read() async {
        guard let folder else { return }
        reading = true
        let all = await Task.detached { ProPresenterPlaylistImport.read(workspace: folder) }.value
        guard !Task.isCancelled else { return }
        found = all
        reading = false
    }

    private func bring(_ wanted: [ProPresenterPlaylistImport.Found], _ needed: [ProPresenterSongs.Folder]) {
        guard UIState.shared.allows(.editLibrary), UIState.shared.allows(.editPlaylist) else { return }
        let songs = needed.compactMap { f in kind(f).map { (f, $0) } }, keep = keeping.intersection(songs.map(\.0.id))
        // Those passed over are told of too.
        let chosen = found.filter { picked.contains($0.id) }
        total = songs.reduce(0) { $0 + $1.0.files.count }
        stopping = false; done = 0
        Task { @MainActor in
            report = await ProPresenterPlaylistImport.add(chosen, songs: songs, updating: updating, keeping: keep) { done = $0; return !stopping }
            done = nil
        }
    }
}
