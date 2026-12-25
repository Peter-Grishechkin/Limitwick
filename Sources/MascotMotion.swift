import Foundation

// How the mascots move. An animation is data: poses with the time each one holds, drawn like key frames on paper.
// Life comes from uneven holds (a windup, a quick move, a settle), not from a high frame rate, so a window changes a few
// small pictures a second and stands still in between. Loops change only on every second tick, whatever their phase, so a window
// full of working mascots is redrawn as often as one of them; scenes played once may use every tick.

/// What a mascot is doing.
enum MascotAct: Hashable {
    /// Working without a tool: it thinks.
    case think
    /// A tool runs: each kind has its own little scene.
    case tool(ToolKind)
    /// Waits for you: 0 "feed me!", 1 hungry, 2 starving.
    case ask(Int)
    /// Asleep; z's grow with the age of the tile.
    case sleep(Int)
    /// The session went silent: asleep with a question mark.
    case lost
    /// Lies knocked out after a failed turn.
    case down
    // Played once.
    case arrive, cheer, faint, startle, stop

    var once: Bool {
        switch self { case .arrive, .cheer, .faint, .startle, .stop: return true; default: return false }
    }
}

/// One drawing and how long it stays, in ticks.
struct MotionCut<Pose: Hashable>: Equatable { var pose: Pose; var hold: Int }

/// An animation: a loop, or a scene that plays once and stays on its last drawing.
struct MotionClip<Pose: Hashable> {
    var cuts: [MotionCut<Pose>]
    var once = false
    /// The drawing that tells the state on its own, for Reduce Motion.
    var still = 0

    var ticks: Int { cuts.reduce(0) { $0 + $1.hold } }
    var length: TimeInterval { Double(ticks) * MotionClock.tick }
    /// Changes of the picture per second: what the animation costs.
    var changesPerSecond: Double {
        guard cuts.count > 1 else { return 0 }
        let changes = cuts.indices.filter { once ? $0 > 0 && cuts[$0].pose != cuts[$0 - 1].pose : cuts[$0].pose != cuts[($0 + 1) % cuts.count].pose }.count
        return Double(changes) / length
    }
    func pose(at tick: Int) -> Pose { cuts[index(at: tick)].pose }
    func index(at tick: Int) -> Int {
        var left = once ? min(max(0, tick), ticks - 1) : ((tick % ticks) + ticks) % ticks
        for (i, cut) in cuts.enumerated() { if left < cut.hold { return i }; left -= cut.hold }
        return cuts.count - 1
    }
    /// Ticks until the picture changes; nil when it never does again.
    func next(after tick: Int) -> Int? {
        guard cuts.count > 1 else { return nil }
        if once && tick >= ticks - (cuts.last?.hold ?? 0) { return nil }
        var left = once ? max(0, tick) : ((tick % ticks) + ticks) % ticks
        for cut in cuts { if left < cut.hold { return cut.hold - left }; left -= cut.hold }
        return nil
    }
}

/// Collects drawings: `hold` ticks of the pose that `draw` changes from the base.
struct MotionReel<Pose: Hashable> {
    var base: Pose
    var cuts: [MotionCut<Pose>] = []
    init(_ base: Pose) { self.base = base }
    mutating func shot(_ hold: Int, _ draw: (inout Pose) -> Void = { _ in }) {
        var pose = base; draw(&pose)
        if let last = cuts.last, last.pose == pose { cuts[cuts.count - 1].hold += hold } else { cuts.append(MotionCut(pose: pose, hold: hold)) }
    }
}
typealias MascotCut = MotionCut<MascotPose>
typealias MascotClip = MotionClip<MascotPose>

enum MascotMotion {
    private struct Key: Hashable { var act: MascotAct; var provider: SessionProvider }
    private static var made: [Key: MascotClip] = [:]
    static func clip(_ act: MascotAct, _ provider: SessionProvider) -> MascotClip {
        let key = Key(act: act, provider: provider)
        if let clip = made[key] { return clip }
        let clip = make(act, provider)
        made[key] = clip
        return clip
    }
    /// Every animation, for the tests and the contact sheet.
    static let all: [MascotAct] = [.think] + [ToolKind.edit, .shell, .read, .search, .web, .agent, .plan, .mcp, .other].map { .tool($0) }
        + [.ask(0), .ask(1), .ask(2), .arrive, .cheer, .startle, .faint, .stop, .down, .sleep(1), .sleep(2), .sleep(3), .lost]

