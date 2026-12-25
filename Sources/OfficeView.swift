import SwiftUI
import AppKit

// Office window: a pixel office seen from above, where each session is an employee (Sources/Office.swift decides where).
// One warm dark style, not themed, like the Sessions window. Pixels of the drawing are 2 pt; the signs over people use 1 pt pixels.
// Everything is drawn from pixel images made once and kept in OfficeSprites; the people and their moves are in OfficePeople.swift.

enum OfficeLayout {
    /// Points per pixel of the drawing.
    static let scale: CGFloat = 2
    static let size = CGSize(width: CGFloat(OfficePlan.width) * scale, height: CGFloat(OfficePlan.height) * scale)
}

/// A small pixel canvas with its origin at the top left, for furniture and the room; it becomes a CGImage.
final class PixelCanvas {
    let width: Int, height: Int
    private let context: CGContext
    init(_ width: Int, _ height: Int) {
        self.width = width; self.height = height
        context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height)); context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
    }
    static func color(_ rgb: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
    func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ rgb: UInt32, alpha: CGFloat = 1) {
        context.setFillColor(Self.color(rgb, alpha)); context.fill(CGRect(x: x, y: y, width: w, height: h))
    }
    func dot(_ x: Int, _ y: Int, _ rgb: UInt32) { fill(x, y, 1, 1, rgb) }
    /// Rows of marks, as the mascots are drawn: "." is clear, other marks take their colour from `palette`.
    func rows(_ rows: [String], at x: Int, _ y: Int, _ palette: [Character: UInt32]) {
        for (dy, row) in rows.enumerated() {
            for (dx, mark) in row.enumerated() { if let rgb = palette[mark] { dot(x + dx, y + dy, rgb) } }
        }
    }
    func image() -> CGImage { context.makeImage()! }
}

/// Pixel images by name, made on first use. Main thread only, like the views.
enum OfficeSprites {
    private static var cache: [String: CGImage] = [:]
    static func image(_ key: String, _ size: (Int, Int), _ draw: (PixelCanvas) -> Void) -> CGImage {
        if let image = cache[key] { return image }
        // People in their poses make many keys over a day; start again rather than grow without end.
        if cache.count > 3000 { cache = [:] }
        let canvas = PixelCanvas(size.0, size.1)
        draw(canvas)
        let image = canvas.image()
        cache[key] = image
        return image
    }
    /// A picture made by someone else, kept under its key like the rest.
    static func keep(_ key: String, _ make: () -> CGImage) -> CGImage {
        if let image = cache[key] { return image }
        if cache.count > 3000 { cache = [:] }
        let image = make()
        cache[key] = image
        return image
    }
}

/// The drawing: the room, the furniture, the people and the little signs over them.
enum OfficeArt {
    // MARK: Colours
    static let void: UInt32 = 0x0F1012
    static let orange: UInt32 = 0xF0702E, green: UInt32 = 0x5BD16B, red: UInt32 = 0xEF4F4A

    static let shadow = OfficeSprites.image("shadow", (10, 3)) { c in
        c.fill(2, 0, 6, 3, 0x000000, alpha: 0.32); c.fill(0, 1, 10, 1, 0x000000, alpha: 0.32)
    }

    // MARK: People

    static func person(_ wearer: MascotWearer, _ pose: OfficePose) -> CGImage {
        picture("p|\(wearer.provider.rawValue)|\(wearer.hat)|\(wearer.outfit)|\(pose)") { OfficePeople.draw(wearer, pose) }
    }
    static func helper(hat: Int, facing: OfficeFacing, nod: Bool, blink: Bool, dissolve: Int) -> CGImage {
        picture("helper|\(hat)|\(facing)|\(nod)|\(blink)|\(dissolve)") { OfficePeople.drawHelper(hat: hat, facing: facing, nod: nod, blink: blink, dissolve: dissolve) }
    }
    static func boss(_ pose: OfficePeople.BossPose) -> CGImage { picture("boss|\(pose)") { OfficePeople.drawBoss(pose) } }
    private static func picture(_ key: String, _ draw: () -> PixelGrid) -> CGImage { OfficeSprites.keep(key) { draw().image() } }

    // MARK: Signs, 1 pt pixels

