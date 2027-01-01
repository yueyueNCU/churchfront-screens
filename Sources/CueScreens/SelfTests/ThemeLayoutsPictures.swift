// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// CUESCREENS_LAYOUTSHOTS=<dir> (with CUESCREENS_TOOLTEST, on a throwaway library): pictures of everything that shows a
/// theme's layouts, for the first presentation whose theme has more than one, and mouse clicks in the real windows to
/// check what they pick. Changes the library it runs on and puts it back.
@MainActor
enum ThemeLayoutsPictures {
    static func run(_ dir: URL) async -> [String: Any] {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var r: [String: Any] = [:]
        let store = Store.shared, ui = UIState.shared, design = DesignWindow.shared
        guard let p = store.presentations.first(where: { store.baseTheme(for: $0).layouts.count > 1 && $0.groups.flatMap(\.slides).count > 3 }),
              let main = NSApp.windows.first(where: { $0.title == "Churchfront Screens" }) else { return ["skipped": "no presentation with layouts"] }
        let before = store.snapshot(), wasMode = ui.mode, theme = store.baseTheme(for: p), slides = p.groups.flatMap(\.slides)
        func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
        func picture(_ v: NSView?, _ name: String) {
            guard let v, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { r["no picture of \(name)"] = true; return }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
        }
        func inWindow(_ view: some View, _ size: CGSize, _ body: (NSWindow) async -> Void) async {
            let w = NSWindow(contentRect: NSRect(origin: CGPoint(x: 60, y: 60), size: size), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false; w.animationBehavior = .none
            w.contentView = NSHostingView(rootView: view.preferredColorScheme(.dark))
            w.orderFront(nil)
            await wait(1.5)
            await body(w)
            w.close()
        }
        // Clicks, by the label VoiceOver reads. SwiftUI's elements answer the accessibility methods without declaring the
        // protocol, so they are asked by key.
        func ask(_ e: NSObject, _ key: String) -> Any? { e.responds(to: NSSelectorFromString(key)) ? e.value(forKey: key) : nil }
        // `field` finds a text field by what is in it.
        func find(_ label: String, in e: NSObject, field: Bool, _ depth: Int = 0) -> NSObject? {
            guard depth < 60 else { return nil }
            if field { if ask(e, "accessibilityRole") as? String == "AXTextField", ask(e, "accessibilityValue") as? String == label { return e } }
            else if ask(e, "accessibilityLabel") as? String == label || ask(e, "accessibilityTitle") as? String == label { return e }
            for c in ask(e, "accessibilityChildren") as? [NSObject] ?? [] { if let hit = find(label, in: c, field: field, depth + 1) { return hit } }
            return nil
        }
        // What a confirmation says: the Mac draws those itself, and they come out blank in a picture.
        func words(_ e: NSObject?, _ depth: Int = 0) -> [String] {
            guard let e, depth < 60 else { return [] }
            let own = ["accessibilityValue", "accessibilityTitle", "accessibilityLabel"].lazy.compactMap { ask(e, $0) as? String }.first { !$0.isEmpty }
            return (own.map { [$0] } ?? []) + (ask(e, "accessibilityChildren") as? [NSObject] ?? []).flatMap { words($0, depth + 1) }
        }
        func click(_ label: String, in w: NSWindow?, _ keys: NSEvent.ModifierFlags = [], field: Bool = false) async -> Bool {
            guard let w, let v = w.contentView, let hit = find(label, in: v, field: field), let frame = (ask(hit, "accessibilityFrame") as? NSValue)?.rectValue else {
                r["not found: \(label)"] = true; return false
            }
            let f = w.convertFromScreen(frame), at = NSPoint(x: f.midX, y: f.midY)
            if !NSApp.isActive || !w.isKeyWindow { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); await wait(1) }
            for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                if let e = NSEvent.mouseEvent(with: t, location: at, modifierFlags: keys, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                              context: nil, eventNumber: 0, clickCount: 1, pressure: t == .leftMouseDown ? 1 : 0) { NSApp.postEvent(e, atStart: false) }
            }
            await wait(0.7)
            return true
        }

        // SwiftUI makes its elements only once something reads them, as VoiceOver does.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))