    typealias Spot = MascotPose.Spot
    private typealias Reel = MotionReel<MascotPose>

    /// A hover of the Codex cloud: it floats up and down on its own slow wave while it does anything else.
    private static func float(_ step: Int, of steps: Int, _ height: Double = 1.0) -> Int {
        Int((height * (1 - cos(Double(step) / Double(steps) * 2 * .pi)) / 2 * 2).rounded())
    }

    private static func make(_ act: MascotAct, _ provider: SessionProvider) -> MascotClip {
        let claude = provider == .claude
        var pose = MascotPose()
        switch act {
        case .think: return think(claude)
        case .tool(let kind): return tool(kind, claude)
        case .ask(let hunger): return ask(hunger, claude)
        case .sleep(let depth):
            pose = asleep(claude)
            let spots = [(38, 13, false), (41, 7, true), (36, 3, false)]
            pose.props = spots.prefix(max(1, depth)).map { .zed(x: $0.0, y: $0.1, big: $0.2) }
            return MascotClip(cuts: [MascotCut(pose: pose, hold: 1)])
        case .lost:
            pose = asleep(claude); pose.props = [.question(x: 37, y: 9)]
            return MascotClip(cuts: [MascotCut(pose: pose, hold: 1)])
        case .down: return MascotClip(cuts: [MascotCut(pose: knockedOut(claude, stars: nil), hold: 1)])
        case .arrive: return arrive(claude)
        case .cheer: return cheer(claude)
        case .faint: return faint(claude)
        case .startle: return startle(claude)
        case .stop: return stop(claude)
        }
    }

    // MARK: Resting poses

    static func asleep(_ claude: Bool) -> MascotPose {
        var p = MascotPose()
        p.legs = .tuck; p.squash = 1; p.eyes = .closed; p.screen = .closed; p.awake = 0; p.hat = -1
        if claude { p.left = Spot(-9, 5); p.right = Spot(9, 5) } else { p.left = Spot(-11, 5); p.right = Spot(11, 5) }
        return p
    }
    static func knockedOut(_ claude: Bool, stars: Int?) -> MascotPose {
        var p = MascotPose()
        p.x = -5; p.fallen = true; p.squash = 1; p.eyes = .crossed; p.screen = .crossed; p.mouth = .tongue
        if !claude { p.left = Spot(-13, 5); p.right = Spot(13, 5) }
        if let turn = stars {
            // Three stars circle over the head.
            p.props = (0..<3).map { i in
                let a = Double(turn) / 8 * 2 * .pi + Double(i) * 2 * .pi / 3
                return .star(x: 20 + Int((cos(a) * 9).rounded()), y: 8 + Int((sin(a) * 2.4).rounded()), big: sin(a) > 0)
            }
        } else { p.awake = 1 }
        return p
    }

    // MARK: At work

    private static func think(_ claude: Bool) -> MascotClip {
        var base = MascotPose(); base.x = -4
        var reel = Reel(base)
        // Twelve beats: the dots of the thought come one by one, a foot taps, the eyes wander from one corner to the other.
        for beat in 0..<12 {
            let dots = beat % 4, late = beat >= 6
            func set(_ p: inout MascotPose, tap: Bool) {
                p.props = [.thought(dots: dots)]
                p.gazeX = late ? -1 : 1; p.gazeY = -1
                if claude {
                    p.lean = late ? -1 : 0
                    p.right = Spot(6, 4); p.left = late ? Spot(-11, 3) : nil
                    p.feet = tap ? [0, 0, 0, 1] : [0, 0, 0, 0]
                } else {
                    p.screen = late ? .dots(dots) : .prompt(cursor: dots % 2 == 0)
                    p.right = Spot(9, 5 - (tap ? 1 : 0))
                    p.lift = float(beat, of: 12)
                }
            }
            if claude && beat == 5 {
                // A blink on the way from one corner to the other.
                reel.shot(2) { p in set(&p, tap: false); p.eyes = .closed; p.gazeX = 0; p.gazeY = 0 }
                reel.shot(2) { p in set(&p, tap: false) }
            } else if claude && beat % 2 == 0 {
                reel.shot(2) { p in set(&p, tap: true) }
                reel.shot(2) { p in set(&p, tap: false) }
            } else {
                reel.shot(4) { p in set(&p, tap: beat % 2 == 0) }
            }
        }
        return MascotClip(cuts: reel.cuts, still: 3)
    }

