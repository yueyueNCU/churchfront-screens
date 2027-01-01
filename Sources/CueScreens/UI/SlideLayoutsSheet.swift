import AppKit
import SwiftUI

/// Asks the operator window for the sheet that sets the layouts of several slides.
@MainActor
@Observable
final class SlideLayouts {
    static let shared = SlideLayouts()
    struct Request: Identifiable {
        let id = UUID()
        var presentation: UUID
        /// Picked when it opens.
        var slide: UUID?
    }
    var request: Request?

    static func open(_ presentation: UUID, slide: UUID?) {
        guard UIState.shared.allows(.editSlides) else { return }
        // After a popover or menu has closed, or the sheet would close with it.
        DispatchQueue.main.async { shared.request = Request(presentation: presentation, slide: slide) }
    }
}

extension View {
    func slideLayoutsSheet() -> some View { modifier(SlideLayoutsPresenter()) }
}

private struct SlideLayoutsPresenter: ViewModifier {
    @Bindable var layouts = SlideLayouts.shared
    func body(content: Content) -> some View {
        content.sheet(item: $layouts.request) { SlideLayoutsSheet(presentationID: $0.presentation, picks: SlidePicks($0.slide.map { [$0] } ?? [])) }
    }
}

/// Every slide of a presentation on the left, picked as in any Mac list; the theme's layouts on the right, where a click
/// puts one on the picked slides. It only changes the slides: nothing here goes to a screen.
struct SlideLayoutsSheet: View {
    var presentationID: UUID
    @State var picks: SlidePicks
    var store = Store.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let p = store.presentation(presentationID) {
                let order = p.groups.flatMap(\.slides).map(\.id)
                VStack(spacing: 0) {
                    header(p, order)
                    Hairline()
                    HStack(spacing: 0) {
                        slides(p, order)
                        Hairline(vertical: true)
                        layouts(p).frame(width: 412).background(Signal.surface)
                    }
                }
                .onChange(of: order) { _, now in picks.keep(now) }
            } else {
                Text("This presentation was removed.").foregroundStyle(Signal.inkSubtle).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onAppear { dismiss() }
            }
        }
        .frame(minWidth: 980, idealWidth: 1100, minHeight: 600, idealHeight: 700)
        .background(Signal.bg).foregroundStyle(Signal.ink).font(Signal.body)
    }

    private func header(_ p: Presentation, _ order: [UUID]) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Slide layouts").font(Signal.subheading)
                Text("\(p.name) · \(store.baseTheme(for: p).name)").font(Signal.bodySm).foregroundStyle(Signal.inkMuted).lineLimit(1)
            }
            Spacer()
            PillButton(title: tr("Select All"), quiet: true) { picks.selectAll(order) }
                .keyboardShortcut("a", modifiers: .command)
            PillButton(title: tr("Done"), prominent: true) { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Signal.surface)
    }

    // MARK: Slides

    private func slides(_ p: Presentation, _ order: [UUID]) -> some View {
        let theme = store.theme(for: p)
        let numbers = Dictionary(order.enumerated().map { ($1, $0 + 1) }, uniquingKeysWith: { a, _ in a })
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(p.groups.filter { !$0.slides.isEmpty }) { g in
                        VStack(alignment: .leading, spacing: 8) {
                            groupHeader(g)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                                ForEach(g.slides) { s in
                                    cell(s, number: numbers[s.id] ?? 0, p, theme)
                                        .id(s.id)
                                        .onTapGesture {
                                            let keys = modifiers
                                            picks.click(s.id, command: keys.contains(.command), shift: keys.contains(.shift), in: order)
                                        }
                                }
                            }
                        }
                    }
                }
                .padding(18)
            }
            .onAppear { if let id = picks.ids.first { proxy.scrollTo(id, anchor: .center) } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var modifiers: NSEvent.ModifierFlags { NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags }

    /// Clicking a group's name picks all of it.
    private func groupHeader(_ g: SlideGroup) -> some View {
        Button { picks.click(group: g.slides.map(\.id), adding: !modifiers.isDisjoint(with: [.command, .shift])) } label: {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(g.color.color).frame(width: 9, height: 9)
                Text(g.name).font(Signal.sans(12, .bold)).lineLimit(1)
                Text("Select group").font(Signal.sans(11)).foregroundStyle(Signal.accent)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Select every slide in \(g.name). Command-click adds them to what is selected.")
    }

    private func cell(_ s: Slide, number: Int, _ p: Presentation, _ theme: Theme) -> some View {
        let on = picks.ids.contains(s.id), l = theme.layout(of: p, slide: s), own = theme.ownLayout(of: s) != nil
        return VStack(alignment: .leading, spacing: 5) {
            CanvasFit(transparent: true) { SlideCanvas(slide: store.filled(s, of: p), theme: l, showsSlideMedia: true) }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(number)").font(Signal.mono(11, .medium)).foregroundStyle(Signal.inkSubtle)
                // In color when the slide has a layout of its own; quiet when it follows the presentation.
                Text(verbatim: theme.title(of: l.id)).font(Signal.sans(11, own ? .semibold : .regular))
                    .foregroundStyle(own ? Signal.accent : Signal.inkMuted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Signal.rMD).fill(on ? Signal.accentSoft : Signal.surface))
        .overlay(RoundedRectangle(cornerRadius: Signal.rMD).stroke(on ? Signal.accentStrong : .clear, lineWidth: 2))
        .opacity(s.enabled ? 1 : 0.5)
        .contentShape(Rectangle())
        .help(own ? "Has its own layout: \(theme.title(of: l.id))" : "Follows the presentation: \(theme.title(of: l.id))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Slide \(number), \(theme.title(of: l.id))")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Layouts

    private func layouts(_ p: Presentation) -> some View {
        let theme = store.baseTheme(for: p), all = p.groups.flatMap(\.slides)
        let chosen = all.filter { picks.ids.contains($0.id) }
        // The pictures have the words of the first picked slide.
        let sample = chosen.first { !$0.plainText.isEmpty } ?? chosen.first ?? all.first ?? ThemeCanvas.slide(p.kind)
        return VStack(alignment: .leading, spacing: 10) {
            Text(chosen.isEmpty ? "No slides selected" : chosen.count == 1 ? "1 slide selected" : "\(chosen.count) slides selected")
                .font(Signal.sans(13, .semibold))
            Text(chosen.isEmpty ? "Click slides on the left. Command-click adds one, Shift-click a run." : "Click a layout to use it on them.")
                .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
            LayoutGallery(presentation: p, slide: sample, canFollow: true, picked: Set(chosen.map(theme.ownLayout))) { id in
                LayoutEdits.setLayout(id, ofSlides: picks.ids, in: p.id)
            }
            .disabled(chosen.isEmpty).opacity(chosen.isEmpty ? 0.4 : 1)
        }
        .padding(.horizontal, 15).padding(.top, 14)
    }
}
