import SwiftUI

/// Themes made in ProPresenter, picked from pictures before any comes in (ProPresenterThemes.swift).
struct ThemeImportButton: View {
    @State private var open = false
    var body: some View {
        Button("Import ProPresenter themes") { if UIState.shared.allows(.editLibrary) { open = true } }
            .help("Every theme in the folder, with its layouts, text boxes, fonts and backgrounds")
            .sheet(isPresented: $open) { ThemeImportSheet() }
    }
}

struct ThemeImportSheet: View {
    @State var folder: URL?
    @State private var found: [ProPresenterThemes.Found] = []
    @State private var picked: Set<String> = []
    @State private var replacing = false
    @State private var busy = false
    @State private var report: ProPresenterThemes.Report?
    var store = Store.shared
    @Environment(\.dismiss) private var dismiss

    init(folder: URL? = nil) {
        // The workspace ProPresenter has open on this Mac, when there is one.
        let open = ProPresenterPlaylists.activeWorkspace
        _folder = State(initialValue: folder ?? (FileManager.default.fileExists(atPath: open.appendingPathComponent("Themes").path) ? open : nil))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(18)
            Hairline()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Hairline()
            footer.padding(.horizontal, 18).padding(.vertical, 12)
        }
        .frame(minWidth: 760, idealWidth: 860, minHeight: 520, idealHeight: 680)
        .background(Signal.bg).foregroundStyle(Signal.ink).font(Signal.body)
        .task(id: folder) { await read() }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Import ProPresenter themes").font(Signal.subheading)
                Text("Each theme comes in with all its layouts and a copy of its pictures. Nothing in ProPresenter changes.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
                if let folder {
                    Text(verbatim: (folder.path as NSString).abbreviatingWithTildeInPath).font(Signal.mono(11)).foregroundStyle(Signal.inkSubtle)
                        .lineLimit(1).truncationMode(.middle).help(folder.path)
                }
            }
            Spacer()
            PillButton(title: tr("Choose folder…")) { choose() }
                .help("The ProPresenter folder, with Themes and Media in it")
        }
    }

    @ViewBuilder private var content: some View {
        if let report {
            ScrollView { summary(report).padding(18) }
        } else if busy {
            ProgressView().controlSize(.small)
        } else if found.isEmpty {
            Text(folder == nil ? "Choose the ProPresenter folder to see its themes." : "No themes in this folder. Choose the one with Themes and Media in it.")
                .foregroundStyle(Signal.inkMuted)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(found) { f in row(f) }
                }
                .padding(18)
            }
        }
    }

    private func row(_ f: ProPresenterThemes.Found) -> some View {
        let here = store.show.themes.contains { $0.name.caseInsensitiveCompare(f.theme.name) == .orderedSame }
        let fonts = ProPresenterThemes.missingFonts([f.theme])
        let main = f.theme.allLayouts[0]
        return HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: Binding(get: { picked.contains(f.id) }, set: { if $0 { picked.insert(f.id) } else { picked.remove(f.id) } }))
                .toggleStyle(.checkbox).labelsHidden().accessibilityLabel(f.theme.name)
            CanvasFit(background: Theme.lightPreview, transparent: !main.needsLightPreview) { SlideCanvas(slide: ThemeCanvas.slide(.song, in: main), theme: main) }
                .aspectRatio(16 / 9, contentMode: .fit).frame(width: 150)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(verbatim: f.theme.name).font(Signal.sans(13, .semibold))
                    Text(f.theme.layouts.isEmpty ? "1 layout" : "\(f.theme.layouts.count + 1) layouts").font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
                }
                if here {
                    Text(replacing ? "Takes the place of the theme with this name." : "Already in the library, so it is passed over.")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
                }
                if !fonts.isEmpty {
                    Text("Fonts this Mac doesn't have: \(fonts.joined(separator: ", "))").font(Signal.bodySm).foregroundStyle(Signal.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !f.theme.layoutsToChoose.isEmpty { ThemeImportChoices(theme: theme(f.id)) }
                ForEach(f.notes, id: \.self) { Text(verbatim: $0).font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Signal.rMD).fill(Signal.surface))
    }

    private func theme(_ id: String) -> Binding<Theme> {
        Binding(get: { found.first { $0.id == id }?.theme ?? Theme(name: "") },
                set: { t in if let i = found.firstIndex(where: { $0.id == id }) { found[i].theme = t } })
    }

    private func summary(_ r: ProPresenterThemes.Report) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Added \(r.added.count), replaced \(r.replaced.count), passed over \(r.skipped.count) already here. \(r.failed.count) could not be read.")
                .font(Signal.sans(13, .semibold))
            Text("They are in Looks, Themes and Stage.").font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
            ForEach(r.failed, id: \.self) { Text(verbatim: $0).font(Signal.bodySm).foregroundStyle(Signal.warning) }
            ForEach(r.added + r.replaced, id: \.self) { Text(verbatim: $0).font(Signal.bodySm) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if report == nil {
                Toggle("Replace themes with the same name", isOn: $replacing).toggleStyle(.checkbox)
                    .help("For bringing in a newer version. Presentations already set to the theme stay as they are until you update them.")
            }
            Spacer()
            if report == nil {
                PillButton(title: tr("Cancel"), quiet: true) { dismiss() }.keyboardShortcut(.cancelAction)
                PillButton(title: tr("Import \(picked.count)"), prominent: true) { bring() }
                    .disabled(picked.isEmpty || busy)
            } else {
                PillButton(title: tr("Done"), prominent: true) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: Doing it

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.directoryURL = folder
        if panel.runModal() == .OK, let u = panel.url { report = nil; folder = u }
    }

    private func read() async {
        guard let folder else { return }
        busy = true
        let all = await Task.detached { ProPresenterThemes.read(folder) }.value
        guard !Task.isCancelled else { return }
        found = all.map { f in
            var f = f
            if let here = store.show.themes.first(where: { $0.name.caseInsensitiveCompare(f.theme.name) == .orderedSame }) { f.theme.choose(as: here) }
            return f
        }
        picked = Set(all.map(\.id))
        busy = false
    }

    private func bring() {
        guard UIState.shared.allows(.editLibrary) else { return }
        report = ProPresenterThemes.add(found.filter { picked.contains($0.id) }, replacing: replacing)
    }
}