    /// What a bubble over a head can hold: the running tool, "!" of a tool error or of someone waiting, the check of a finished turn.
    enum Sign: Hashable { case tool(ToolKind), alert, check, waiting, starving }
    static func icon(_ sign: Sign) -> ([String], [Character: UInt32]) {
        switch sign {
        case .tool(.edit): return (["......pp.", ".....yyp.", "....yyy..", "...yyy...", "..yyy....", ".wyy.....", ".kw......", "........."], ["p": 0xE86FA0, "y": 0xE0A92E, "w": 0xE8CFA0, "k": 0x2A2630])
        case .tool(.shell): return (["kkkkkkkkk", "kkkkkkkkk", "kgkkkkkkk", "kkgkkkkkk", "kgkkgggkk", "kkkkkkkkk", "kkkkkkkkk"], ["k": 0x1B2130, "g": 0x5BD16B])
        case .tool(.read): return ([".........", "bbbb.bbbb", "bwwwbwwwb", "bwwwbwwwb", "bwwwbwwwb", "bbbbbbbbb", "....b...."], ["b": 0x2E6BB8, "w": 0xFFFFFF])
        case .tool(.search): return (["..kkk....", ".kcckk...", ".kccck...", ".kccck...", "..kkkk...", ".....bb..", "......bb."], ["k": 0x5A606C, "c": 0xA8DCFF, "b": 0x9A5B34])
        case .tool(.web): return (["..bggb...", ".gggbbb..", "bggbbggb.", "bbgbbggb.", "bbbbbgbb.", ".bggbbb..", "..bbbb..."], ["b": 0x3F86D6, "g": 0x58B862])
        case .tool(.agent): return (["..bbbb...", ".bbbbbbb.", ".oooooo..", ".okooko..", ".oooooo..", ".oooooo..", "..o..o..."], ["b": 0x4A97E0, "o": 0xEE7440, "k": 0x2A1410])
        case .tool(.plan): return ([".........", "g.kkkkk..", ".........", "g.kkkk...", ".........", "r.kkkkk..", "........."], ["g": 0x2FA84A, "r": 0xB9B2A2, "k": 0x5A5650])
        case .tool(.mcp): return (["..y..y...", "..y..y...", ".kkkkkk..", ".kkkkkk..", "..kkkk...", "...kk....", "...kk...."], ["y": 0xC79632, "k": 0x4B525F])
        case .tool(.other): return (["...kk....", ".kkkkkk..", ".kk..kk..", "kk....kk.", ".kk..kk..", ".kkkkkk..", "...kk...."], ["k": 0x687082])
        case .check: return ([".......g.", "......gg.", ".g...gg..", ".gg.gg...", "..ggg....", "...g.....", "........."], ["g": 0x2F9E48])
        case .alert, .starving: return (["...rr....", "...rr....", "...rr....", "...rr....", ".........", "...rr....", "...rr...."], ["r": red])
        case .waiting: return (["...oo....", "...oo....", "...oo....", "...oo....", ".........", "...oo....", "...oo...."], ["o": orange])
        }
    }
    /// A paper bubble, 13 × 14, its tail towards the head: at the left for a sign beside the head, in the middle over it.
    static func bubble(_ sign: Sign, tail: Int) -> CGImage {
        OfficeSprites.image("bubble|\(sign)|\(tail)", (13, 14)) { c in
            let edge: UInt32 = sign == .waiting ? orange : sign == .starving || sign == .alert ? red : 0x3A3644
            c.fill(1, 0, 11, 11, edge); c.fill(0, 1, 13, 9, edge); c.fill(1, 1, 11, 9, 0xF8F5EC)
            c.fill(tail, 10, 3, 1, 0xF8F5EC); c.dot(tail, 11, edge); c.dot(tail + 1, 11, 0xF8F5EC); c.dot(tail + 2, 11, edge); c.dot(tail + (tail < 5 ? 0 : 1), 12, edge)
            let (rows, palette) = icon(sign)
            c.rows(rows, at: 2, 2, palette)
        }
    }
    /// A sign without a bubble: light pixels with a dark edge a pixel wide, so it reads on the cream wall and on the furniture alike.
    private static func bare(_ key: String, _ rows: [String]) -> CGImage {
        OfficeSprites.image(key, (rows[0].count + 2, rows.count + 2)) { c in
            for (dy, row) in rows.enumerated() { for (dx, mark) in row.enumerated() where mark == "#" { c.fill(dx, dy, 3, 3, 0x2C1C28) } }
            c.rows(rows, at: 1, 1, ["#": 0xF2EEE4])
        }
    }
    static let question = bare("question", [".####.", "##..##", "....##", "...##.", "..##..", "......", "..##.."])
    static func zed(big: Bool) -> CGImage { bare("zed|\(big)", big ? ["#####", "...#.", "..#..", ".#...", "#####"] : ["###", ".#.", "###"]) }
    /// The light over someone with a result to look at.
    static func light(_ failed: Bool) -> CGImage {
        OfficeSprites.image("light|\(failed)", (6, 6)) { c in
            let rgb = failed ? red : green
            c.fill(1, 0, 4, 6, rgb, alpha: 0.35); c.fill(0, 1, 6, 4, rgb, alpha: 0.35); c.fill(1, 1, 4, 4, rgb); c.dot(1, 1, 0xFFFFFF)
        }
    }
    /// Digits 3 × 5 for "+N".
    static let digits: [Character: [String]] = [
        "0": ["###", "#.#", "#.#", "#.#", "###"], "1": [".#.", "##.", ".#.", ".#.", "###"], "2": ["###", "..#", "###", "#..", "###"],
        "3": ["###", "..#", ".##", "..#", "###"], "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"],
        "6": ["###", "#..", "###", "#.#", "###"], "7": ["###", "..#", ".#.", ".#.", ".#."], "8": ["###", "#.#", "###", "#.#", "###"],
        "9": ["###", "#.#", "###", "..#", "###"], "+": ["...", ".#.", "###", ".#.", "..."],
    ]
    static func label(_ text: String, _ rgb: UInt32) -> CGImage {
        let chars = Array(text)
        return OfficeSprites.image("label|\(text)|\(rgb)", (chars.count * 4 + 1, 7)) { c in
            c.fill(0, 0, chars.count * 4 + 1, 7, 0x15161A, alpha: 0.85)
            for (i, ch) in chars.enumerated() { c.rows(digits[ch] ?? [], at: 1 + i * 4, 1, ["#": rgb]) }
        }
    }
    /// The wall clock with the real time; hands point to the nearest of eight directions.
    static func clock(hour: Int, minute: Int) -> CGImage {
        let h = ((hour % 12) * 60 + minute) * 8 / 720 % 8, m = (minute * 8 + 30) / 60 % 8
        return OfficeSprites.image("clock|\(h)|\(m)", (9, 9)) { c in
            c.fill(2, 0, 5, 9, 0x40201F); c.fill(0, 2, 9, 5, 0x40201F); c.fill(1, 1, 7, 7, 0x40201F)
            c.fill(2, 0, 4, 1, 0xB06A48); c.fill(0, 2, 1, 4, 0xB06A48); c.dot(1, 1, 0xB06A48)
            c.fill(2, 1, 5, 7, 0xFBF7EA); c.fill(1, 2, 7, 5, 0xFBF7EA); c.fill(2, 7, 5, 1, 0xD3CDBF); c.fill(7, 3, 1, 4, 0xD3CDBF)
            let ways = [(0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1)]
            for step in 1...3 { c.dot(4 + ways[m].0 * step, 4 + ways[m].1 * step, 0x2A2630) }
            for step in 1...2 { c.dot(4 + ways[h].0 * step, 4 + ways[h].1 * step, 0xC8403A) }
            c.dot(4, 4, 0x2A2630)
        }
    }
    /// Steam over the coffee machine, a curl that winds upwards in four drawings.
    static func steam(_ frame: Int) -> CGImage {
        OfficeSprites.image("steam|\(frame % 4)", (5, 8)) { c in
            for y in 0..<8 where (y + frame) % 4 != 3 {
                let x = 2 + [0, 1, 0, -1][(y / 2 + frame) % 4]
                c.fill(x, y, 1, 1, 0xE8EBF0, alpha: 0.2 + CGFloat(y) * 0.09); if y > 4 { c.fill(x + 1, y, 1, 1, 0xE8EBF0, alpha: 0.25) }
            }
        }
    }
    static func paper(_ failed: Bool) -> CGImage {
        OfficeSprites.image("paper|\(failed)", (4, 3)) { c in c.fill(0, 0, 4, 2, 0xFBF7EA); c.fill(0, 2, 4, 1, 0xD3CDBF); c.fill(1, 1, 2, 1, failed ? red : green) }
    }
}