    private static func tool(_ kind: ToolKind, _ claude: Bool) -> MascotClip {
        var base = MascotPose()
        base.gazeX = 1
        switch kind {
        case .edit:
            // Writes code with a big pencil, line by line; at the end of a line the hand flies back.
            base.x = -9
            var reel = Reel(base)
            let indents = [0, 2, 2, 0, 1, 1]
            for line in 0..<6 {
                let y = 14 + line * 2
                for step in 1...3 {
                    let end = min(8, step * 3), hold = step == 3 ? 4 : 2
                    reel.shot(hold) { p in
                        let x = 35 + max(indents[line], end - 1)
                        p.props = [.page(written: line * 8 + max(0, end - indents[line])), .pencil(x: x, y: y - (step == 2 ? 1 : 0))]
                        p.right = Spot(x - 7 - (25 - 9), y - 7 - (claude ? 20 : 19)); p.gazeY = line > 2 ? 1 : 0
                        if claude { p.lean = step == 2 ? 1 : 0; if line == 3 && step == 1 { p.eyes = .closed } }
                        else { p.screen = .code(line); p.lift = line % 2 }
                    }
                }
            }
            return MascotClip(cuts: reel.cuts, still: 10)
        case .shell:
            // Hammers on a laptop; the characters fly off the keys.
            base.gazeX = 0
            var reel = Reel(base)
            for step in 0..<12 {
                reel.shot(2) { p in
                    let down = step % 2 == 0, burst = step % 6 == 5
                    p.left = Spot(-9, down ? 5 : 2); p.right = Spot(9, down ? 2 : 5)
                    if burst { p.left = Spot(-9, 1); p.right = Spot(9, 1); p.squash = -1; p.hat = 1 } else if step % 6 == 0 { p.left = Spot(-9, 6); p.right = Spot(9, 6); p.squash = 1 }
                    p.props = [.laptop(blink: step % 4 < 2)]
                    for i in 0..<3 {
                        let age = (step + i * 4) % 12
                        // On the left they fade below the count of agents in the tile's corner.
                        if age < (i % 2 == 0 ? 7 : 4) { p.props.append(.glyph(i * 2, x: i % 2 == 0 ? 38 + i + age % 3 : 9 - age % 3, y: 20 - age * 3)) }
                    }
                    if !claude { p.screen = .code(step / 2); p.lift = 4; p.left?.y += 4; p.right?.y += 4 } else if step == 7 { p.eyes = .closed }
                }
            }
            return MascotClip(cuts: reel.cuts, still: 3)
        case .read:
            // Follows three lines with its eyes, then turns the page.
            base.gazeX = 0
            var reel = Reel(base)
            let up = claude ? 0 : 5, l = Spot(-11, 6 + up), r = Spot(11, 6 + up)
            for line in 0..<3 {
                for x in -1...1 {
                    reel.shot(4) { p in
                        p.props = [.book(turn: 0)]; p.left = l; p.right = r; p.gazeX = x; p.gazeY = line == 2 ? 1 : 0
                        if !claude { p.screen = .prompt(cursor: x != 0); p.lift = up; p.gazeY = 0 }
                    }
                }
            }
            for turn in 1...3 {
                reel.shot(turn == 2 ? 4 : 2) { p in
                    p.props = [.book(turn: turn)]; p.left = l; p.right = turn == 1 ? Spot(9, 4 + up) : turn == 2 ? Spot(2, 2 + up) : Spot(-5, 4 + up); p.gazeX = max(-1, 2 - turn); p.lift = up
                    if turn == 2 { p.eyes = .closed; p.screen = .closed }
                }
            }
            reel.shot(4) { p in p.props = [.book(turn: 0)]; p.left = l; p.right = r; p.gazeX = -1; p.lift = up; if claude { p.eyes = .wide } }
            return MascotClip(cuts: reel.cuts, still: 1)
        case .search:
            // Looks through a magnifying glass at one side, then the other, then right at you.
            base.gazeX = 0
            var reel = Reel(base)
            let path: [(Int, Int, Int)] = [(5, -2, 8), (3, 1, 2), (0, 3, 2), (-3, 1, 2), (-5, -2, 8), (-3, 2, 2), (4, 4, 2), (11, 5, 8), (13, 3, 6), (11, 5, 4), (8, 1, 4)]
            for (i, spot) in path.enumerated() {
                reel.shot(spot.2) { p in
                    p.props = [.lens(x: spot.0, y: spot.1)]; p.right = Spot(spot.0 + 9, spot.1 + 9)
                    if i >= 7 { p.gazeX = 1; p.gazeY = 1; p.lean = 1 }
                    if i == 8 && claude { p.eyes = .wide }
                    if !claude { p.screen = i >= 7 ? .prompt(cursor: i % 2 == 0) : .wide; p.lift = i >= 7 ? 1 : 0 }
                }
            }
            return MascotClip(cuts: reel.cuts, still: 0)
        case .web:
            // Spins a globe on a fingertip.
            base.x = -6; base.gazeY = -1
            var reel = Reel(base)
            for step in 0..<12 {
                reel.shot(4) { p in
                    // The 16 columns of the map in 12 pictures.
                    let up = step % 6 == 3 ? 1 : 0
                    p.props = [.globe(x: 38, y: 11 - up, turn: step * 4 / 3)]; p.right = Spot(18, -1 - up)
                    if claude { p.feet = step % 6 == 3 ? [0, 0, 1, 1] : [0, 0, 0, 0]; if step == 8 { p.eyes = .closed }; p.mouth = .smile }
                    else { p.lift = float(step, of: 12); p.right = Spot(14, 3 - up + p.lift); p.screen = .prompt(cursor: step % 4 < 2) }
                }
            }
            return MascotClip(cuts: reel.cuts, still: 0)
        case .agent:
            // Shows a small helper what to do; it hops and nods.
            base.x = -8
            var reel = Reel(base)
            let hops = [0, 0, 3, 4, 2, 0, 0, 0]
            for step in 0..<16 {
                let i = step % 8
                reel.shot([4, 2, 2, 4, 2, 2, 4, 4][i]) { p in
                    p.props = [.buddy(x: 40, lift: hops[i], blink: i == 5)]
                    p.right = i < 2 ? Spot(15, 0) : i < 5 ? Spot(14, -5) : Spot(13, 3)
                    if claude { p.lean = i < 5 ? 1 : 0; p.mouth = i == 1 || i == 7 ? .open : .smile; p.gazeY = i == 3 ? -1 : 0 }
                    else { p.screen = i < 2 || i > 5 ? .dots(i % 4 + 1) : .happy; p.lift = i >= 3 && i <= 5 ? 1 : 0 }
                }
            }
            return MascotClip(cuts: reel.cuts, still: 0)
        case .plan:
            // Ticks off a list on a clipboard, row by row, and is pleased with itself.
            base.x = -9
            var reel = Reel(base)
            for row in 0..<3 {
                let y = 13 + row * 5 - (claude ? 20 : 19)
                reel.shot(6) { p in p.props = [.board(done: row, pop: false)]; p.right = Spot(14, y - 1); p.gazeY = row - 1; if !claude { p.screen = .prompt(cursor: true); p.lift = row % 2 } }
                reel.shot(2) { p in p.props = [.board(done: row, pop: false)]; p.right = Spot(17, y + 1); p.gazeY = row - 1; p.lean = claude ? 1 : 0; if !claude { p.lift = row % 2 } }
                reel.shot(2) { p in p.props = [.board(done: row + 1, pop: true)]; p.right = Spot(19, y - 2); p.gazeY = row - 1; p.lean = claude ? 1 : 0; if !claude { p.screen = .check; p.lift = row % 2 } }
                reel.shot(2) { p in p.props = [.board(done: row + 1, pop: false)]; p.right = Spot(14, y); p.gazeY = row - 1; if !claude { p.screen = .check; p.lift = row % 2 } }
            }
            reel.shot(12) { p in p.props = [.board(done: 3, pop: false)]; p.eyes = .happy; p.mouth = .smile; p.screen = .happy; p.gazeX = 0 }
            return MascotClip(cuts: reel.cuts, still: 7)
        case .mcp:
            // Pushes a plug into a socket until the light turns green.
            base.x = -7
            var reel = Reel(base)
            func plug(_ hold: Int, _ gap: Int, _ extra: [MascotProp] = [], _ draw: @escaping (inout MascotPose) -> Void = { _ in }) {
                reel.shot(hold) { p in
                    p.props = [.plug(gap: gap)] + extra; p.right = Spot(17 - gap, 1)
                    if !claude { p.screen = .prompt(cursor: gap % 2 == 0); p.lift = gap > 3 ? 1 : 0; p.right = Spot(17 - gap, 1 + p.lift) }
                    draw(&p)
                }
            }
            plug(6, 5) { p in p.lean = claude ? -1 : 0 }
            plug(2, 6) { p in p.lean = claude ? -1 : 0; p.squash = claude ? 1 : 0 }
            plug(2, 2) { p in p.lean = 1 }
            plug(2, 0, [.spark(0)]) { p in p.lean = 1; p.eyes = .wide; p.screen = .wide }
            plug(2, 0, [.spark(1)]) { p in p.lean = 1; p.eyes = .wide; p.screen = .wide }
            plug(2, 0, [.spark(2)]) { p in p.eyes = .happy; p.screen = .happy }
            plug(16, 0) { p in p.eyes = .happy; p.mouth = .smile; p.screen = .happy }
            plug(2, 1); plug(2, 3); plug(12, 5) { p in p.gazeY = 1 }
            return MascotClip(cuts: reel.cuts, still: 6)
        case .other:
            // Turns two gears by hand.
            base.x = -9
            var reel = Reel(base)
            let crank = [Spot(16, -3), Spot(18, 0), Spot(16, 3), Spot(13, 0)]
            for step in 0..<12 {
                reel.shot(4) { p in
                    p.props = [.gears(step % 4)]; p.right = crank[step % 4]
                    if claude { p.lean = step % 4 == 1 ? 1 : 0; p.squash = step % 4 == 2 ? 1 : 0; if step == 6 { p.eyes = .closed } }
                    else { p.lift = step % 4 == 0 ? 1 : 0; p.screen = .code(step / 2) }
                }
            }
            return MascotClip(cuts: reel.cuts, still: 0)
        }
    }