        // The theme editor: many layouts, one of the last open, a small window, and a theme with one.
        let size = CGSize(width: 1320, height: 860)
        design.pick = .themes(theme.id); design.layout = nil; design.box = nil
        await inWindow(DesignView(), size) { picture($0.contentView, "1-theme-editor") }
        DesignWindow.open(.themes(theme.layouts[theme.layouts.count / 2].id))
        await inWindow(DesignView(), size) { picture($0.contentView, "2-theme-editor-other-layout") }
        await inWindow(DesignView(), CGSize(width: 980, height: 620)) { picture($0.contentView, "3-theme-editor-small") }
        if let one = store.show.themes.first(where: { $0.layouts.isEmpty }) {
            design.pick = .themes(one.id)
            await inWindow(DesignView(), size) { picture($0.contentView, "4-theme-editor-one-layout") }
            await inWindow(DesignView(), CGSize(width: 980, height: 620)) { picture($0.contentView, "4b-theme-editor-one-layout-small") }
        }
        design.pick = .themes(theme.id); design.layout = theme.id
        await inWindow(DesignView(), size) { w in
            w.makeKey()
            let name = theme.title(of: theme.layouts[1].id)
            _ = await click(name, in: w)
            r["editor: click opens"] = design.layout == theme.layouts[1].id
            // A name being typed goes to the layout it was typed for when another is opened.
            func type(_ text: String) { if let t = w.firstResponder as? NSTextView { t.selectAll(nil); t.insertText(text, replacementRange: t.selectedRange()) } else { r["nowhere to type \(text)"] = true } }
            func names() -> [String] { store.theme(theme.id)?.layouts.map(\.name) ?? [] }
            _ = await click(tr("Layout name"), in: w)
            type("甲")
            _ = await click(theme.title(of: theme.layouts[2].id), in: w)
            r["editor: typed name stays with its layout"] = names()[1] == "甲" && names()[2] == theme.layouts[2].name && design.layout == theme.layouts[2].id
            // Adding copies the open one and takes its name at once.
            _ = await click(tr("Add layout"), in: w)
            await wait(0.5)
            type("乙")
            w.makeFirstResponder(nil)
            await wait(0.5)
            r["editor: added after the open one"] = names().count == theme.layouts.count + 1 && names()[3] == "乙" && design.layout == store.theme(theme.id)?.layouts[3].id
            picture(w.contentView, "5-theme-editor-added")
            // A name that is taken is refused, and says so.
            _ = await click(tr("Layout name"), in: w)
            type("甲")
            w.makeFirstResponder(nil)
            await wait(0.5)
            r["editor: taken name refused"] = names()[3] == "乙"
            picture(w.contentView, "5b-theme-editor-name-taken")
            // What deleting a layout in use says, and renaming a text box other layouts have.
            design.layout = theme.layouts.first { store.usesOfLayout($0.id).slides > 1 }?.id
            await wait(0.7)
            _ = await click(tr("Delete this layout"), in: w)
            await wait(0.7)
            r["dialog: delete"] = words(w.attachedSheet?.contentView)
            _ = await click(tr("Delete"), in: w.attachedSheet)
            r["editor: deleted"] = names().count == theme.layouts.count
            _ = await click(theme.boxName, in: w, field: true)
            type("丙")
            w.makeFirstResponder(nil)
            await wait(0.9)
            r["dialog: rename a text box"] = words(w.attachedSheet?.contentView)
            _ = await click(tr("Only in this layout"), in: w.attachedSheet)
            r["editor: box renamed in one layout"] = store.theme(theme.id)?.allLayouts.filter { $0.boxName == "丙" }.count == 1
        }
        store.editShow { s in if let i = s.themes.firstIndex(where: { $0.id == theme.id }) { s.themes[i] = theme } }