// MARK: - A frame of the office

/// One image to draw: in points, with its alpha. The id stays the same from frame to frame, so a layer can follow it.
struct OfficeDraw {
    var id: String
    var image: CGImage
    var rect: CGRect
    var alpha: CGFloat = 1
}

/// A person you can point at and click: where it is on screen. Texts are made only when asked, not every frame.
struct OfficeFigure {
    var id: String
    var session: Session
    var place: OfficePlace
    var walking: Bool
    /// The middle of the figure, in points.
    var center: CGPoint
    var helper: Bool
    var size: CGSize { helper ? CGSize(width: 18, height: 16) : CGSize(width: 28, height: 30) }
    var hitRect: CGRect { CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height) }
}

struct OfficeFrame {
    var draws: [OfficeDraw] = []
    var figures: [OfficeFigure] = []
}

/// What the office looks like at time `t`: one list of images for the window's layers and for still pictures.
struct OfficeScene {
    var sessions: [Session] = []
    /// Sessions no longer shown whose employee is still walking out.
    var departing: [Session] = []
    var walkers: [OfficeDirector.Walker] = []
    var desks: [String: Int] = [:]
    var tray: [Bool] = []
    var moments: [String: SessionMoment] = [:]
    var running: [String: SessionTool] = [:]
    var agents: [String: Int] = [:]