    // MARK: Waiting for you

    private static func ask(_ hunger: Int, _ claude: Bool) -> MascotClip {
        var base = MascotPose(); base.eyes = .pleading; base.screen = .pleading
        let low = claude ? 0 : 1
        switch hunger {
        case 0:
            // Hops with an empty bowl in one hand and waves a spoon in the other: over here!
            base.x = 2
            var reel = Reel(base)
            func beg(_ hold: Int, lift: Int, bowl: Int, spoon: Int, tilt: Int, bubble: Int = 2, _ draw: @escaping (inout MascotPose) -> Void = { _ in }) {
                reel.shot(hold) { p in
                    p.lift = lift; p.left = Spot(-13, bowl); p.right = Spot(12, spoon)
                    p.props = [.bowl(x: -17, y: bowl), .spoon(x: 12, y: spoon, tilt: tilt), .alert(y: bubble)]
                    draw(&p)
                }
            }
            for wave in 0..<2 {
                beg(2, lift: 0, bowl: 5, spoon: 3, tilt: 2, bubble: 3) { p in p.squash = 1; p.hat = -1 }
                beg(2, lift: 3 + low, bowl: 0, spoon: -2, tilt: -1, bubble: 1) { p in p.squash = -1 }
                beg(2, lift: 5 + low, bowl: claude ? -4 : -2, spoon: -2, tilt: 1) { p in p.hat = 1; p.mouth = .open }
                beg(2, lift: 2 + low, bowl: -3, spoon: 0, tilt: 2) { p in p.hat = 2; p.mouth = .open }
                beg(2, lift: 0, bowl: 3, spoon: 3, tilt: 2) { p in p.squash = 1; p.hat = -1 }
                if wave == 0 { beg(2, lift: low, bowl: 1, spoon: 2, tilt: 1) }
            }
            beg(10, lift: low, bowl: 1, spoon: 2, tilt: 1)
            beg(2, lift: low, bowl: 1, spoon: 2, tilt: 1) { p in p.eyes = .closed; p.screen = .closed }
            beg(14, lift: low, bowl: 1, spoon: 2, tilt: 1)
            return MascotClip(cuts: reel.cuts, still: 2)
        case 1:
            // The bowl is on the floor now: it bangs the spoon on it, then looks whether that helped.
            base.x = 3; base.mouth = .flat; base.lift = low
            var reel = Reel(base)
            let floor = claude ? 6 : 9, high = claude ? -1 : 1, bowl = MascotProp.bowl(x: -19, y: floor)
            for _ in 0..<5 {
                reel.shot(2) { p in p.left = Spot(-13, high); p.props = [bowl, .spoon(x: -13, y: high, tilt: -2)] }
                reel.shot(2) { p in p.left = Spot(-12, floor - 5); p.lean = -1; p.props = [.bowl(x: -19, y: floor + 1), .ladle(x: -12, y: floor - 5), .clang(x: -19, y: floor - 5)] }
            }
            reel.shot(12) { p in p.left = Spot(-12, 2); p.right = Spot(6, 5); p.props = [bowl, .spoon(x: -12, y: 2, tilt: -1)] }
            reel.shot(2) { p in p.left = Spot(-12, 2); p.right = Spot(6, 5); p.eyes = .closed; p.screen = .closed; p.props = [bowl, .spoon(x: -12, y: 2, tilt: -1)] }
            reel.shot(14) { p in p.left = Spot(-12, 2); p.right = Spot(6, 5); p.props = [bowl, .spoon(x: -12, y: 2, tilt: -1)] }
            return MascotClip(cuts: reel.cuts, still: 1)
        default:
            // Flat on the floor; once in a while the spoon comes up and drops again.
            base.legs = .tuck; base.squash = 2; base.eyes = .half; base.mouth = .tongue; base.screen = .battery(low: true); base.awake = 3; base.x = -4
            base.left = Spot(claude ? -14 : -16, 3)
            var reel = Reel(base)
            func spoon(_ hold: Int, _ y: Int, _ tilt: Int, _ draw: @escaping (inout MascotPose) -> Void = { _ in }) {
                reel.shot(hold) { p in p.right = Spot(claude ? 14 : 17, y); p.props = [.spoon(x: claude ? 14 : 17, y: y, tilt: tilt)]; draw(&p) }
            }
            spoon(18, 3, 5) { p in p.eyes = .closed; p.screen = .battery(low: false) }
            spoon(2, 1, 3); spoon(4, -2, 1) { p in p.squash = 1 }
            spoon(8, -3, 0) { p in p.squash = 1; p.eyes = .pleading; p.mouth = .flat }
            spoon(2, -3, 2) { p in p.squash = 1 }
            spoon(2, 2, 5)
            spoon(12, 3, 5) { p in p.props.append(.sweat(x: 6, y: 12)) }
            return MascotClip(cuts: reel.cuts, still: 3)
        }
    }