/// What a theme file doesn't say, asked of whoever imports it: which text box of a layout takes the words, and which others
/// hold the same words in another language. Only for layouts with more than one place for words.
struct ThemeImportChoices: View {
    @Binding var theme: Theme
    @State var open = false

    var body: some View {
        let layouts = theme.layoutsToChoose
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 10) {
                Text("ProPresenter doesn't say which text box is the main one, so check the picked one. Tick a box that holds the same words in another language, and leave titles and other text unticked.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle).fixedSize(horizontal: false, vertical: true)
                ForEach(layouts) { l in row(l) }
            }
            .padding(.top, 6)
        } label: {
            Text(layouts.count == 1 ? "Text boxes of 1 layout" : "Text boxes of \(layouts.count) layouts").font(Signal.sans(12))
                .contentShape(Rectangle()).onTapGesture { open.toggle() }
        }
    }

    private func row(_ l: Theme) -> some View {
        HStack(alignment: .top, spacing: 10) {
            LayoutPicture(slide: ThemeCanvas.slide(.song, in: l), layout: l).frame(width: 130)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: l.layoutName.isEmpty ? l.name : l.layoutName).font(Signal.sans(12, .semibold))
                Picker("Main text", selection: Binding<UUID?>(get: { nil }, set: { id in
                    if let id { theme.eachLayout { if $0.id == l.id { $0.takeAsMain(id) } } }
                })) {
                    Text(verbatim: l.boxName.isEmpty ? tr("Without a name") : l.boxName).tag(UUID?.none)
                    ForEach(l.wordBoxes) { b in Text(verbatim: b.name).tag(UUID?.some(b.id)) }
                }
                .fixedSize()
                ForEach(l.wordBoxes) { b in
                    Toggle("\(b.name) is another language", isOn: Binding(get: { b.isLanguage }, set: { theme.setLanguage($0, named: b.name) }))
                        .toggleStyle(.checkbox)
                }
            }
            .font(Signal.sans(12))
        }
    }
}