    private struct Item { var base: Double; var x: Double; var draws: [OfficeDraw] }

    /// What one person does at tick `tick`: the pose, its place in the animation and the ticks until it changes.
    private struct Act { var look: SessionLook; var pose: OfficePose; var index: Int; var next: Int? }
    private func act(_ session: Session, seated: Bool, now: TimeInterval, motion: Bool) -> Act {
        let look = SessionLook.of(session, moment: moments[session.key], tool: running[session.key], now: now, motion: motion)
        let clip = OfficePeople.clip(look.act, seated: seated, session.provider)
        guard let tick = look.tick else { return Act(look: look, pose: clip.cuts[clip.still].pose, index: clip.still, next: nil) }
        let turn = look.until.map { max(1, Int((($0 - now) / MotionClock.tick).rounded(.up))) }
        return Act(look: look, pose: clip.pose(at: tick), index: clip.index(at: tick), next: [clip.next(after: tick), turn].compactMap { $0 }.min())
    }
    private struct HelperPose: Hashable { var nod = false; var blink = false }
    /// Helpers listen: they nod and blink, each from its own place in the loop.
    private static let helperClip = MotionClip<HelperPose>(cuts: [MotionCut(pose: HelperPose(), hold: 10), MotionCut(pose: HelperPose(nod: true), hold: 4), MotionCut(pose: HelperPose(), hold: 2),
        MotionCut(pose: HelperPose(nod: true), hold: 4), MotionCut(pose: HelperPose(), hold: 8), MotionCut(pose: HelperPose(blink: true), hold: 2), MotionCut(pose: HelperPose(), hold: 18)])
    private static func helperTick(_ walker: OfficeDirector.Walker, _ tick: Int) -> Int { tick + SessionStore.hat(for: walker.key, count: 24) * 2 }
    private static let steamHold = 4
    /// Someone is at work, so the room is alive; with everyone asleep nothing in it moves.
    private var awake: Bool { sessions.contains { $0.state != .idle } }
    private func bossHasVisitors(_ t: TimeInterval) -> Bool {
        walkers.contains { if case .boss = $0.place { return !$0.walking(at: t) }; return false }
    }

