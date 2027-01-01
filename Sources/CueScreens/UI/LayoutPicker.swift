import SwiftUI

// Picking a theme's layout for a presentation or a slide. A theme can have dozens that differ by size or color, so they
// are picked from pictures with the slide's own words in them, and by name only where a menu has no room. None of this
// shows for a theme with one layout.

/// The layout and theme changes made from the editor and the slide grid. Each asks "Edit slides", as every other slide
/// change does, and is one undo step in the library and in the editor.
@MainActor
enum LayoutEdits {
    static func setTheme(_ theme: UUID?, of presentation: UUID) {
        change(presentation) { $0 = Store.shared.changingTheme(of: $0, to: theme) }
    }

    /// The layout its slides use unless they pick another. Nil is the main one.
    static func setLayout(_ layout: UUID?, of presentation: UUID) {
        change(presentation) { pin(&$0, for: layout); $0.layoutID = layout }
    }

    /// Nil follows the presentation.
    static func setLayout(_ layout: UUID?, ofSlides slides: Set<UUID>, in presentation: UUID) {
        change(presentation) { pin(&$0, for: layout); $0.setLayout(layout, ofSlides: slides) }
    }

    /// Takes the theme as it is now, for presentations that have it as it was. One undo step for them all.
    static func takeThemeAgain(_ presentations: [UUID]) {
        guard UIState.shared.allows(.editSlides) else { return }
        EditorHooks.shared.endBurst?()
        for id in presentations { Store.shared.updateAsOneStep(id) { Store.shared.keepTheme(in: &$0, again: true) } }
    }

    /// Picking a layout is giving the presentation that theme, so one that followed its type's keeps it from then on.
    private static func pin(_ p: inout Presentation, for layout: UUID?) {
        if layout != nil, p.themeID == nil { p.themeID = Store.shared.baseTheme(for: p).id }
    }

    private static func change(_ id: UUID, _ body: (inout Presentation) -> Void) {
        guard UIState.shared.allows(.editSlides) else { return }
        EditorHooks.shared.endBurst?()
        Store.shared.updateAsOneStep(id, body)
    }
}

// MARK: - Pictures

extension Theme {
    /// Dark words with no background of their own, meant for a slide's picture. They can't be seen on the dark squares that
    /// stand for a clear background, so a preview puts them on gray.
    var needsLightPreview: Bool {
        let c = text.color
        return background.a == 0 && media == nil && 0.299 * c.r + 0.587 * c.g + 0.114 * c.b < 0.35
    }
    static let lightPreview = Color(white: 0.72)
}

/// A slide in one layout, small, with the layout's name under it.
struct LayoutTile: View {
    var title: String
    var slide: Slide
    var layout: Theme
    var on: Bool
    /// A quiet word after the name.
    var tag: String? = nil
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LayoutPicture(slide: slide, layout: layout, on: on, hovering: hovering)
            (Text(title).foregroundColor(on ? Signal.accent : Signal.ink) + Text(tag.map { " · " + $0 } ?? "").foregroundColor(Signal.inkSubtle))
                .font(Signal.sans(11, on ? .semibold : .regular))
                .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The picture alone, with a ring and a tick when it is the one in use.
struct LayoutPicture: View {
    var slide: Slide
    var layout: Theme
    var on = false
    var hovering = false

    var body: some View {
        CanvasFit(background: Theme.lightPreview, transparent: !layout.needsLightPreview) { SlideCanvas(slide: slide, theme: layout, showsSlideMedia: true) }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(on ? Signal.accentStrong : (hovering ? Signal.lineStrong : Signal.line), lineWidth: on ? 3 : 1))
            .overlay(alignment: .topTrailing) {
                if on {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Signal.onAction, Signal.accentStrong).padding(4)
                }
            }
    }
}

/// Every layout of a presentation's theme, drawn with a slide. For a slide, following the presentation comes first.
struct LayoutGallery: View {
    var presentation: Presentation
    var slide: Slide
    /// Offers following the presentation, which is nil in `picked` and `pick`.
    var canFollow: Bool
    var picked: Set<UUID?>
    var pick: (UUID?) -> Void
    var store = Store.shared

    private var shown: Slide { store.filled(slide, of: presentation) }