    // MARK: Played once

    /// A new session: the hat pops out of the floor, the mascot springs up under it.
    private static func arrive(_ claude: Bool) -> MascotClip {
        var reel = Reel(MascotPose())
        reel.shot(1) { p in p.squash = 5; p.legs = .tuck; p.eyes = .closed; p.screen = .closed; p.hat = -1; p.props = [.puff(x: 12, y: 29, size: 2), .puff(x: 38, y: 29, size: 2)] }
        reel.shot(1) { p in p.squash = -2; p.lift = 3; p.eyes = .closed; p.screen = .closed; p.hat = -1; p.props = [.puff(x: 9, y: 28, size: 3), .puff(x: 41, y: 28, size: 3)] }
        reel.shot(2) { p in p.squash = -1; p.lift = 6; p.hat = 1; p.eyes = .wide; p.screen = .wide; p.left = Spot(-13, -4); p.right = Spot(13, -4); p.props = [.puff(x: 6, y: 28, size: 2), .puff(x: 44, y: 28, size: 2)] }
        reel.shot(1) { p in p.lift = 3; p.hat = 3; p.eyes = .wide; p.screen = .wide; p.left = Spot(-13, -3); p.right = Spot(13, -3) }
        reel.shot(2) { p in p.squash = 2; p.hat = -1; p.eyes = .closed; p.screen = .closed }
        reel.shot(1) { p in p.squash = -1; p.hat = 1; p.eyes = .happy; p.screen = .happy }
        reel.shot(4) { p in p.eyes = .happy; p.mouth = .smile; p.screen = .happy; p.right = Spot(12, -4) }
        return MascotClip(cuts: reel.cuts, once: true, still: 6)
    }

