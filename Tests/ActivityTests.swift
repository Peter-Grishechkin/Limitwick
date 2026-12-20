import Foundation
import Darwin
import Lottie

@main struct ActivityTests {
    static func main() throws {
        for name in ["loading", "edit", "terminal", "alertTriangle", "checkmark"] {
            let path = "Resources/useAnimations/\(name).json"
            precondition(LottieAnimation.filepath(path) != nil, "Could not load \(path)")
        }
        let idle = ActivityBarLayout(codex: true, claude: true, codexActive: false, claudeActive: false)
        let one = ActivityBarLayout(codex: true, claude: true, codexActive: false, claudeActive: true)
        let both = ActivityBarLayout(codex: true, claude: true, codexActive: true, claudeActive: true)
        precondition(idle.width == 110 && idle.codexIcon == nil && idle.claudeIcon == nil)
        precondition(one.width == 132 && one.claudeIcon != nil && one.codexIcon == nil)
        precondition(both.width == 154 && both.codexIcon != nil && both.claudeIcon != nil)
        // The menu bar icon steps like the Sessions window, never at the display rate: a whole number of steps per loop,
        // a loop wraps to its first frame, the checkmark ends on its last frame and stops.
        for (state, name) in [(ActivityDisplay.working, "loading"), (.tool, "terminal"), (.completed, "checkmark")] {
            let length = LottieAnimation.filepath("Resources/useAnimations/\(name).json")!.duration
            let step = ActivityIcon.step(state, length: length), steps = (length / step).rounded()
            precondition(step >= SessionLook.fastTick * 0.9 && abs(steps * step - length) < 1e-9, "\(name): \(step) s")
            precondition(state == .completed || step >= SessionLook.waitTick * 0.9, "\(name) steps no faster than the Sessions window")
            let once = state == .completed, last = Int(steps)
            if once {
                precondition(ActivityIcon.time(at: last, step: step, length: length, once: true) == length)
                precondition(ActivityIcon.time(at: last + 1, step: step, length: length, once: true) == nil)
            } else {
                precondition(abs(ActivityIcon.time(at: last, step: step, length: length, once: false)!) < 1e-9 || abs(ActivityIcon.time(at: last, step: step, length: length, once: false)! - length) < 1e-9)
                precondition(abs(ActivityIcon.time(at: last + 1, step: step, length: length, once: false)! - step) < 1e-9)
            }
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
