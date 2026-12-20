import AppKit
import Foundation
import Darwin
import Lottie

struct ActivityEvent: Decodable {
    let event: String
    let session: String
    let turn: String
    let tool: String?
    let time: TimeInterval
    let home: String
    let name: String?
    let app: String?
    /// Kind of tool on PreToolUse; hook copies from before 2026-11-11 do not send it.
    let category: String?
}

enum ActivityDisplay: Equatable {
    case working, tool, completed
    var icon: String {
        switch self { case .working: return "loading"; case .tool: return "terminal"; case .completed: return "checkmark" }
    }
    var label: String {
        switch self { case .working: return "Codex working"; case .tool: return "Codex using a tool"; case .completed: return "Codex finished" }
    }
}

/// Listener folders that copies of Limitwick left when they crashed or were killed. macOS may have given the process ID in the
/// name to another program, and then hooks keep writing events there that nobody reads, so a live process alone does not keep
/// a folder: it must be Limitwick. The folder of another running copy (a release and a development build) stays.
func removeStaleListeners(in base: URL, running: (Int32) -> Bool = { runsLimitwick($0) }) {
    for folder in (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? [] {
        let name = folder.lastPathComponent
        guard name.hasPrefix("listener-"), let pid = Int32(name.dropFirst("listener-".count)), pid > 0, pid != getpid(), !running(pid) else { continue }
        try? FileManager.default.removeItem(at: folder)
    }
}
/// Both builds run an executable with the same name. A live process whose path cannot be read counts as Limitwick, so its folder stays.
func runsLimitwick(_ pid: Int32, executable: String = "Limitwick") -> Bool {
    var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
    guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return kill(pid, 0) == 0 || errno == EPERM }
    return (String(cString: path) as NSString).lastPathComponent == executable
}

final class ActivityMonitor {
    private struct Turn {
        var state: ActivityDisplay
        var tools: Set<String>
        var timestamp: TimeInterval
        var lockPath: String
    }
    private var turns: [String: Turn] = [:]
    private var completedUntil: TimeInterval = 0
    private var timer: Timer?
    private let directory: URL
    var onChange: ((ActivityDisplay?) -> Void)?
    /// Every accepted event, for the Sessions window. Turns whose writer exited arrive as "Ended".
    var onEvent: ((SessionEvent) -> Void)?
    private var shown: ActivityDisplay?
    private(set) var lastEvent: TimeInterval?
    static var codexHome: URL { ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex") }

    init(base: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/Limitwick/Activity", isDirectory: true)) {
        directory = base.appendingPathComponent("listener-\(getpid())", isDirectory: true)
    }
    func start() {
        guard timer == nil else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            // Off the main thread: the folders may hold thousands of events.
            let base = directory.deletingLastPathComponent()
            DispatchQueue.global(qos: .utility).async { removeStaleListeners(in: base) }
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
        } catch { return }
    }
    func stop() {
        timer?.invalidate(); timer = nil
        turns.removeAll(); completedUntil = 0; shown = nil
        try? FileManager.default.removeItem(at: directory)
    }
    // Matches the marker that activity-setup.py uses to find its own handlers.
    static func hooksInstalled(home: URL = codexHome) -> Bool {
        guard let text = try? String(contentsOf: home.appendingPathComponent("hooks.json"), encoding: .utf8) else { return false }
        return text.contains("/useAnimations/activity-hook.py")
    }
    private func writerIsAlive(_ path: String) -> Bool {
        let fd = open(path, O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { flock(fd, LOCK_UN); return false }
        return errno == EWOULDBLOCK || errno == EAGAIN
    }
    func poll(now: TimeInterval = Date().timeIntervalSince1970) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var incoming: [ActivityEvent] = []
        for url in files where url.lastPathComponent.hasPrefix("event-") {
            if let data = try? Data(contentsOf: url), data.count < 4096, let event = try? JSONDecoder().decode(ActivityEvent.self, from: data), abs(event.time - now) < 30 { incoming.append(event) }
            try? FileManager.default.removeItem(at: url)
        }
        if let latest = incoming.map(\.time).max() { lastEvent = max(lastEvent ?? 0, latest) }
        for event in incoming.sorted(by: { $0.time < $1.time }) {
            guard UUID(uuidString: event.session) != nil, UUID(uuidString: event.turn) != nil, event.home.hasPrefix("/"), !event.home.contains("\0") else { continue }
            let key = event.session + ":" + event.turn
            if let old = turns[key], old.timestamp > event.time { continue }
            let lock = (event.home as NSString).appendingPathComponent("thread-writer-locks/\(event.session).lock")
            let forward = SessionEvent(provider: .codex, session: event.session, event: event.event, time: event.time, name: event.name, app: event.app, tool: event.tool, category: event.category)
            switch event.event {
            case "UserPromptSubmit", "PreToolUse", "PostToolUse":
                guard writerIsAlive(lock) else { continue }
                var tools = turns[key]?.tools ?? []
                let tool = event.tool ?? ""
                if event.event == "PreToolUse" { tools.insert(tool) }
                if event.event == "PostToolUse" { tools.remove(tool) }
                turns[key] = Turn(state: tools.isEmpty ? .working : .tool, tools: tools, timestamp: event.time, lockPath: lock)
                completedUntil = 0
                onEvent?(forward)
            case "Stop":
                if turns.removeValue(forKey: key) != nil && turns.isEmpty { completedUntil = now + 3 }
                onEvent?(forward)
            case "Interrupt": turns.removeValue(forKey: key); completedUntil = 0; onEvent?(forward)
            default: break
            }
        }
        for (key, turn) in turns where !writerIsAlive(turn.lockPath) {
            turns.removeValue(forKey: key)
            if let session = key.split(separator: ":").first { onEvent?(SessionEvent(provider: .codex, session: String(session), event: "Ended", time: now)) }
        }
        let next: ActivityDisplay? = turns.values.contains(where: { $0.state == .tool }) ? .tool : (!turns.isEmpty ? .working : (now < completedUntil ? .completed : nil))
        if next != shown { shown = next; onChange?(next) }
    }
}