    /// A turn is done: a windup, a jump with confetti, a stamp, a proud look, a yawn, asleep.
    private static func cheer(_ claude: Bool) -> MascotClip {
        var base = MascotPose(); base.eyes = .happy; base.mouth = .smile; base.screen = .happy; base.x = -3
        var reel = Reel(base)
        reel.shot(3) { p in p.squash = 2; p.hat = -1; p.eyes = .closed; p.mouth = .none; p.screen = .closed; p.left = Spot(-12, 4); p.right = Spot(12, 4) }
        reel.shot(1) { p in p.squash = -2; p.lift = 3; p.hat = -1; p.left = Spot(-11, -3); p.right = Spot(11, -3); p.props = [.confetti(0)] }
        reel.shot(1) { p in p.squash = -1; p.lift = 5; p.left = Spot(-12, -7); p.right = Spot(12, -7); p.mouth = .open; p.props = [.confetti(1)] }
        reel.shot(2) { p in p.lift = 6; p.hat = 1; p.left = Spot(-13, -7); p.right = Spot(13, -7); p.mouth = .open; p.props = [.confetti(2)] }
        reel.shot(2) { p in p.lift = 5; p.hat = 2; p.left = Spot(-13, -7); p.right = Spot(13, -7); p.mouth = .open; p.props = [.confetti(3)] }
        reel.shot(1) { p in p.lift = 3; p.squash = -1; p.hat = 3; p.left = Spot(-13, -5); p.right = Spot(13, -5); p.mouth = .open; p.props = [.confetti(4)] }
        reel.shot(2) { p in p.squash = 2; p.hat = -1; p.left = Spot(-13, 2); p.right = Spot(13, 2); p.props = [.confetti(5), .badge(0)] }
        reel.shot(1) { p in p.squash = -1; p.hat = 1; p.props = [.confetti(6), .badge(1)] }
        reel.shot(3) { p in p.right = Spot(10, 3); p.props = [.confetti(7), .badge(2)] }
        reel.shot(3) { p in p.right = Spot(10, 3); p.props = [.confetti(8), .badge(2), .star(x: 47, y: 9, big: false)] }
        reel.shot(3) { p in p.right = Spot(10, 3); p.props = [.confetti(9), .badge(2), .star(x: 47, y: 9, big: true)] }
        reel.shot(3) { p in p.right = Spot(10, 3); p.props = [.confetti(10), .badge(2)] }
        reel.shot(9) { p in p.right = Spot(10, 3); p.props = [.badge(2)] }
        // A yawn, then it sits down and its colour goes.
        reel.shot(2) { p in p.eyes = .half; p.mouth = .none; p.screen = .prompt(cursor: false); p.props = [.badge(2)] }
        reel.shot(5) { p in p.eyes = .closed; p.mouth = .open; p.screen = .closed; p.squash = -1; p.right = Spot(4, 3); p.props = [.badge(2)] }
        reel.shot(2) { p in p.x = -2; p.eyes = .half; p.mouth = .none; p.screen = .closed; p.awake = 3; p.squash = 0 }
        reel.shot(2) { p in p.x = -1; p.eyes = .closed; p.mouth = .none; p.screen = .closed; p.awake = 2; p.squash = 1; p.hat = 1 }
        for level in [1, 0] {
            reel.shot(level == 1 ? 2 : 1) { p in p = asleep(claude); p.awake = level; if level == 0 { p.props = [.zed(x: 38, y: 13, big: false)] } }
        }
        return MascotClip(cuts: reel.cuts, once: true, still: 8)
    }