    var body: some View {
        let theme = store.theme(for: presentation)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if canFollow { follow(theme) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 10, alignment: .top)], alignment: .leading, spacing: 12) {
                        ForEach(theme.allLayouts) { l in
                            LayoutTile(title: theme.title(of: l.id), slide: shown, layout: l, on: picked.contains(l.id),
                                       tag: l.id == theme.id ? tr("Main", meaning: "layout") : nil)
                                .id(l.id)
                                .onTapGesture { pick(l.id) }
                        }
                    }
                }
                .padding(3)          // room for the ring around the one in use
            }
            .onAppear { if let id = picked.compactMap({ $0 }).first { proxy.scrollTo(id, anchor: .center) } }
        }
    }

    private func follow(_ theme: Theme) -> some View {
        let on = picked.contains(nil), l = theme.layout(of: presentation, slide: nil)
        return Button { pick(nil) } label: {
            HStack(spacing: 10) {
                LayoutPicture(slide: shown, layout: l, on: on).frame(width: 96)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Follow the presentation").font(Signal.sans(12, .semibold)).foregroundStyle(on ? Signal.accent : Signal.ink)
                    Text("Now: \(theme.title(of: l.id))").font(Signal.sans(11)).foregroundStyle(Signal.inkMuted).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: Signal.rMD).fill(on ? Signal.accentSoft : Signal.surfaceRaised))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Uses the presentation's layout, and changes when that does")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The gallery in a popover, with the way to the sheet for several slides.
struct LayoutPopover: View {
    var title: String
    var note: String
    var gallery: LayoutGallery
    var slideID: UUID?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Caps(title)
            Text(note).font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
            gallery.frame(maxHeight: .infinity)
            HStack {
                Spacer()
                PillButton(title: tr("Slide layouts…")) {
                    let id = gallery.presentation.id
                    dismiss()
                    SlideLayouts.open(id, slide: slideID)
                }
                .help("Choose layouts for several slides at once")
            }
        }
        .padding(14)
        // As tall as its rows, up to a height that cuts a row, so it shows there are more.
        .frame(width: 560, height: min(520, 150 + (gallery.canFollow ? 86 : 0) + CGFloat((gallery.store.baseTheme(for: gallery.presentation).layouts.count + 4) / 4) * 112))
        .background(Signal.surface).foregroundStyle(Signal.ink).font(Signal.body)
    }
}

/// The button that says which layout is used and opens the pictures.
private struct LayoutButtonLabel: View {
    var text: String
    var own: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "rectangle.grid.2x2").font(.system(size: 10))
            Text(text).font(Signal.sans(12)).lineLimit(1).truncationMode(.tail)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
        }
        .foregroundStyle(own ? Signal.accent : Signal.ink)
        .padding(.horizontal, 8).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: Signal.rSM).fill(Signal.surfaceRaised))
        .frame(maxWidth: 260, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Rectangle())
    }
}

// MARK: - For a presentation

/// Beside a presentation's theme when that has been changed since: the presentation stays as it is until this is pressed.
struct ThemeUpdateButton: View {
    var presentation: Presentation
    var store = Store.shared

    var body: some View {
        if store.themeHasChanged(since: presentation) {
            Button { LayoutEdits.takeThemeAgain([presentation.id]) } label: {
                Label("Update to the theme", systemImage: "arrow.triangle.2.circlepath").font(Signal.sans(12)).foregroundStyle(Signal.accent)
                    .padding(.horizontal, 8).frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: Signal.rSM).fill(Signal.accentSoft))
            }
            .buttonStyle(.plain).fixedSize()
            .help("The theme \(store.baseTheme(for: presentation).name) has changed since this presentation was set to it. This uses it as it is now.")
        }
    }
}

/// The layout a presentation's slides use, beside its theme.
struct PresentationLayoutButton: View {
    var presentation: Presentation
    var store = Store.shared
    @State private var open = false

    var body: some View {
        let theme = store.baseTheme(for: presentation)
        if !theme.layouts.isEmpty {
            let used = theme.layout(of: presentation, slide: nil).id
            Button { open.toggle() } label: { LayoutButtonLabel(text: tr("Layout: \(theme.title(of: used))"), own: false) }
                .buttonStyle(.plain)
                .help("The layout every slide uses unless it has its own")
                .popover(isPresented: $open, arrowEdge: .bottom) {
                    LayoutPopover(title: tr("Layout for the whole presentation"), note: tr("Slides with a layout of their own keep it."),
                                  gallery: LayoutGallery(presentation: presentation, slide: sample, canFollow: false, picked: [used]) { id in
                                      LayoutEdits.setLayout(id == theme.id ? nil : id, of: presentation.id)
                                      open = false
                                  }, slideID: nil)
                }
        }
    }