struct ActivityBarLayout {
    let width: CGFloat
    let codexIcon: CGFloat?
    let claudeIcon: CGFloat?
    let codexMark: CGFloat?
    let claudeMark: CGFloat?
    let codexBars: CGFloat?
    let claudeBars: CGFloat?
    init(codex: Bool, claude: Bool, codexActive: Bool, claudeActive: Bool) {
        let dual = codex && claude
        var x: CGFloat = 0
        var ci: CGFloat?, ai: CGFloat?, cm: CGFloat?, am: CGFloat?, cb: CGFloat?, ab: CGFloat?
        if codex {
            if codexActive { ci = x + 1; x += 22 }
            if dual { cm = x + 1; x += 21 }
            cb = x + 1; x += 34
        }
        if claude {
            if claudeActive { ai = x + 1; x += 22 }
            if dual { am = x + 1; x += 21 }
            ab = x + 1; x += 34
        }
        width = x; codexIcon = ci; claudeIcon = ai; codexMark = cm; claudeMark = am; codexBars = cb; claudeBars = ab
    }
}

final class ActivityIcon: LottieAnimationView {
    private var stepper: Timer?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func show(_ state: ActivityDisplay?) {
        stop(); stepper?.invalidate(); stepper = nil
        guard let state = state else { isHidden = true; return }
        animation = LottieAnimation.named(state.icon, bundle: .main, subdirectory: "useAnimations")
        guard let length = animation?.duration, length > 0 else { isHidden = true; return }
        isHidden = false
        recolor()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { currentProgress = state == .completed ? 1 : 0.5; return }
        // Steps like the Sessions window instead of play(): a playing Lottie redraws the menu bar at the display rate, and that cost
        // WindowServer about 10 points of CPU for as long as any session worked (MacBook Air M3, measured 2026-12-20).
        let step = Self.step(state, length: length), once = state == .completed
        var index = 0
        currentTime = 0
        let timer = Timer(timeInterval: step, repeats: true) { [weak self] timer in
            index += 1
            guard let self, let time = Self.time(at: index, step: step, length: length, once: once) else { timer.invalidate(); return }
            self.currentTime = time
        }
        // Common modes: the icon keeps stepping while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        stepper = timer
    }
    /// The Sessions window's steps: 0.16 s for work and tools, 0.08 s for the short checkmark. Rounded so that a whole number
    /// of steps fills one loop and every loop shows the same frames.
    static func step(_ state: ActivityDisplay, length: TimeInterval) -> TimeInterval {
        let target = state == .completed ? SessionLook.fastTick : SessionLook.waitTick
        return length / max(1, (length / target).rounded())
    }
    /// Where step `index` shows the animation: a loop wraps around, the checkmark ends on its last frame and then stops (nil).
    static func time(at index: Int, step: TimeInterval, length: TimeInterval, once: Bool) -> TimeInterval? {
        let time = Double(index) * step
        guard once else { return time.truncatingRemainder(dividingBy: length) }
        return time < length + step / 2 ? min(time, length) : nil
    }
    private func recolor() {
        // Follows the menu bar like the provider marks and bars: dark on a light bar, light on a dark one.
        var color = NSColor.white
        effectiveAppearance.performAsCurrentDrawingAppearance { color = NSColor.labelColor.usingColorSpace(.deviceRGB) ?? .white }
        let provider = ColorValueProvider(LottieColor(r: Double(color.redComponent), g: Double(color.greenComponent), b: Double(color.blueComponent), a: Double(color.alphaComponent)))
        setValueProvider(provider, keypath: AnimationKeypath(keypath: "**.Color"))
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); recolor() }
}