    /// A turn failed: a jolt, dizzy stars, and over it goes.
    private static func faint(_ claude: Bool) -> MascotClip {
        var base = MascotPose(); base.eyes = .wide; base.screen = .wide; base.x = -5
        var reel = Reel(base)
        for i in 0..<4 {
            reel.shot(1) { p in p.x = -5 + (i % 2 == 0 ? -2 : 2); p.lift = 2; p.hat = 2 + i % 2; p.left = Spot(-13, -4); p.right = Spot(13, -4); p.mouth = .open
                p.props = [.star(x: 8 + i, y: 8, big: i % 2 == 0), .star(x: 36 - i, y: 6, big: i % 2 == 1)] }
        }
        reel.shot(3) { p in p.eyes = .crossed; p.screen = .crossed; p.mouth = .flat; p.lean = 1; p.hat = 1 }
        reel.shot(3) { p in p.eyes = .crossed; p.screen = .crossed; p.mouth = .flat; p.lean = -2; p.hat = 2 }
        reel.shot(1) { p in p.eyes = .crossed; p.screen = .crossed; p.lean = 3; p.squash = -1; p.hat = 5 }
        reel.shot(1) { p in p = knockedOut(claude, stars: 0); p.squash = 3 }
        for turn in 1...6 { reel.shot(2) { p in p = knockedOut(claude, stars: turn); if turn > 4 { p.awake = 7 - turn } } }
        reel.shot(1) { p in p = knockedOut(claude, stars: nil) }
        return MascotClip(cuts: reel.cuts, once: true, still: 9)
    }