    /// Ticks until the picture of the room changes; nil when nothing in it moves.
    func next(at now: TimeInterval) -> Int? {
        let tick = MotionClock.tick(at: now), t = Double(tick) * MotionClock.tick
        if walkers.contains(where: { $0.walking(at: t) || $0.vanishing != nil }) { return 1 }
        let byKey = Dictionary(sessions.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var changes: [Int?] = walkers.map { walker in
            if walker.isHelper { return Self.helperClip.next(after: Self.helperTick(walker, tick)) }
            return byKey[walker.session].flatMap { act($0, seated: OfficePlan.spot(walker.place).seated, now: now, motion: true).next }
        }
        if bossHasVisitors(t) { changes.append(OfficePeople.bossListens.next(after: tick)) }
        if awake { changes.append(Self.steamHold - tick % Self.steamHold) }
        return changes.compactMap { $0 }.min()
    }

    func frame(at now: TimeInterval, motion: Bool) -> OfficeFrame {
        // Walkers move on the ticks of the shared clock, a whole number of drawing pixels at a time.
        let tick = MotionClock.tick(at: now), t = motion ? Double(tick) * MotionClock.tick : now
        let s = OfficeLayout.scale
        func rect(_ x: Double, _ y: Double, _ image: CGImage, pixel: CGFloat = OfficeLayout.scale) -> CGRect {
            CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
        }
        var byKey = Dictionary(departing.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for session in sessions { byKey[session.key] = session }
        var items: [Item] = []
        var signs: [OfficeDraw] = []
        var figures: [OfficeFigure] = []
        var glow: [Int: Int] = [:]
        func add(_ base: Double, _ x: Double, _ draws: [OfficeDraw]) { items.append(Item(base: base, x: x, draws: draws)) }

        // People.
        for walker in walkers {
            guard let session = byKey[walker.session] else { continue }
            let key = walker.key, walking = walker.walking(at: t), spot = OfficePlan.spot(walker.place)
            let wearer = MascotWearer(session), facing = walking ? (walker.trip?.facing(at: t) ?? .down) : spot.facing
            let seated = !walking && spot.seated, exact = walker.position(at: t)
            let point = walking ? OfficePoint(exact.x.rounded(), exact.y.rounded()) : exact
            let step = Int((walker.trip?.walked(at: t) ?? 0) / (OfficeTrip.speed * MotionClock.tick * 2)) % 4
            if walker.isHelper {
                let dissolve = walker.vanishing.map { max(1, min(5, Int((t - $0) / (OfficeDirector.vanishTime / 5)) + 1)) } ?? 0
                let pose = motion && !walking ? Self.helperClip.pose(at: Self.helperTick(walker, tick)) : HelperPose(nod: walking && step % 2 == 1)
                let image = OfficeArt.helper(hat: wearer.hat, facing: facing, nod: pose.nod, blink: pose.blink, dissolve: dissolve)
                // Behind the table helpers sit up so their eyes clear it; in front of it their heads clear the chair backs.
                let lift = seated ? (facing == .down ? 3.0 : 4) : 0
                var draws: [OfficeDraw] = []
                if !seated { draws.append(OfficeDraw(id: "shadow:" + key, image: OfficeArt.shadow, rect: rect(point.x - 5, point.y - 1, OfficeArt.shadow), alpha: 0.7)) }
                draws.append(OfficeDraw(id: "w:" + key, image: image, rect: rect(point.x - 5, point.y - 10 - lift, image)))
                add(point.y, point.x, draws)
                figures.append(OfficeFigure(id: key, session: session, place: walker.place, walking: walking,
                                            center: CGPoint(x: point.x * Double(s), y: (point.y - 6) * Double(s)), helper: true))
                continue
            }
            let act = act(session, seated: seated, now: now, motion: motion)
            var pose = act.pose, raise = 0.0
            if walking {
                pose = OfficePeople.walk(step, facing, session.provider)
            } else {
                pose.facing = facing
                // Bringing a report: awake until it is in the tray.
                if case .inbox = walker.place { pose = OfficePose(); pose.facing = facing; pose.hands = .right }
                switch walker.place {
                case .lounge, .bench: raise = seated && session.provider == .codex ? 1 : 0
                // At a desk or the meeting table people sit tall, so the table hides only their legs.
                default: raise = seated ? (session.provider == .codex ? 5 : 4) : 0
                }
                if case .desk(let d) = walker.place, session.state != .idle {
                    if case .tool = act.look.act { glow[d] = 1 + act.index % 2 } else { glow[d] = 1 }
                }
            }
            let image = OfficeArt.person(wearer, pose)
            var draws: [OfficeDraw] = []
            if !seated { draws.append(OfficeDraw(id: "shadow:" + key, image: OfficeArt.shadow, rect: rect(point.x - 5, point.y - 1, OfficeArt.shadow))) }
            draws.append(OfficeDraw(id: "w:" + key, image: image, rect: rect(point.x - Double(OfficePeople.feet.x), point.y - raise - Double(OfficePeople.feet.y), image)))
            // A report in hand on the way to the tray.
            if case .inbox = walker.place, session.unseen == true {
                let sheet = OfficeArt.paper(session.outcome == .failed)
                draws.append(OfficeDraw(id: "report:" + key, image: sheet, rect: rect(point.x + (facing == .left ? -9 : 5), point.y - 7, sheet)))
            }
            add(point.y, point.x, draws)
            if !walking { signs += self.signs(session, look: act.look, walker: walker, at: point, top: point.y - raise - 13) }
            figures.append(OfficeFigure(id: key, session: session, place: walker.place, walking: walking,
                                        center: CGPoint(x: point.x * Double(s), y: (point.y - 6) * Double(s)), helper: false))
        }

        // Furniture people sit behind or walk in front of; chairs, the sofa and other things always behind people are in the room.
        for d in 0..<OfficePlan.desks {
            let p = OfficePlan.seat(d), desk = OfficeArt.desk(d, glow: glow[d] ?? 0)
            add(p.y + 6, p.x, [OfficeDraw(id: "desk\(d)", image: desk, rect: rect(p.x - 11, p.y - 6, desk))])
        }
        let bossDesk = OfficeArt.bossDesk(), visitors = bossHasVisitors(t)
        let boss = OfficeArt.boss(!visitors ? .reads(false) : motion ? OfficePeople.bossListens.pose(at: tick) : .looks)
        add(56, 30, [OfficeDraw(id: "boss", image: boss, rect: rect(20, 40, boss))])
        add(62, 30, [OfficeDraw(id: "bossDesk", image: bossDesk, rect: rect(12, 50, bossDesk))])
        // Reports in the tray, a pixel each, up to six in the stack.
        for (i, failed) in tray.prefix(6).enumerated() {
            let sheet = OfficeArt.paper(failed)
            signs.append(OfficeDraw(id: "tray\(i)", image: sheet, rect: rect(35 + Double(i % 2), 53.0 - Double(i), sheet)))
        }
        let table = OfficeArt.meetingTable()
        add(64, 119, [OfficeDraw(id: "table", image: table, rect: rect(82, 50, table))])
        for (i, x) in OfficePlan.meetingX.enumerated() {
            let chair = OfficeArt.chair()
            add(76, x, [OfficeDraw(id: "meetingChair\(i)", image: chair, rect: rect(x - 6, 65, chair))])
        }
        // "+N" over a meeting with more helpers than are drawn.
        for (key, count) in agents where count > OfficeDirector.shownHelpers {
            guard let last = walkers.first(where: { $0.key == key + "#\(OfficeDirector.shownHelpers - 1)" }) else { continue }
            let p = last.position(at: t), badge = OfficeArt.label("+\(count - OfficeDirector.shownHelpers)", OfficeArt.orange)
            signs.append(OfficeDraw(id: "badge:" + key, image: badge, rect: rect(p.x + 3, p.y - 15, badge, pixel: 1)))
        }
        // The clock and the coffee machine.
        let calendar = Calendar.current, date = Date(timeIntervalSince1970: now)
        let clock = OfficeArt.clock(hour: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date))
        signs.append(OfficeDraw(id: "clock", image: clock, rect: rect(52, 6, clock)))
        let steam = OfficeArt.steam(motion && awake ? tick / Self.steamHold : 0)
        signs.append(OfficeDraw(id: "steam", image: steam, rect: rect(174, 17, steam)))

        items.sort { $0.base != $1.base ? $0.base < $1.base : $0.x < $1.x }
        var frame = OfficeFrame()
        frame.draws = items.flatMap(\.draws) + signs
        frame.figures = figures
        return frame
    }

    /// Over a person's head: a bubble with the running tool, with "!" after a tool error or while the person waits for you
    /// (red once it is starving), with a check after a turn; z's while asleep, "?" for a silent session, the light of an unseen result.
    private func signs(_ session: Session, look: SessionLook, walker: OfficeDirector.Walker, at point: OfficePoint, top: Double) -> [OfficeDraw] {
        let s = OfficeLayout.scale, key = walker.key
        func at(_ id: String, _ x: Double, _ y: Double, _ image: CGImage) -> OfficeDraw {
            OfficeDraw(id: id + ":" + key, image: image, rect: CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: CGFloat(image.width), height: CGFloat(image.height)))
        }
        func beside(_ sign: OfficeArt.Sign) -> OfficeDraw { at("hint", point.x + 6, top - 4, OfficeArt.bubble(sign, tail: 2)) }
        var out: [OfficeDraw] = []
        switch look.act {
        case .ask(let hunger): out.append(at("bubble", point.x - 3, top - 8, OfficeArt.bubble(hunger < 2 ? .waiting : .starving, tail: 5)))
        case .tool(let kind): out.append(beside(.tool(kind)))
        case .startle: out.append(beside(.alert))
        case .cheer: out.append(beside(.check))
        case .sleep(let depth):
            for i in 0..<depth { out.append(at("zed\(i)", point.x + 6.5 + Double(i) * 2.5, top + 2.5 - Double(i) * 3, OfficeArt.zed(big: i == 1))) }
        case .lost: out.append(at("hint", point.x + 6.5, top - 0.5, OfficeArt.question))
        case .think, .down, .arrive, .faint, .stop: break
        }
        if look.light == .unseen || look.light == .failed { out.append(at("light", point.x - 1.5, top - 4, OfficeArt.light(look.light == .failed))) }
        return out
    }

