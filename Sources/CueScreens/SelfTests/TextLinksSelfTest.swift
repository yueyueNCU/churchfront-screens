// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import Foundation

/// The links to the slide ({title}, {slide} and the like) in text that is on no slide: messages, the stage's message,
/// notes and a stage layout's own words, and what the upgrade does for messages that had fields with those names. Runs
/// as part of the main suite (BugfixSelfTest).
@MainActor
enum TextLinksSelfTest {
    static func run(_ check: (String, Bool) -> Void) {
        live(check)
        fields(check)
        upgrade(check)
    }

    private static func live(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared, before = store.show
        let was = (live.slide, live.slideShownAt, live.message, live.stageMessage)
        var p = Presentation(name: "Links Song", groups: [SlideGroup(name: "Verse", color: .white, slides: [.text("one"), .text("two")])])
        p.groups[0].slides[0].notes = "{title} {slide}, then {next}, {time}"
        store.update(p)
        defer {
            live.slide = was.0; live.slideShownAt = was.1; live.message = was.2; live.stageMessage = was.3
            store.delete(p.id)
            store.editShow { $0.messages = before.messages; $0.stageLayouts = before.stageLayouts; $0.props = before.props }
        }
        let all = "{title}|{slide}/{slides}|{next}|{Name}|{time}"
        live.slide = Live.Cue(presentationID: p.id, index: 0)
        check("links.filled", live.filled(all) == "Links Song|1/2|two|{Name}|{time}")
        check("links.notes", live.currentSlide?.slide.notes == "Links Song 1, then two, {time}" && store.presentation(p.id)?.groups[0].slides[0].notes == p.groups[0].slides[0].notes)
        check("links.stageText", live.customText("{slide} / {slides}") == "1 / 2" && live.customText("Hi") == "Hi")

        // A message follows the slide, keeps what the operator typed, and its own fields are never filled in.
        let m = MessageDef(name: "Links Test", template: "{Who}: {title} {slide}")
        let own = MessageDef(name: "Links Own", template: "{Title} {title}", typedFields: ["Title"])
        store.editShow { $0.messages += [m, own] }
        live.perform(.showMessage(m.id, ["Who": "Kids"]), source: "test")
        check("links.message", live.messageText == "Kids: Links Song 1")
        live.slide?.index = 1
        check("links.message.follows", live.messageText == "Kids: Links Song 2")
        live.perform(.showMessage(own.id, ["Title": "Welcome"]), source: "test")
        check("links.message.ownField", live.messageText == "Welcome Links Song")
        live.perform(.showMessage(own.id, [:]), source: "test")
        check("links.message.ownFieldEmpty", live.messageText == "{Title} Links Song")

        // With no slide on screen there are no braces left anywhere.
        live.slide = nil
        check("links.noSlide", live.filled(all) == "|/||{Name}|{time}" && live.customText("{slide} / {slides}") == "" && live.customText("{time}") == "{time}")
        check("links.noSlide.sample", live.customText("{slide} / {slides}", sample: true) == "2 / 8")

        // A text box's new name reaches the words that show it.
        var layout = Defaults.stageLayout()
        var item = StageItem(kind: .text, box: .full); item.text = "{next:Links Box}"
        layout.items = [item]
        let message = MessageDef(name: "Links Next", template: "{next:Links Box}")
        store.editShow { $0.stageLayouts.append(layout); $0.messages.append(message); $0.props.append(Prop(name: "Links Prop", elements: [SlideElement(text: "{next:Links Box}")])) }
        var q = p; q.groups[0].slides[1].notes = "{next:Links Box}"; store.update(q)
        store.renameTextBox("Links Box", to: "New Box")
        check("links.renamed", store.show.stageLayouts.last?.items[0].text == "{next:New Box}" && store.show.messages.last?.template == "{next:New Box}"
              && store.show.props.last?.elements[0].text == "{next:New Box}" && store.presentation(p.id)?.groups[0].slides[1].notes == "{next:New Box}")
        let back = (try? JSONEncoder().encode(layout)).flatMap { try? JSONDecoder().decode(StageLayout.self, from: $0) }
        check("links.stageText.stored", back == layout)
    }

    private static func fields(_ check: (String, Bool) -> Void) {
        func tokens(_ t: String, _ typed: [String] = []) -> [String] { MessageDef(name: "T", template: t, typedFields: typed).tokens }
        check("links.fields", tokens("{Name} {title} {Slide} {next:Words} {time}") == ["Name"])
        check("links.fields.typed", tokens("{Title} {title}", ["Title"]) == ["Title"])
        check("links.fields.start", tokens("{Title=Welcome} {slide}") == ["Title"])
        check("links.isLink", SlideFacts.isLink("TITLE") && SlideFacts.isLink("next:A") && !SlideFacts.isLink("Subtitle") && !SlideFacts.isLink("title "))
    }

    /// A library from the version before: a field that has a link's name stays a field, and an older app doesn't save over it.
    private static func upgrade(_ check: (String, Bool) -> Void) {
        let fm = FileManager.default, root = fm.temporaryDirectory.appendingPathComponent("text-links-\(UUID().uuidString)")
        try? fm.createDirectory(at: root.appendingPathComponent("Presentations"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        var o = (try? JSONSerialization.jsonObject(with: e.encode(ShowConfig()))) as? [String: Any] ?? [:]
        o["messages"] = [["name": "Old", "template": "{Title}: {Name} {time}"], ["name": "New", "template": "{title}", "typedFields": [String]()], "odd"]
        o[LibraryUpgrade.versionKey] = 7
        try? JSONSerialization.data(withJSONObject: o).write(to: root.appendingPathComponent("show.json"))
        let s = Store(root: root)
        check("links.upgrade", LibraryUpgrade.current >= 8 && s.refusal == nil && s.show.messages.count == 2
              && s.show.messages.first?.tokens == ["Title", "Name"] && s.show.messages.last?.tokens == [])
        check("links.upgrade.kept", Store(root: root).show.messages.first?.typedFields == ["Title"])
        let older = LibraryUpgrade.open(root, canWrite: true, steps: Array(LibraryUpgrade.steps.prefix(7)))
        check("links.upgrade.olderApp", older.refusal == .newer(LibraryUpgrade.current, app: 7))
    }
}
#endif
