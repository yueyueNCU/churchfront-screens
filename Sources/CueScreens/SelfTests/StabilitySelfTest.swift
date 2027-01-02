#if DEBUG
import Foundation

/// Things that closed the app: a stream program that quits, names that repeat, and timers with absurd numbers.
@MainActor
enum StabilitySelfTest {
    static func run(_ check: (String, Bool) -> Void) async {
        repeatedNames(check)
        timers(check)
        await streamProgramQuits(check)
    }

    private static func repeatedNames(_ check: (String, Bool) -> Void) {
        let store = Store.shared, keep = (store.show.screens, store.show.macros, store.show.props)
        defer { store.editShow { $0.screens = keep.0; $0.macros = keep.1; $0.props = keep.2 } }
        guard let layout = store.show.stageLayouts.first?.id else { check("stability.names.layout", false); return }
        let twin = { ScreenConfig(name: "Stage Twin", role: .stage, stageLayoutID: layout) }
        let macro = Macro(name: "Twin macro"), overlay = Prop(name: "Twin overlay")
        store.editShow { $0.screens += [twin(), twin()]; $0.macros += [macro, macro]; $0.props += [overlay, overlay] }
        check("stability.names.stageScreens", (AssistantTools.liveState()["stage_layouts"] as? [String: String])?["Stage Twin"] != nil)
        check("stability.names.catalog", RemoteAPI.catalog()["macroCollections"] != nil)
    }

    private static func timers(_ check: (String, Bool) -> Void) {
        let store = Store.shared, live = Live.shared, keep = store.show.timers
        check("stability.timer.huge", !Live.format(seconds: 1e20).isEmpty && !Live.format(seconds: -1e20).isEmpty)
        check("stability.timer.notANumber", Live.format(seconds: .nan) == "0:00" && Live.format(seconds: .infinity) == "0:00")
        check("stability.timer.usual", Live.format(seconds: 3725) == "1:02:05" && Live.format(seconds: -65.9) == "-1:05"
              && Live.format(seconds: 59.9) == "0:59")
        check("stability.timer.minutes", TimerDef.seconds(minutes: 5) == 300 && TimerDef.seconds(minutes: .infinity) == nil
              && TimerDef.seconds(minutes: .nan) == nil && TimerDef.seconds(minutes: 1e18) == nil)
        let t = TimerDef(name: "Stability timer")
        store.editShow { $0.timers.append(t) }
        defer { live.timers[t.id] = nil; store.editShow { $0.timers = keep } }
        check("stability.timer.addRefused", (try? AssistantTools.liveExtra("timer add inf Stability timer")) == nil && live.timers[t.id] == nil)
        check("stability.timer.addWorks", (try? AssistantTools.liveExtra("timer add 2 Stability timer")) != nil && live.timers[t.id]?.banked == -120)
        var run = Live.TimerRun(); run.banked = 1e20
        live.timers[t.id] = run
        check("stability.timer.liveState", AssistantTools.liveState()["timers"] != nil)
    }

    /// Streaming to a stand-in for ffmpeg that quits at once, as with a wrong key, and to one that takes every frame.
    /// Nothing leaves this Mac.
    private static func streamProgramQuits(_ check: (String, Bool) -> Void) async {
        func wait(upTo s: Double, _ done: () -> Bool) async {
            let end = Date().addingTimeInterval(s)
            while !done(), Date() < end { try? await Task.sleep(nanoseconds: 50_000_000) }
        }
        let b = Broadcast.shared, fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("cuescreens-stream-\(UUID().uuidString)")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let keep = (b.enabled, b.destination, b.customServer)
        defer {
            b.stopStreaming(); unsetenv("CUESCREENS_FFMPEG"); try? fm.removeItem(at: dir)
            b.enabled = keep.0; b.destination = keep.1; b.customServer = keep.2
        }
        func standIn(_ name: String, _ body: String) {
            let u = dir.appendingPathComponent(name)
            try? "#!/bin/sh\n\(body)\n".write(to: u, atomically: true, encoding: .utf8)
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: u.path)
            setenv("CUESCREENS_FFMPEG", u.path, 1)
        }
        b.enabled = false; b.destination = .custom; b.customServer = "rtmp://127.0.0.1:9/none"
        // It closes its input first and quits later, so frames are written to a pipe nobody reads.
        standIn("quits", "exec 0<&-; sleep 1; echo 'no such key' >&2; exit 1")
        check("stability.stream.starts", (try? b.startStreaming(key: "test")) != nil)
        await wait(upTo: 8) { !b.streaming }
        check("stability.stream.stops", !b.streaming)
        check("stability.stream.saysWhy", b.lastError?.contains("no such key") == true)
        let got = dir.appendingPathComponent("got"), frame = 1920 * 1080 * 4
        standIn("takes", "exec wc -c > '\(got.path)'")
        try? b.startStreaming(key: "test")
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        check("stability.stream.keepsRunning", b.streaming)
        b.stopStreaming()
        func bytes() -> Int { Int(((try? String(contentsOf: got, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0 }
        await wait(upTo: 5) { bytes() > 0 }
        check("stability.stream.wholeFrames", bytes() > 0 && bytes() % frame == 0)
    }
}
#endif
