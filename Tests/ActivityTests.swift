import Foundation
import AppKit
import Darwin

@main struct ActivityTests {
    static func main() throws {
        let idle = ActivityBarLayout(codex: true, claude: true, codexActive: false, claudeActive: false)
        let one = ActivityBarLayout(codex: true, claude: true, codexActive: false, claudeActive: true)
        let both = ActivityBarLayout(codex: true, claude: true, codexActive: true, claudeActive: true)
        precondition(idle.width == 110 && idle.codexIcon == nil && idle.claudeIcon == nil)
        precondition(one.width == 132 && one.claudeIcon != nil && one.codexIcon == nil)
        precondition(both.width == 154 && both.codexIcon != nil && both.claudeIcon != nil)
        // The menu bar icon: 5 × 5 dots; no more than six pictures a second on average, never the display rate; every state has its own still.
        for state in ActivityDisplay.allCases {
            let frames = ActivityDots.frames(state)
            precondition(frames.allSatisfy { $0.levels.count == 25 && $0.levels.allSatisfy((0...3).contains) && $0.hold > 0 }, "\(state)")
            precondition(state == .completed || frames.allSatisfy { $0.hold % 2 == 0 }, "\(state): changes together with the mascots")
            precondition(ActivityDots.changesPerSecond(state) <= 6, "\(state): \(ActivityDots.changesPerSecond(state)) pictures a second")
            precondition(zip(frames, frames.dropFirst()).allSatisfy { $0.levels != $1.levels }, "\(state): every picture is a change")
            precondition(ActivityDots.still(state).levels.contains(3), "\(state): the still picture is lit")
        }
        precondition(Set(ActivityDisplay.allCases.map { ActivityDots.still($0).levels }).count == 3)
        precondition(Double(ActivityDots.ticks(.completed)) * MotionClock.tick < 3, "the check is done before the monitor hides it")
        // The clock: one timer for all, due steps run together, nil ends a client, a gone owner is dropped, a clock set back does not freeze it.
        do {
            var time: TimeInterval = 1_000
            let clock = MotionClock(now: { time }), a = NSObject(), b = NSObject()
            var steps: [String] = []
            clock.start(a, after: 2) { steps.append("a"); return 2 }
            clock.start(b, after: 4) { steps.append("b"); return nil }
            time += MotionClock.tick; clock.fire()
            precondition(steps.isEmpty, "nothing is due after one tick")
            time += MotionClock.tick; clock.fire()
            time += 2 * MotionClock.tick; clock.fire()
            precondition(steps.filter { $0 == "a" }.count == 2 && steps.filter { $0 == "b" }.count == 1, "\(steps)")
            time += 2 * MotionClock.tick; clock.fire()
            precondition(steps.filter { $0 == "b" }.count == 1 && !clock.idle, "b ended, a goes on")
            clock.start(b, after: 1, even: true) { steps.append("even \(MotionClock.tick(at: time) % 2)"); return 2 }
            for _ in 0..<5 { time += MotionClock.tick; clock.fire() }
            precondition(steps.contains("even 0") && !steps.contains("even 1") && !steps.contains("even -1"), "\(steps)")
            clock.stop(b); steps.removeAll { $0 != "a" }
            let before = steps.count
            time -= 3600; clock.fire()
            precondition(steps.count == before + 1, "an hour back: the next step comes at once")
            clock.stop(a)
            precondition(clock.idle, "no timer without clients")
            var gone: NSObject? = NSObject()
            clock.start(gone!, after: 1) { steps.append("gone"); return 1 }
            gone = nil
            time += MotionClock.tick; clock.fire()
            precondition(clock.idle && !steps.contains("gone"), "a view that is gone does not step")
        }
        // The icon: the same state again does not restart the loop, the check plays once, Reduce Motion shows one picture.
        do {
            var time: TimeInterval = 2_000
            let icon = ActivityIcon(frame: NSRect(x: 0, y: 0, width: 19, height: 19))
            icon.clock = MotionClock(now: { time })
            func run(_ ticks: Int) { for _ in 0..<ticks { time += MotionClock.tick; icon.clock.fire() } }
            icon.show(.working, reduceMotion: false)
            run(4)
            let shown = icon.dots
            precondition(!icon.isHidden && shown != ActivityDots.frames(.working)[0])
            icon.show(.working, reduceMotion: false)
            precondition(icon.dots == shown, "a limits refresh does not restart the animation")
            icon.show(.completed, reduceMotion: false)
            run(100)
            precondition(icon.dots == ActivityDots.frames(.completed).last && icon.clock.idle, "the check ends and nothing runs")
            icon.show(.completed, reduceMotion: true)
            precondition(icon.dots == ActivityDots.still(.completed) && icon.clock.idle, "turning Reduce Motion on takes effect at once")
            icon.show(nil, reduceMotion: true)
            precondition(icon.isHidden && icon.dots == nil)
            icon.show(.working, reduceMotion: true)
            precondition(icon.dots == ActivityDots.still(.working) && icon.clock.idle)
        }
        let single = ActivityBarLayout(codex: false, claude: true, codexActive: true, claudeActive: false)
        precondition(single.width == 34 && single.codexIcon == nil && single.claudeIcon == nil)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        // Listener folders of dead processes and of other programs go with their events; a running copy's folder stays.
        let ended = Process(); ended.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try ended.run(); ended.waitUntilExit()
        let dead = ended.processIdentifier
        precondition(runsLimitwick(getpid(), executable: "activity-tests") && !runsLimitwick(getpid()) && !runsLimitwick(1) && !runsLimitwick(dead))
        func fill(_ base: URL) throws {
            for name in ["listener-\(dead)", "listener-1", "listener-\(getpid())", "listener-x", "other-\(dead)"] {
                let folder = base.appendingPathComponent(name)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try "{}".write(to: folder.appendingPathComponent("event-1"), atomically: true, encoding: .utf8)
            }
        }
        func left(_ base: URL) -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []) }
        let kept: Set = ["listener-\(getpid())", "listener-x", "other-\(dead)"]
        let stale = root.appendingPathComponent("stale")
        try fill(stale)
        removeStaleListeners(in: stale, running: { $0 == 1 })
        precondition(left(stale) == kept.union(["listener-1"]), "the folder of another running copy stays")
        removeStaleListeners(in: stale)
        precondition(left(stale) == kept, "\(left(stale))")
        removeStaleListeners(in: root.appendingPathComponent("missing"))
        // Both monitors clean their folder when they start, in the background.
        let codexStale = root.appendingPathComponent("stale-codex"), claudeStale = root.appendingPathComponent("stale-claude")
        try fill(codexStale); try fill(claudeStale)
        let codexCleaner = ActivityMonitor(base: codexStale), claudeCleaner = ClaudeActivityMonitor(base: claudeStale)
        codexCleaner.start(); claudeCleaner.start()
        let deadline = Date().addingTimeInterval(5)
        while left(codexStale) != kept || left(claudeStale) != kept, Date() < deadline { usleep(20_000) }
        precondition(left(codexStale) == kept && left(claudeStale) == kept, "\(left(codexStale)) \(left(claudeStale))")
        codexCleaner.stop(); claudeCleaner.stop()
        let base = root.appendingPathComponent("listeners")
        let home = root.appendingPathComponent("home")
        try FileManager.default.createDirectory(at: home.appendingPathComponent("thread-writer-locks"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let monitor = ActivityMonitor(base: base)
        var displayed: ActivityDisplay?
        monitor.onChange = { displayed = $0 }
        var forwarded: [SessionEvent] = []
        monitor.onEvent = { forwarded.append($0) }
        monitor.start()
        defer { monitor.stop() }
        let directory = base.appendingPathComponent("listener-\(getpid())")
        let session1 = UUID().uuidString, session2 = UUID().uuidString
        let turn1 = UUID().uuidString, turn2 = UUID().uuidString
        func lock(_ session: String) -> Int32 {
            let p = home.appendingPathComponent("thread-writer-locks/\(session).lock").path
            let fd = open(p, O_CREAT | O_RDWR, 0o600)
            precondition(fd >= 0 && flock(fd, LOCK_EX | LOCK_NB) == 0)
            return fd
        }
        let fd1 = lock(session1), fd2 = lock(session2)
        defer { close(fd1); close(fd2) }
        let now = Date().timeIntervalSince1970
        var seq = 0
        func send(_ event: String, _ session: String, _ turn: String, tool: String = "") throws {
            seq += 1
            let object: [String: Any] = ["event": event, "session": session, "turn": turn, "tool": tool, "time": now + Double(seq) / 100, "home": home.path]
            try JSONSerialization.data(withJSONObject: object).write(to: directory.appendingPathComponent("event-\(seq)"))
            monitor.poll(now: now + Double(seq) / 100)
        }
        try send("UserPromptSubmit", session1, turn1); precondition(displayed == .working)
        try send("PreToolUse", session1, turn1, tool: "a"); precondition(displayed == .tool)
        try send("PreToolUse", session1, turn1, tool: "b"); precondition(displayed == .tool)
        try send("UserPromptSubmit", session2, turn2); precondition(displayed == .tool)
        try send("PostToolUse", session1, turn1, tool: "a"); precondition(displayed == .tool)
        try send("PostToolUse", session1, turn1, tool: "b"); precondition(displayed == .working)
        try send("Stop", session1, turn1); precondition(displayed == .working)
        try send("Stop", session2, turn2); precondition(displayed == .completed)
        monitor.poll(now: now + 4); precondition(displayed == nil)
        try send("UserPromptSubmit", session1, turn1); precondition(displayed == .working)
        monitor.stop(); precondition(!FileManager.default.fileExists(atPath: directory.path))
        displayed = nil
        monitor.start(); monitor.poll(now: now + 4)
        precondition(displayed == nil)
        try send("UserPromptSubmit", session1, turn1); precondition(displayed == .working)
        precondition(forwarded.first?.provider == .codex && forwarded.first?.event == "UserPromptSubmit" && forwarded.first?.session == session1)
        precondition(forwarded.contains { $0.event == "PreToolUse" && $0.tool == "a" && $0.category == nil }, "Codex forwards the call ID; an older hook copy sends no kind")
        seq += 1
        let codexKind: [String: Any] = ["event": "PreToolUse", "session": session1, "turn": turn1, "tool": "c", "time": now + Double(seq) / 100, "home": home.path, "category": "shell"]
        try JSONSerialization.data(withJSONObject: codexKind).write(to: directory.appendingPathComponent("event-\(seq)"))
        monitor.poll(now: now + Double(seq) / 100)
        precondition(forwarded.last?.event == "PreToolUse" && forwarded.last?.tool == "c" && forwarded.last?.category == "shell", "Codex forwards the kind of tool")
        try send("PostToolUse", session1, turn1, tool: "c")
        flock(fd1, LOCK_UN); monitor.poll(now: now + 4.1); precondition(displayed == nil)
        // The Sessions window learns that the writer exited instead of waiting for silence.
        precondition(forwarded.last?.event == "Ended" && forwarded.last?.session == session1)
        precondition(monitor.lastEvent != nil)
        precondition(!ActivityMonitor.hooksInstalled(home: home))
        try #"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/bin/python3 /Applications/Limitwick.app/Contents/Resources/useAnimations/claude-activity-hook.py"}]}]}}"#.write(to: home.appendingPathComponent("hooks.json"), atomically: true, encoding: .utf8)
        precondition(!ActivityMonitor.hooksInstalled(home: home))
        try #"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/bin/python3 /Applications/Limitwick.app/Contents/Resources/useAnimations/activity-hook.py"}]}]}}"#.write(to: home.appendingPathComponent("hooks.json"), atomically: true, encoding: .utf8)
        precondition(ActivityMonitor.hooksInstalled(home: home))
        let claudeBase = root.appendingPathComponent("claude")
        let claude = ClaudeActivityMonitor(base: claudeBase)
        var claudeShown: ActivityDisplay?
        claude.onChange = { claudeShown = $0 }; claude.start(); defer { claude.stop() }
        let claudeDir = claudeBase.appendingPathComponent("listener-\(getpid())")
        func claudeSend(_ event: String, _ session: String, _ tool: String = "") throws {
            seq += 1
            let time = now + Double(seq) / 100
            let payload: [String: Any] = ["event": event, "session": session, "tool": tool, "time": time]
            try JSONSerialization.data(withJSONObject: payload).write(to: claudeDir.appendingPathComponent("event-\(seq)"))
            claude.poll(now: time)
        }
        try claudeSend("UserPromptSubmit", "one"); precondition(claudeShown == .working)
        try claudeSend("PreToolUse", "one", "a"); try claudeSend("PreToolUse", "one", "b"); precondition(claudeShown == .tool)
        try claudeSend("PostToolUseFailure", "one", "a"); precondition(claudeShown == .tool)
        try claudeSend("PostToolUse", "one", "b"); precondition(claudeShown == .working)
        try claudeSend("UserPromptSubmit", "two"); try claudeSend("Stop", "one"); precondition(claudeShown == .working)
        try claudeSend("SessionEnd", "two"); precondition(claudeShown == nil)
        try claudeSend("UserPromptSubmit", "one"); try claudeSend("Stop", "one"); precondition(claudeShown == .completed)
        claude.poll(now: now + 5); precondition(claudeShown == nil)
        try claudeSend("UserPromptSubmit", "one"); try claudeSend("Idle", "one"); precondition(claudeShown == nil)
        try claudeSend("UserPromptSubmit", "one"); claude.poll(now: now + 1801); precondition(claudeShown == nil)
        var claudeForwarded: [SessionEvent] = []
        claude.onEvent = { claudeForwarded.append($0) }
        seq += 1
        let details: [String: Any] = ["event": "Permission", "session": "one", "tool": "", "time": now + Double(seq) / 100,
                                      "name": "Limitwick", "app": "com.anthropic.claudefordesktop", "entry": "claude-desktop", "pid": 1456]
        try JSONSerialization.data(withJSONObject: details).write(to: claudeDir.appendingPathComponent("event-\(seq)"))
        claude.poll(now: now + Double(seq) / 100)
        let permission = claudeForwarded.last
        precondition(permission?.provider == .claude && permission?.event == "Permission" && permission?.name == "Limitwick")
        precondition(permission?.pid == 1456 && permission?.entry == "claude-desktop" && claudeShown == nil, "the menu bar indicator ignores permission prompts")
        // The kind of tool reaches the Sessions window with the call ID; an older hook copy without it still decodes.
        try claudeSend("PreToolUse", "one", "toolu_1")
        precondition(claudeForwarded.last?.tool == "toolu_1" && claudeForwarded.last?.category == nil)
        seq += 1
        let kind: [String: Any] = ["event": "PreToolUse", "session": "one", "tool": "toolu_2", "time": now + Double(seq) / 100, "category": "shell"]
        try JSONSerialization.data(withJSONObject: kind).write(to: claudeDir.appendingPathComponent("event-\(seq)"))
        claude.poll(now: now + Double(seq) / 100)
        precondition(claudeForwarded.last?.tool == "toolu_2" && claudeForwarded.last?.category == "shell")
        precondition(claudeForwarded.last?.agent == nil && claudeForwarded.last?.agents == nil)
        // Subagents reach the Sessions window; their start and end do not touch the menu bar indicator.
        try claudeSend("Stop", "one"); claude.poll(now: now + 10); precondition(claudeShown == nil)
        for (event, extra) in [("SubagentStart", ["agent": "a1"]), ("SubagentStop", ["agent": "a1"]), ("Stop", ["agents": ["a2"]])] as [(String, [String: Any])] {
            seq += 1
            let payload: [String: Any] = ["event": event, "session": "one", "tool": "", "time": now + 10 + Double(seq) / 100]
            try JSONSerialization.data(withJSONObject: payload.merging(extra) { $1 }).write(to: claudeDir.appendingPathComponent("event-\(seq)"))
            claude.poll(now: now + 10 + Double(seq) / 100)
            precondition(claudeForwarded.last?.event == event && claudeShown == nil, event)
            precondition(claudeForwarded.last?.agent == extra["agent"] as? String && claudeForwarded.last?.agents == extra["agents"] as? [String], event)
        }
        let config = root.appendingPathComponent("claude-config"); try FileManager.default.createDirectory(at: config, withIntermediateDirectories: true)
        precondition(!ClaudeActivityMonitor.hooksInstalled(config: config))
        try #"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"/usr/bin/python3 /Applications/CodexBar.app/Contents/Resources/useAnimations/claude-activity-hook.py"}]}]}}"#.write(to: config.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        precondition(ClaudeActivityMonitor.hooksInstalled(config: config))
        precondition(claude.lastEvent != nil)
        print("Activity tests passed")
    }
}
