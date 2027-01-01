import Foundation

/// A workspace's props, and what its macros do to them, for the slides `ProPresenterSongs` reads. A church may show a song's
/// name with a prop over every slide, put up by the first one, and take it down with a macro on the next item's first slide.
///
/// Field numbers, as found in the church's own files:
///
///     Props          2 props, each like a cue: 1 {1 id}, 2 name, 10 actions
///     Macros         2 macros: 1 {1 id}, 2 name, 4 actions
///     Action         9 type: 5 clear, 6 prop, 15 what a prop looks like, 23 macro
///                    23 {3 {1 base slide}}, 26 {2 what is cleared, 4 for props}, 28 {3 a prop}, 40 {1 a macro}
///     Reference      1 {1 id}, 2 name
struct WorkspaceProps {
    struct Item { var name: String; var actions: [PBMessage] }
    private(set) var props: [UUID: Item] = [:]
    private(set) var macros: [UUID: Item] = [:]

    init(in root: URL?) {
        guard let folder = root?.appendingPathComponent("Configuration") else { return }
        func items(_ file: String, actions: Int) -> [UUID: Item] {
            guard let d = try? Data(contentsOf: folder.appendingPathComponent(file)) else { return [:] }
            var out: [UUID: Item] = [:]
            for m in PBMessage(d).messages(2) {
                guard let id = Self.id(m.message(1)) else { continue }
                out[id] = Item(name: m.string(2)?.precomposedStringWithCanonicalMapping ?? "", actions: m.messages(actions))
            }
            return out
        }
        props = items("Props", actions: 10)
        macros = items("Macros", actions: 4)
    }

    private static func id(_ m: PBMessage?) -> UUID? { m?.string(1).flatMap(UUID.init(uuidString:)) }
    private static func name(_ m: PBMessage?) -> String { m?.string(2)?.precomposedStringWithCanonicalMapping ?? "" }

    /// What a slide's actions do to props.
    struct Effect {
        var clears = false
        /// The props it shows, in order, and the names of those that aren't in the workspace.
        var shows: [UUID] = []
        var missing: [String] = []
        /// Macros that do something else, or aren't in the workspace.
        var otherMacros = false
    }

    /// Props are cleared before any is shown, wherever the clear is among the actions: the church's macros that show a camera
    /// prop clear the props last, and its songs put the clear on either side of the title.
    func effect(of actions: [PBMessage]) -> Effect {
        var e = Effect(), running = Set<UUID>()
        func run(_ actions: [PBMessage], inMacro: Bool) {
            for a in actions {
                switch a.int(9) ?? 0 {
                case 5 where a.message(26)?.int(2) == 4: e.clears = true
                case 6:
                    let prop = a.at(28, 3)
                    if let id = Self.id(prop?.message(1)), props[id] != nil { if !e.shows.contains(id) { e.shows.append(id) } }
                    else { e.missing.append(Self.name(prop)) }
                case 23:
                    guard let id = Self.id(a.at(40, 1, 1)), let m = macros[id] else { e.otherMacros = true; continue }
                    // A macro that runs itself would never end.
                    if running.insert(id).inserted { run(m.actions, inMacro: true); running.remove(id) }
                default: if inMacro { e.otherMacros = true }
                }
            }
        }
        run(actions, inMacro: false)
        return e
    }

    /// A prop as an overlay here, under its own id, so bringing it in twice finds it. Nil when nothing of it can come in, such
    /// as one that only shows a camera.
    func overlay(_ id: UUID, losses: inout Set<ProPresenterSongs.Loss>, bring: (PBMessage?) -> MediaRef?) -> Prop? {
        guard let item = props[id], let base = item.actions.lazy.compactMap({ $0.at(23, 3, 1) }).first else { return nil }
        var lost = Set<ProPresenterSongs.Loss>()
        var elements = ProPresenterSongs.elements(of: base, losses: &lost, bring: bring)
        guard !elements.isEmpty else { losses.formUnion(lost.contains(.liveInput) ? [.liveInput] : lost); return nil }
        losses.formUnion(lost)
        // Without the camera that was on it, a background would only cover the slide.
        if base.bool(4) == true, !lost.contains(.liveInput), let c = base.message(5).flatMap(ProPresenterImport.color(from:)) {
            elements.insert(SlideElement(kind: .shape, box: .full, fill: c), at: 0)
        }
        return Prop(id: id, name: item.name, elements: elements)
    }
}
