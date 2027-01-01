import SwiftUI

/// Presentations from ProPresenter's libraries, as they look there (ProPresenterSongs.swift). Each library gets the type
/// chosen for it here, since the files don't say what they are.
struct SongImportButton: View {
    @State private var open = false
    var body: some View {
        Button("Import a ProPresenter library") { if UIState.shared.allows(.editLibrary) { open = true } }
            .help("Songs, readings and other presentations, with their fonts, places and backgrounds")
            .sheet(isPresented: $open) { SongImportSheet() }
    }
}

struct SongImportSheet: View {
    @State var folder: URL?
    @State private var found: [ProPresenterSongs.Folder] = []
    @State private var kinds: [String: PresentationKind]
    /// The libraries whose presentations go in a Library folder of the same name.
    @State private var keeping: Set<String>
    @State private var updating = false
    @State private var reading = false
    /// Files done, while it runs.
    @State private var done: Int?
    @State private var stopping = false
    @State private var report: ProPresenterSongs.Report?
    var store = Store.shared
    @Environment(\.dismiss) private var dismiss

    init(folder: URL? = nil, kinds: [String: PresentationKind] = [:], keeping: Set<String> = [], report: ProPresenterSongs.Report? = nil) {
        let open = ProPresenterPlaylists.activeWorkspace
        _folder = State(initialValue: folder ?? (FileManager.default.fileExists(atPath: open.appendingPathComponent("Libraries").path) ? open : nil))
        _kinds = State(initialValue: kinds)
        _keeping = State(initialValue: keeping)
        _report = State(initialValue: report)
    }