// Claude hooks identify a session, rather than a Codex turn or writer lock.
final class ClaudeActivityMonitor {
    private struct Session { var tools: Set<String>; var timestamp: TimeInterval }
    private var sessions: [String: Session] = [:]
    private var completedUntil: TimeInterval = 0
    private var shown: ActivityDisplay?
    private var timer: Timer?
    private let directory: URL
    var onChange: ((ActivityDisplay?) -> Void)?
    /// Every accepted event, including permission prompts, for the Sessions window.
    var onEvent: ((SessionEvent) -> Void)?
    private(set) var lastEvent: TimeInterval?
    init(base: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/Limitwick/ClaudeActivity", isDirectory: true)) {
        directory = base.appendingPathComponent("listener-\(getpid())", isDirectory: true)
    }
    func start() {
        guard timer == nil else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            // Off the main thread: the folders may hold thousands of events.
            let base = directory.deletingLastPathComponent()
            DispatchQueue.global(qos: .utility).async { removeStaleListeners(in: base) }
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
        } catch { return }
    }
    func stop() {
        timer?.invalidate(); timer = nil; sessions.removeAll(); completedUntil = 0; shown = nil
        try? FileManager.default.removeItem(at: directory)
    }
    // Matches the marker that claude-activity-setup.py uses to find its own handlers.
    static func hooksInstalled(config: URL = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")) -> Bool {
        guard let text = try? String(contentsOf: config.appendingPathComponent("settings.json"), encoding: .utf8) else { return false }
        return text.contains("/useAnimations/claude-activity-hook.py")
    }
    func poll(now: TimeInterval = Date().timeIntervalSince1970) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        struct Event: Decodable {
            let event: String; let session: String; let tool: String; let time: TimeInterval
            let name: String?; let app: String?; let entry: String?; let pid: Int32?; let host: String?
            /// Kind of tool on PreToolUse; hook copies from before 2026-11-11 do not send it.
            let category: String?
            /// Subagent the event comes from, and on Stop the subagents that still run; hook copies from before 2026-11-30 send neither.
            let agent: String?; let agents: [String]?
        }
        var events: [Event] = []
        for url in files where url.lastPathComponent.hasPrefix("event-") {
            if let data = try? Data(contentsOf: url), data.count < 4096, let event = try? JSONDecoder().decode(Event.self, from: data), abs(event.time - now) < 30, !event.session.isEmpty, event.session.count <= 100 { events.append(event) }
            try? FileManager.default.removeItem(at: url)
        }
        if let latest = events.map(\.time).max() { lastEvent = max(lastEvent ?? 0, latest) }
        for event in events.sorted(by: { $0.time < $1.time }) {
            onEvent?(SessionEvent(provider: .claude, session: event.session, event: event.event, time: event.time,
                                  name: event.name, app: event.app, entry: event.entry, pid: event.pid, host: event.host,
                                  tool: event.tool, category: event.category, agent: event.agent, agents: event.agents))
            if let prior = sessions[event.session], prior.timestamp > event.time { continue }
            switch event.event {
            case "UserPromptSubmit": sessions[event.session] = Session(tools: [], timestamp: event.time); completedUntil = 0
            case "PreToolUse":
                var session = sessions[event.session] ?? Session(tools: [], timestamp: event.time)
                session.tools.insert(event.tool); session.timestamp = event.time; sessions[event.session] = session; completedUntil = 0
            case "PostToolUse", "PostToolUseFailure":
                if var session = sessions[event.session] { session.tools.remove(event.tool); session.timestamp = event.time; sessions[event.session] = session }
            case "Stop":
                if sessions.removeValue(forKey: event.session) != nil && sessions.isEmpty { completedUntil = now + 3 }
            case "SessionEnd", "StopFailure", "Idle": sessions.removeValue(forKey: event.session); completedUntil = 0
            default: break
            }
        }
        sessions = sessions.filter { now - $0.value.timestamp < 1800 }
        let next: ActivityDisplay? = sessions.values.contains(where: { !$0.tools.isEmpty }) ? .tool : (!sessions.isEmpty ? .working : (now < completedUntil ? .completed : nil))
        if next != shown { shown = next; onChange?(next) }
    }
}