    /// The name tag under the pointer: the title or folder, the status, and what the Sessions tooltip adds (context, helpers).
    func tag(_ figure: OfficeFigure, now: TimeInterval) -> String {
        let session = figure.session
        let name = session.title ?? session.name
        var lines = [name.count > 30 ? String(name.prefix(29)) + "…" : name, SessionStore.status(session, now: now)]
        var extra: [String] = []
        if let context = SessionContext.text(session) { extra.append(context) }
        if let helpers = SessionStore.agentsText(agents[session.key] ?? 0) { extra.append(helpers) }
        if !extra.isEmpty { lines.append(extra.joined(separator: " · ")) }
        return lines.joined(separator: "\n")
    }
    /// What VoiceOver says about a person: the Sessions label and where the person is.
    func spoken(_ figure: OfficeFigure, now: TimeInterval) -> String {
        SessionStore.spokenLabel(figure.session, agents: agents[figure.session.key] ?? 0, now: now) + ", " + OfficePlan.spokenPlace(figure.place, walking: figure.walking)
    }
}

// MARK: - Still pictures

/// The room behind everyone: floors, walls and things nobody walks behind.
struct OfficeRoomView: View {
    let hour: Int
    var body: some View {
        let room = OfficeArt.room(hour: hour)
        Canvas { context, size in
            context.withCGContext { cg in
                cg.interpolationQuality = .none
                cg.translateBy(x: 0, y: size.height); cg.scaleBy(x: 1, y: -1)
                cg.draw(room, in: CGRect(origin: .zero, size: size))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Draws a frame's images, crisp: no smoothing between pixels.
struct OfficeDrawingView: View {
    let draws: [OfficeDraw]
    var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                cg.interpolationQuality = .none
                for draw in draws {
                    cg.saveGState()
                    cg.setAlpha(draw.alpha)
                    // CGContext draws images bottom up; flip each one in place.
                    cg.translateBy(x: draw.rect.minX, y: draw.rect.maxY); cg.scaleBy(x: 1, y: -1)
                    cg.draw(draw.image, in: CGRect(origin: .zero, size: draw.rect.size))
                    cg.restoreGState()
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The office at one moment, for README pictures and checks of the drawing. The window itself is OfficeWindowView, built from
/// the same frame with Core Animation layers.
struct OfficeStill: View {
    var scene: OfficeScene
    var at: TimeInterval
    var hour = 12
    var body: some View {
        ZStack(alignment: .topLeading) {
            OfficeRoomView(hour: hour)
            OfficeDrawingView(draws: scene.frame(at: at, motion: true).draws)
        }
        .frame(width: OfficeLayout.size.width, height: OfficeLayout.size.height)
        .background(Color(rgb: OfficeArt.void))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