    /// A tool failed: it jumps back from it, a drop of sweat, then shakes it off.
    private static func startle(_ claude: Bool) -> MascotClip {
        var base = MascotPose(); base.eyes = .wide; base.screen = .wide; base.x = -4
        var reel = Reel(base)
        reel.shot(1) { p in p.squash = 1; p.x = -3; p.props = [.alert(y: 5)] }
        reel.shot(1) { p in p.lift = 4; p.x = -6; p.squash = -1; p.hat = 1; p.left = Spot(-13, -5); p.right = Spot(12, -5); p.mouth = .open; p.props = [.alert(y: 1), .sweat(x: 7, y: 6)] }
        reel.shot(2) { p in p.lift = 3; p.x = -8; p.hat = 3; p.left = Spot(-13, -5); p.right = Spot(12, -5); p.mouth = .open; p.props = [.alert(y: 2), .sweat(x: 5, y: 5)] }
        reel.shot(2) { p in p.x = -8; p.squash = 2; p.hat = -1; p.props = [.alert(y: 3), .sweat(x: 3, y: 9)] }
        reel.shot(1) { p in p.x = -9; p.eyes = .closed; p.screen = .closed; p.props = [.alert(y: 3)] }
        reel.shot(1) { p in p.x = -7; p.eyes = .closed; p.screen = .closed; p.props = [.alert(y: 3)] }
        reel.shot(1) { p in p.x = -8; p.eyes = .closed; p.screen = .closed; p.props = [.alert(y: 3)] }
        reel.shot(4) { p in p.x = -7; p.eyes = .open; p.screen = .prompt(cursor: true); p.gazeX = 1; p.mouth = .flat; p.props = [.alert(y: 3)] }
        return MascotClip(cuts: reel.cuts, once: true, still: 2)
    }

    /// You interrupted the turn: it stops short, looks left and right, shrugs and lies down.
    private static func stop(_ claude: Bool) -> MascotClip {
        var reel = Reel(MascotPose())
        reel.shot(2) { p in p.lean = 2; p.hat = 1; p.eyes = .wide; p.screen = .wide }
        reel.shot(2) { p in p.lean = -1; p.hat = -1; p.eyes = .wide; p.screen = .wide }
        reel.shot(5) { p in p.gazeX = -1; p.mouth = .flat }
        reel.shot(1) { p in p.eyes = .closed; p.mouth = .flat; p.screen = .prompt(cursor: false) }
        reel.shot(5) { p in p.gazeX = 1; p.mouth = .flat }
        reel.shot(5) { p in p.squash = -1; p.eyes = .closed; p.screen = .prompt(cursor: false); p.mouth = .flat; p.left = Spot(-13, -2); p.right = Spot(13, -2) }
        for level in [3, 2, 1] { reel.shot(2) { p in p.eyes = level == 3 ? .half : .closed; p.screen = .closed; p.awake = level; p.squash = level == 3 ? 0 : 1; p.legs = level == 1 ? .tuck : .stand } }
        reel.shot(1) { p in p = asleep(claude); p.props = [.zed(x: 38, y: 13, big: false)] }
        return MascotClip(cuts: reel.cuts, once: true, still: 4)
    }
}
