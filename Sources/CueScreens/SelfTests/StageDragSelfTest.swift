// Development self-tests: compiled into debug builds only, never into a release.
#if DEBUG
import AppKit
import SwiftUI

/// Dragging in the stage layout editor (StageLayoutEditor.swift), with real mouse events in a window of its own: an
/// item lands where the mouse took it, and a whole drag is one change to the show. Runs as part of the main suite
/// (BugfixSelfTest).
@MainActor
enum StageDragSelfTest {
    /// Counts the changes the editor makes to the layout.
    private final class Writes { var count = 0 }
    /// The same for the contents of a scroll view, which are in a view of SwiftUI's own.
    private static func takeFirstMouse(_ view: NSView?) {
        guard let view, !view.acceptsFirstMouse(for: nil) else { return }
        let yes: @convention(block) (NSView, NSEvent?) -> Bool = { _, _ in true }
        class_replaceMethod(type(of: view), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(yes), "B@:@")
    }
    /// Takes the press even when another app is in front, as it can be while the tests run.
    private final class Host<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    static func run(_ check: (String, Bool) -> Void) async {
        let store = Store.shared, before = store.show.stageLayouts
        defer { store.editShow { $0.stageLayouts = before } }
        // One item, so that only the canvas and the grid can move it off the mouse's path.
        var layout = Defaults.stageLayout()
        layout.id = UUID(); layout.name = "Drag Test"
        layout.items = [StageItem(kind: .currentText, box: Box(x: 100, y: 100, w: 600, h: 300))]
        store.editShow { $0.stageLayouts.append(layout) }
        func box() -> Box { store.show.stageLayouts.last?.items.first?.box ?? .full }

        let writes = Writes()
        let binding = Binding(get: { store.show.stageLayouts.last ?? layout },
                              set: { l in writes.count += 1; store.editShow { $0.stageLayouts[$0.stageLayouts.count - 1] = l } })
        // The inspector, the line beside it and the margins leave a canvas 960 wide: half size.
        let margin = 18.0, size = CGSize(width: 960 + 2 * margin + 311, height: 720), scale = 0.5
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 60, y: 60), size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = Host(rootView: StageLayoutEditor(layout: binding).frame(width: size.width, height: size.height, alignment: .topLeading))
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        try? await Task.sleep(nanoseconds: 500_000_000)

        func send(_ type: NSEvent.EventType, _ x: Double, _ y: Double) async {
            let at = NSPoint(x: margin + x * scale, y: size.height - margin - y * scale)
            if let e = NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1) { NSApp.postEvent(e, atStart: false) }
            try? await Task.sleep(nanoseconds: 8_000_000)     // the editor draws between two mouse moves
        }
        /// Presses at a point of the canvas, moves by an amount in small steps and lets go.
        func drag(from p: CGPoint, by d: CGSize) async {
            await send(.leftMouseDown, p.x, p.y)
            for i in 1...40 { await send(.leftMouseDragged, p.x + d.width * Double(i) / 40, p.y + d.height * Double(i) / 40) }
            await send(.leftMouseUp, p.x + d.width, p.y + d.height)
            try? await Task.sleep(nanoseconds: 200_000_000)
        }

        takeFirstMouse(window.contentView?.hitTest(NSPoint(x: margin + 400 * scale, y: size.height - margin - 250 * scale)))
        await drag(from: CGPoint(x: 400, y: 250), by: CGSize(width: 430, height: 230))
        check("stageDrag.followsMouse", box() == Box(x: 530, y: 330, w: 600, h: 300))
        check("stageDrag.oneChange", writes.count == 1)

        writes.count = 0
        let b = box()
        await drag(from: CGPoint(x: b.x + b.w, y: b.y + b.h), by: CGSize(width: 200, height: 150))
        check("stageDrag.cornerSizes", box() == Box(x: b.x, y: b.y, w: b.w + 200, h: b.h + 150))
        check("stageDrag.cornerOneChange", writes.count == 1)
    }
}
#endif