    /// The first slide with words that follows the presentation, so the pictures show what would change.
    private var sample: Slide {
        let all = presentation.groups.flatMap(\.slides), words = all.filter { !$0.plainText.isEmpty }
        return words.first { $0.layoutID == nil } ?? words.first ?? all.first ?? ThemeCanvas.slide(presentation.kind)
    }
}

/// The same by name, for the menu of presentation settings, and the sheet for its slides.
struct PresentationLayoutMenu: View {
    var presentation: Presentation
    var store = Store.shared

    var body: some View {
        let theme = store.baseTheme(for: presentation)
        if !theme.layouts.isEmpty {
            Picker("Layout", selection: Binding(get: { theme.layout(of: presentation, slide: nil).id },
                                                set: { LayoutEdits.setLayout($0 == theme.id ? nil : $0, of: presentation.id) })) {
                ForEach(theme.allLayouts) { Text(verbatim: theme.title(of: $0.id)).tag($0.id) }
            }
            Button("Slide layouts…") { SlideLayouts.open(presentation.id, slide: nil) }
        }
    }
}

// MARK: - For one slide

/// The layout one slide uses. In color when the slide has its own.
struct SlideLayoutButton: View {
    var slide: Slide
    var presentation: Presentation
    /// Says it is the slide's layout, where nothing beside it does.
    var captioned = false
    var store = Store.shared
    @State private var open = false

    var body: some View {
        let theme = store.baseTheme(for: presentation)
        if !theme.layouts.isEmpty {
            let own = theme.ownLayout(of: slide), name = theme.title(of: theme.layout(of: presentation, slide: slide).id)
            Button { open.toggle() } label: { LayoutButtonLabel(text: captioned ? tr("Slide layout: \(name)") : name, own: own != nil) }
                .buttonStyle(.plain)
                .help(own == nil ? "This slide follows the presentation's layout. Click to give it another." : "This slide has its own layout. Click to change it.")
                .popover(isPresented: $open, arrowEdge: .bottom) {
                    LayoutPopover(title: tr("Layout for this slide"), note: tr("Shown with this slide's words."),
                                  gallery: LayoutGallery(presentation: presentation, slide: slide, canFollow: true, picked: [own]) { id in
                                      LayoutEdits.setLayout(id, ofSlides: [slide.id], in: presentation.id)
                                      open = false
                                  }, slideID: slide.id)
                }
        }
    }
}

/// The same as a row of the full editor's slide form.
struct SlideLayoutRow: View {
    var slide: Slide
    var presentation: Presentation
    var store = Store.shared

    var body: some View {
        if !store.baseTheme(for: presentation).layouts.isEmpty {
            HStack {
                Text("Layout")
                Spacer()
                SlideLayoutButton(slide: slide, presentation: presentation)
                Button("Slide layouts…") { SlideLayouts.open(presentation.id, slide: slide.id) }
                    .help("Choose layouts for several slides at once")
            }
        }
    }
}

/// The same by name, for a slide's context menu.
struct SlideLayoutMenu: View {
    var slide: Slide
    var presentation: Presentation
    var store = Store.shared

    var body: some View {
        let theme = store.baseTheme(for: presentation)
        if !theme.layouts.isEmpty {
            Picker("Layout", selection: Binding(get: { theme.ownLayout(of: slide) },
                                                set: { LayoutEdits.setLayout($0, ofSlides: [slide.id], in: presentation.id) })) {
                Text("Follow the presentation (\(theme.title(of: theme.layout(of: presentation, slide: nil).id)))").tag(UUID?.none)
                Divider()
                ForEach(theme.allLayouts) { Text(verbatim: theme.title(of: $0.id)).tag(Optional($0.id)) }
            }
            .pickerStyle(.menu)
            Button("Slide layouts…") { SlideLayouts.open(presentation.id, slide: slide.id) }
        }
    }
}
