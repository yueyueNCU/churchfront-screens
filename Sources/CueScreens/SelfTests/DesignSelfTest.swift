// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// CUESCREENS_DESIGNTEST=<dir> (with CUESCREENS_TOOLTEST, on a library copy):
/// type themes, Show mode gates, stage layouts on looks and slides, and
/// pictures of the operator window, Show mode, its customizer and the Looks,
/// Themes and Stage window. Puts Show mode back as it found it.
@MainActor
enum DesignSelfTest {
    static func run(_ dir: URL) async -> [String: Any] {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var r: [String: Any] = [:]
        let store = Store.shared, ui = UIState.shared, live = Live.shared
        let wasShowMode = ui.showMode
        let savedProfile = store.show.showProfile

        // Type themes, as seeded on load.
        var types: [String: String] = [:]
        for k in PresentationKind.allCases { types[k.rawValue] = store.typeTheme(k)?.name ?? "none" }
        r["type_themes"] = types
        var own: [String: Int] = [:], follow: [String: Int] = [:]
        for p in store.presentations {
            let key = "\(p.kind.rawValue)/\(store.theme(for: p).name)"
            if p.themeID == nil { follow[key, default: 0] += 1 } else { own[key, default: 0] += 1 }
        }
        r["following_type"] = follow
        r["own_theme"] = own
        // A type theme change reaches presentations that follow it, and not the ones with their own.
        if let song = store.presentations.first(where: { $0.kind == .song && $0.themeID == nil }),
           let other = store.show.themes.first(where: { $0.id != store.typeTheme(.song)?.id }) {
            let before = store.typeTheme(.song)?.id
            store.setTypeTheme(.song, other.id)
            r["follows_type_change"] = store.theme(for: song).id == other.id
            store.setTypeTheme(.song, before)
            r["type_change_undone"] = store.theme(for: song).id == before
        }

        // Show mode gates.
        ui.customizingShow = false
        ui.showMode = false
        r["edit_mode_all_open"] = ShowGate.allCases.allSatisfy { ui.gate($0) == .open }
        ui.showMode = true
        store.editShow { $0.showProfile = ShowProfile() }
        r["standard_hidden"] = ShowGate.allCases.filter { ui.gate($0) == .hidden }.map(\.rawValue)
        r["standard_tabs"] = UIState.SidebarMode.visible.map(\.rawValue)
        r["standard_tools"] = UIState.Tool.visible.map(\.rawValue)
        store.editShow { $0.showProfile.set(.switchPlaylist, .locked); $0.showProfile.set(.editPlaylist, .locked); $0.showProfile.set(.timers, .locked) }
        r["locked_switch_refused"] = !ui.allows(.switchPlaylist)
        r["locked_timers_shown"] = UIState.Tool.visible.contains(.timers)
        r["edit_slides_still_open"] = ui.allows(.editSlides)
        ui.customizingShow = true
        r["customizing_all_open"] = ShowGate.allCases.allSatisfy { ui.gate($0) == .open }
        // A gate can't take a state it doesn't have; an unknown state from a newer build is dropped.
        var p = ShowProfile(); p.set(.monitors, .locked)
        r["no_lock_for_monitors"] = p.state(.monitors) == .open
        let json = #"{"states":{"timers":"open","ask":"sideways","nothing":"hidden"}}"#
        let decoded = try? JSONDecoder().decode(ShowProfile.self, from: Data(json.utf8))
        r["lenient_profile"] = decoded.map { $0.state(.timers) == .open && $0.state(.ask) == .hidden } ?? false
        r["cycle_switch_playlist"] = [ShowProfile().next(.switchPlaylist).rawValue, { var q = ShowProfile(); q.set(.switchPlaylist, .hidden); return q.next(.switchPlaylist).rawValue }()]

        // Stage layouts: a slide's action, then a look clears it.
        if let stage = store.show.screens.first(where: { $0.role == .stage }) {
            var second = store.show.stageLayouts.first { $0.id != store.stageLayoutID(for: stage) }
            if second == nil {
                var l = Defaults.stageLayout(); l.name = "Design Test Layout"
                store.editShow { $0.stageLayouts.append(l) }
                second = l
            }
            let before = store.stageLayoutID(for: stage)
            live.perform(.setStageLayout(screen: nil, layout: second!.id))
            r["stage_action_applies"] = store.stageLayoutID(for: stage) == second!.id
            live.perform(.setLook(store.currentLook.id))
            r["look_clears_stage_action"] = store.stageLayoutID(for: stage) == before
            r["parser_stage_layout"] = CommandParser.parse("stage layout \(second!.name)") == [.setStageLayout(screen: nil, layout: second!.id)]
            r["parser_stage_message_kept"] = CommandParser.parse("stage Two minutes") == [.stageMessage("Two minutes")]
        } else {
            r["stage"] = "no stage screen in this library"
        }

        // Pictures.
        func capture(_ view: some View, _ size: CGSize, _ name: String) async {
            let w = NSWindow(contentRect: NSRect(origin: CGPoint(x: 60, y: 60), size: size), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.animationBehavior = .none
            w.contentView = NSHostingView(rootView: view.preferredColorScheme(.dark))
            w.orderFront(nil)
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
            }
            w.close()
        }
        let big = CGSize(width: 1560, height: 940)
        ui.customizingShow = false
        ui.showMode = false
        ui.sidebar = .library
        await capture(MainView(), big, "1-edit-mode-library")
        ui.showMode = true
        ui.sidebar = .playlists
        await capture(MainView(), big, "2-show-mode")
        ui.customizingShow = true
        await capture(MainView(), big, "3-customizing")
        ui.customizingShow = false
        let d = DesignWindow.shared
        d.pick = .themes(store.typeTheme(.song)?.id)
        await capture(DesignView(), CGSize(width: 1320, height: 860), "4-design-theme")
        d.pick = .look(store.currentLook.id)
        await capture(DesignView(), CGSize(width: 1320, height: 860), "5-design-look")
        d.pick = .stage(store.show.stageLayouts.first?.id)
        await capture(DesignView(), CGSize(width: 1320, height: 860), "6-design-stage")

        // A theme with named text boxes, a slide of it in the editor, and one of its texts in the inspector.
        let named = { (s: Slide, t: Theme) in s.elements.filter { $0.kind == .text && (t.slot($0.name) ?? 0) > 0 } }
        if let p = store.presentations.first(where: { p in p.groups.first?.slides.first.map { !named($0, store.theme(for: p)).isEmpty } ?? false }),
           let slide = p.groups.first?.slides.first {
            let theme = store.theme(for: p)
            d.pick = .themes(theme.id); d.box = theme.boxes[0].id
            await capture(DesignView(), CGSize(width: 1320, height: 860), "7-design-theme-box")
            d.oneLanguage = true; d.box = nil
            await capture(DesignView(), CGSize(width: 1320, height: 860), "8-design-one-language")
            d.oneLanguage = false
            await capture(EditorView(presentationID: p.id), CGSize(width: 1300, height: 900), "9-editor-text-boxes")
            if let e = named(slide, theme).first {
                await capture(ObjectInspector(element: .constant(e), theme: theme.facing(e), named: true, onDelete: {}, onEditMedia: {}, previewBuild: {}),
                              CGSize(width: 820, height: 820), "10-text-inspector")
            }
        }

        // A lower third and a stage layout that say which text they show.
        if let lt = store.show.lowerThirds.first(where: { $0.textBox != nil }) {
            await capture(LowerThirdEditor(design: .constant(lt)), CGSize(width: 1100, height: 1000), "11-lower-third-words")
        }
        if let layout = store.show.stageLayouts.first(where: { $0.items.contains { $0.textBox != nil } }) {
            d.pick = .stage(layout.id)
            await capture(DesignView(), CGSize(width: 1320, height: 860), "12-stage-words")
        }

        // The theme the Bible window makes for two translations.
        if let second = BibleLibrary.second {
            let made = BibleTools.makeTheme(for: BibleTools.boxes(BibleLibrary.current, second))
            d.pick = .themes(made.id); d.box = nil
            await capture(DesignView(), CGSize(width: 1320, height: 860), "13-two-translations")
            store.editShow { $0.themes.removeAll { $0.id == made.id } }
        }

        // Back as found: this test shares Show mode's preference with the real app.
        store.editShow { $0.showProfile = savedProfile }
        ui.customizingShow = false
        ui.showMode = wasShowMode
        return r
    }
}
#endif