    private var picked: [(ProPresenterSongs.Folder, PresentationKind)] { found.compactMap { f in kinds[f.id].map { (f, $0) } } }
    private var count: Int { picked.reduce(0) { $0 + $1.0.files.count } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(18)
            Hairline()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Hairline()
            footer.padding(.horizontal, 18).padding(.vertical, 12)
        }
        .frame(minWidth: 680, idealWidth: 760, minHeight: 460, idealHeight: 580)
        .background(Signal.bg).foregroundStyle(Signal.ink).font(Signal.body)
        .interactiveDismissDisabled(done != nil)
        .task(id: folder) { await read() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Import a ProPresenter library").font(Signal.subheading)
                Text("Slides keep their own fonts, sizes and places, and bring a copy of their backgrounds. Nothing in ProPresenter changes.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
                if let folder {
                    Text(verbatim: (folder.path as NSString).abbreviatingWithTildeInPath).font(Signal.mono(11)).foregroundStyle(Signal.inkSubtle)
                        .lineLimit(1).truncationMode(.middle).help(folder.path)
                }
            }
            Spacer()
            PillButton(title: tr("Choose folder…")) { choose() }.disabled(done != nil)
                .help("The ProPresenter folder, with Libraries and Media in it")
        }
    }

    @ViewBuilder private var content: some View {
        if let report {
            ScrollView { summary(report).padding(18) }
        } else if let done {
            VStack(spacing: 10) {
                ProgressView(value: Double(done), total: Double(max(count, 1))).frame(width: 320)
                Text("\(done) of \(count)").font(Signal.mono(12)).foregroundStyle(Signal.inkMuted)
                Text("Backgrounds are copied too, so large videos take a while.").font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
            }
        } else if reading {
            ProgressView().controlSize(.small)
        } else if found.isEmpty {
            Text(folder == nil ? "Choose the ProPresenter folder to see its libraries." : "No presentations in this folder. Choose the one with Libraries and Media in it.")
                .foregroundStyle(Signal.inkMuted)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Say what each library holds. The type decides which theme new slides get, and where they go in your library unless they go in a folder of their own.")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
                    ForEach(found) { f in row(f) }
                }
                .padding(18)
            }
        }
    }

    private func row(_ f: ProPresenterSongs.Folder) -> some View {
        let here = Set(store.presentations.map { $0.name.lowercased() })
        let same = f.files.filter { here.contains(ProPresenterSongs.name(of: $0).lowercased()) }.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: f.name).font(Signal.sans(13, .semibold))
                HStack(spacing: 6) {
                    Text("\(f.files.count) presentations")
                    if same > 0 { Text(updating ? "\(same) already here, to update" : "\(same) already here, to pass over") }
                }
                .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
            }
            Spacer(minLength: 0)
            Toggle("Keep as a folder", isOn: Binding(get: { keeping.contains(f.id) },
                                                set: { on in if on { keeping.insert(f.id) } else { keeping.remove(f.id) } }))
                .toggleStyle(.checkbox).fixedSize().disabled(kinds[f.id] == nil)
                .help("Puts them in a Library folder called \(f.name), made if there isn't one. Importing again uses the same folder.")
            Picker("", selection: Binding<PresentationKind?>(get: { kinds[f.id] }, set: { kinds[f.id] = $0 })) {
                Text("Don't import").tag(PresentationKind?.none)
                Divider()
                ForEach(PresentationKind.allCases, id: \.self) { Text(verbatim: $0.title).tag(PresentationKind?.some($0)) }
            }
            .labelsHidden().fixedSize().accessibilityLabel(f.name)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Signal.rMD).fill(Signal.surface))
    }

    private func summary(_ r: ProPresenterSongs.Report) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if r.stopped { Text("Stopped before the end. What came in is in the library.").foregroundStyle(Signal.warning) }
            Text("Added \(r.added.count), updated \(r.updated.count), passed over \(r.skipped.count) with a name already here. \(r.failed.count) could not be read.")
                .font(Signal.sans(13, .semibold)).fixedSize(horizontal: false, vertical: true)
            ForEach(r.failed, id: \.self) { Text(verbatim: $0).font(Signal.bodySm).foregroundStyle(Signal.warning) }
            if !r.fonts.isEmpty {
                Text("Fonts this Mac doesn't have: \(r.fonts.joined(separator: ", "))").font(Signal.bodySm).foregroundStyle(Signal.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !r.losses.isEmpty {
                Text("To check").font(Signal.sans(12, .semibold)).padding(.top, 6)
                ForEach(r.losses.keys.sorted(), id: \.self) { l in ImportNames(title: l.title, names: r.losses[l] ?? []) }
            }
            if !r.folders.isEmpty { ImportNames(title: tr("In Library folders"), names: r.folders) }
            if !r.props.isEmpty { ImportNames(title: tr("Props, now overlays"), names: r.props) }
            if !r.unusedProps.isEmpty { ImportNames(title: tr("Props left out: none of these presentations shows them, or they are only a camera"), names: r.unusedProps) }
            if !r.skipped.isEmpty { ImportNames(title: tr("Passed over"), names: r.skipped) }
            if !r.added.isEmpty { ImportNames(title: tr("Added"), names: r.added) }
            if !r.updated.isEmpty { ImportNames(title: tr("Updated"), names: r.updated) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if report == nil {
                Toggle("Update presentations with the same name", isOn: $updating).toggleStyle(.checkbox).disabled(done != nil)
                    .help("Their slides, and the overlays made from props, are made like the files again")
                    .help("Their slides become the file's, and changes made to them here are lost. Playlists keep them.")
            }
            Spacer()
            if report != nil {
                PillButton(title: tr("Done"), prominent: true) { dismiss() }.keyboardShortcut(.defaultAction)
            } else if done != nil {
                PillButton(title: tr("Stop"), quiet: true) { stopping = true }.disabled(stopping)
            } else {
                PillButton(title: tr("Cancel"), quiet: true) { dismiss() }.keyboardShortcut(.cancelAction)
                PillButton(title: tr("Import \(count)"), prominent: true) { bring() }.disabled(count == 0 || reading)
            }
        }
    }

    // MARK: Doing it

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.directoryURL = folder
        if panel.runModal() == .OK, let u = panel.url { report = nil; kinds = [:]; keeping = []; folder = u }
    }

    private func read() async {
        guard let folder else { return }
        reading = true
        let all = await Task.detached { ProPresenterSongs.folders(in: folder) }.value
        guard !Task.isCancelled else { return }
        found = all
        reading = false
    }

    private func bring() {
        guard UIState.shared.allows(.editLibrary) else { return }
        let chosen = picked, keep = keeping.intersection(chosen.map(\.0.id))
        stopping = false; done = 0
        Task { @MainActor in
            report = await ProPresenterSongs.add(chosen, updating: updating, keeping: keep) { done = $0; return !stopping }
            done = nil
        }
    }
}

/// A line about several presentations that opens to their names.
private struct ImportNames: View {
    var title: String
    var names: [String]
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            Text(verbatim: names.joined(separator: "\n")).textSelection(.enabled).foregroundStyle(Signal.inkMuted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
        } label: {
            Text(verbatim: "\(title) (\(names.count))").contentShape(Rectangle()).onTapGesture { open.toggle() }
        }
        .font(Signal.bodySm)
    }
}