        // The operator window: the grid with its settings open, and the simple and full editors.
        main.setContentSize(NSSize(width: 1560, height: 940))
        ui.mode = .program; ui.editing = false; ui.sidebar = .library; ui.playlistID = nil
        ui.presentationID = p.id; ui.openSettings.insert(p.id); ui.selectedSlideID = slides[2].id
        await wait(1.5)
        picture(main.contentView, "6-slide-grid")
        main.makeKeyAndOrderFront(nil)
        _ = await click(tr("Layout: \(theme.title(of: theme.layout(of: p, slide: nil).id))"), in: main)
        func popover() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.className.contains("Popover") } }
        await wait(0.6)
        picture(popover()?.contentView, "7-popover-presentation")
        let picked = theme.layouts[6]
        _ = await click(theme.title(of: picked.id), in: popover())
        r["popover: presentation's layout"] = store.presentation(p.id)?.layoutID == picked.id
        store.update(p)
        ui.editing = true
        UserDefaults.standard.set(false, forKey: "editorFull")
        await wait(1.5)
        picture(main.contentView, "8-editor-simple")
        let now = store.presentation(p.id)!, third = now.groups.flatMap(\.slides)[2]
        _ = await click(tr("Slide layout: \(theme.title(of: theme.layout(of: now, slide: third).id))"), in: main)
        await wait(0.6)
        picture(popover()?.contentView, "9-popover-slide")
        _ = await click(theme.title(of: theme.layouts[2].id), in: popover())
        r["popover: slide's layout"] = store.presentation(p.id)?.groups.flatMap(\.slides)[2].layoutID == theme.layouts[2].id
        // Two quick changes are two undo steps in the editor.
        LayoutEdits.setLayout(theme.layouts[3].id, ofSlides: [third.id], in: p.id)
        await wait(0.1)
        EditorHooks.shared.undo?()
        await wait(0.2)
        r["editor: undo takes back one"] = store.presentation(p.id)?.groups.flatMap(\.slides)[2].layoutID == theme.layouts[2].id
        EditorHooks.shared.undo?()
        await wait(0.2)
        r["editor: undo takes back the other"] = store.presentation(p.id)?.groups.flatMap(\.slides)[2].layoutID == third.layoutID
        UserDefaults.standard.set(true, forKey: "editorFull")
        await wait(1.5)
        picture(main.contentView, "10-editor-full")
        UserDefaults.standard.set(false, forKey: "editorFull")
        ui.editing = false
        await inWindow(Form { SlideLayoutRow(slide: slides[3], presentation: p) }.formStyle(.grouped), CGSize(width: 720, height: 90)) { picture($0.contentView, "10b-editor-slide-form") }
        await wait(0.5)

        // The sheet: picking with the mouse and the keys held, then a layout for what is picked.
        store.update(p)
        let live = Live.shared.slide
        SlideLayouts.open(p.id, slide: slides[1].id)
        await wait(1.8)
        let sheet = main.attachedSheet
        picture(sheet?.contentView, "11-sheet")
        func label(_ i: Int) -> String {
            let q = store.presentation(p.id)!
            return String(localized: "Slide \(i + 1), \(theme.title(of: theme.layout(of: q, slide: q.groups.flatMap(\.slides)[i]).id))")
        }
        let pick = theme.layouts[6]
        _ = await click(label(1), in: sheet)
        _ = await click(label(3), in: sheet, .shift)
        _ = await click(label(5), in: sheet, .command)
        picture(sheet?.contentView, "12-sheet-picked")
        _ = await click(theme.title(of: pick.id), in: sheet)
        let ids = store.presentation(p.id)!.groups.flatMap(\.slides).map(\.layoutID)
        r["sheet: applied to"] = ids.indices.filter { ids[$0] == pick.id && slides[$0].layoutID != pick.id }
        r["sheet: applies to the picked ones only"] = ids.indices.allSatisfy { ids[$0] == ([1, 2, 3, 5].contains($0) ? pick.id : slides[$0].layoutID) }
        picture(sheet?.contentView, "13-sheet-applied")
        r["sheet: nothing live"] = Live.shared.slide == live
        store.undo()
        await wait(0.5)
        r["sheet: one undo"] = store.presentation(p.id)?.groups == p.groups
        if let sheet { main.endSheet(sheet) }
        SlideLayouts.shared.request = nil
        await wait(0.5)

        // A theme changed after presentations were set to it: they stay as they were until they are updated.
        var own = p, other = p
        own.themeID = theme.id; other.themeID = theme.id; other.id = UUID(); other.name = p.name + " 2"
        store.update(own); store.update(other)
        store.editShow { s in for i in s.themes.indices where s.themes[i].id == theme.id { s.themes[i].eachLayout { $0.background = RGBA(r: 0.6, g: 0.1, b: 0.1); $0.media = nil } } }
        func behind() -> Set<UUID> { Set(store.presentations(setTo: theme.id).behind.map(\.id)) }
        ui.mode = .program; ui.presentationID = p.id
        await wait(1.5)
        r["copy: both behind"] = behind() == [own.id, other.id]
        picture(main.contentView, "14-copy-behind")
        main.makeKeyAndOrderFront(nil)
        _ = await click(tr("Update to the theme"), in: main)
        r["copy: one updated"] = behind() == [other.id]
        picture(main.contentView, "15-copy-updated")
        store.undo()
        await wait(0.3)
        r["copy: undone"] = behind() == [own.id, other.id]
        design.pick = .themes(theme.id); design.layout = nil; design.box = nil
        await inWindow(DesignView(), size) { w in
            picture(w.contentView, "16-copy-theme-editor")
            _ = await click(tr("Update \(2) to the theme as it is now…"), in: w)
            await wait(0.6)
            r["dialog: update"] = words(w.attachedSheet?.contentView)
            _ = await click(tr("Update"), in: w.attachedSheet)
            r["copy: all updated"] = behind().isEmpty
        }
        store.delete(other.id)

        store.restoreLibrary(before, name: "")
        ui.mode = wasMode
        return r
    }
}
#endif
