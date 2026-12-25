import AppKit
import Foundation
import Darwin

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

enum ActivityDisplay: Equatable, CaseIterable {
    case working, tool, completed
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

/// The menu bar animation: a 5 × 5 field of dots, each at one of four sizes. A drop spreads its rings while the agent thinks,
/// arrows run to the right while a tool works, a check is dotted in when the turn is done.
struct ActivityDots: Equatable {
    /// Sizes of the 25 dots, row by row from the top: 0 is the resting field, 3 the brightest.
    var levels: [Int]
    /// How long the picture stays, in ticks of the shared clock.
    var hold: Int

    static let side = 5
    private static func field(_ hold: Int, _ level: (Int, Int) -> Int) -> ActivityDots {
        ActivityDots(levels: (0..<side * side).map { max(0, min(3, level($0 % side, $0 / side))) }, hold: hold)
    }
    /// The pictures of a state. Uneven holds give the rhythm: a ring runs and then the field rests for a moment.
    static func frames(_ state: ActivityDisplay) -> [ActivityDots] {
        switch state {
        case .working:
            // Rings by distance from the middle: 0, 1, 1.4, 2, 2.2, 2.8 become 0...3.
            func ring(_ x: Int, _ y: Int) -> Int { [0, 1, 1, 2, 2, 3][[0, 1, 2, 4, 5, 8].firstIndex(of: (x - 2) * (x - 2) + (y - 2) * (y - 2))!] }
            let waves: [[Int]] = [[2, 0, 0, 0], [3, 1, 0, 0], [2, 3, 1, 0], [1, 2, 3, 1], [0, 1, 2, 3], [0, 0, 1, 2], [0, 0, 0, 1]]
            return zip(waves, [2, 2, 2, 2, 2, 2, 4]).map { wave, hold in field(hold) { wave[ring($0, $1)] } }
        case .tool:
            // An arrow crosses the field and leaves a fading trail.
            return (0..<7).map { step in
                field(step == 6 ? 4 : 2) { x, y in
                    let tip = step + 1 - abs(y - 2), behind = tip - x
                    return behind < 0 ? 0 : [3, 2, 1][safe: behind] ?? 0
                }
            }
        case .completed:
            // Dot by dot along the check: 0 at its short end, 4 at the long one.
            let check = [15: 0, 21: 1, 17: 2, 13: 3, 9: 4]
            func drawn(_ count: Int, _ level: Int) -> (Int, Int) -> Int { { x, y in (check[y * side + x] ?? side) < count ? level : 0 } }
            var frames = (1...5).map { field(1, drawn($0, 3)) }
            // It lands with a flash of the whole field, then stands.
            frames.append(field(1) { x, y in drawn(5, 3)(x, y) == 3 ? 3 : 1 })
            frames.append(field(1, drawn(5, 2)))
            frames.append(field(22, drawn(5, 3)))
            frames.append(field(2, drawn(5, 2))); frames.append(field(2, drawn(5, 1)))
            return frames
        }
    }
    /// The picture that tells the state without motion.
    static func still(_ state: ActivityDisplay) -> ActivityDots {
        let frames = frames(state)
        switch state { case .working: return frames[3]; case .tool: return frames[3]; case .completed: return frames[7] }
    }
    static func ticks(_ state: ActivityDisplay) -> Int { frames(state).reduce(0) { $0 + $1.hold } }
    /// Pictures per second: what the menu bar has to redraw.
    static func changesPerSecond(_ state: ActivityDisplay) -> Double { Double(frames(state).count) / (Double(ticks(state)) * MotionClock.tick) }

    /// Fills the dots in a square of `size` points; `up` is true when y grows upwards.
    func draw(in context: CGContext, size: CGFloat, color: CGColor, up: Bool = true) {
        let pitch = size / (CGFloat(Self.side) + 0.25), radii: [CGFloat] = [0.17, 0.27, 0.38, 0.46], alphas: [CGFloat] = [0.32, 0.55, 0.85, 1]
        let origin = (size - pitch * CGFloat(Self.side - 1)) / 2
        for (i, level) in levels.enumerated() {
            let row = i / Self.side, r = radii[level] * pitch
            let center = CGPoint(x: origin + CGFloat(i % Self.side) * pitch, y: origin + CGFloat(up ? Self.side - 1 - row : row) * pitch)
            context.setFillColor(color.copy(alpha: color.alpha * alphas[level]) ?? color)
            context.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
    }
}
private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Shows the dots in the menu bar. The picture changes about five times a second, never at the display rate: an animation played
/// at that rate cost WindowServer about 10 points of CPU while any session worked (MacBook Air M3, 2026-12-20). A step swaps the
/// contents of the layer; draw() in a status item cost the app 6 % CPU at the same pace, the swap 0.2 % (2026-12-25).
final class ActivityIcon: NSView {
    private(set) var state: ActivityDisplay?
    private(set) var dots: ActivityDots?
    private var reduced = false
    private var index = 0
    var clock = MotionClock.shared
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Starts the state's animation. The same state again changes nothing: a limits refresh must not restart the loop.
    func show(_ next: ActivityDisplay?, reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        isHidden = next == nil
        guard next != state || reduceMotion != reduced else { return }
        state = next; reduced = reduceMotion; index = 0
        clock.stop(self)
        guard let state = next else { dots = nil; return }
        let frames = ActivityDots.frames(state)
        set(reduceMotion ? ActivityDots.still(state) : frames[0])
        guard !reduceMotion else { return }
        // Loops change on even ticks, like the mascots.
        clock.start(self, after: frames[0].hold, even: state != .completed) { [weak self] in
            guard let self = self else { return nil }
            self.index += 1
            if state == .completed && self.index >= frames.count { return nil }
            let frame = frames[self.index % frames.count]
            self.set(frame)
            return frame.hold
        }
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Only `render` puts pictures here; AppKit must not ask for them again.
        layerContentsRedrawPolicy = .never
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    private func set(_ next: ActivityDots) { dots = next; render() }
    /// Pictures for the current colour and scale, by the sizes of the dots.
    private var pictures: [[Int]: CGImage] = [:]
    private func render() {
        guard let dots = dots, let layer = layer else { return }
        let scale = window?.backingScaleFactor ?? 2
        let picture = pictures[dots.levels] ?? {
            // labelColor follows the menu bar like the provider marks and bars: dark on a light bar, light on a dark one.
            var color = NSColor.white.cgColor
            effectiveAppearance.performAsCurrentDrawingAppearance { color = NSColor.labelColor.cgColor }
            let pixels = Int((min(bounds.width, bounds.height) * scale).rounded())
            guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            dots.draw(in: context, size: CGFloat(pixels), color: color)
            let image = context.makeImage()
            pictures[dots.levels] = image
            return image
        }()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contentsGravity = .resizeAspect
        layer.contents = picture
        CATransaction.commit()
    }
    private func recolor() { pictures = [:]; render() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); recolor() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); recolor() }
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
