import CoreGraphics
import Foundation

// The people of the Office: the mascots of the Sessions window drawn small, seen from the front, the back or a side, with their own
// animations for a room (walking, typing at a desk, waiting in line), the boss, and the little signs over their heads.
// Poses and clips work as in Mascot and MascotMotion.

struct OfficePose: Hashable {
    enum Eyes: Hashable { case open, closed, happy, wide, crossed }
    enum Hands: Hashable { case rest, left, right, up, wave, chin }
    enum Legs: Hashable { case stand, walk(Int), none }
    var facing = OfficeFacing.down
    var lift = 0
    var squash = 0
    var lean = 0
    var legs = Legs.stand
    var hands = Hands.rest
    var eyes = Eyes.open
    var gaze = 0
    /// Codex: the "_" of its prompt.
    var cursor = true
    var hat = 0
    var awake = 4
}
typealias OfficeClip = MotionClip<OfficePose>

enum OfficePeople {
    /// The picture of a person and where its feet are in it.
    static let width = 24, height = 24, feet = CGPoint(x: 12, y: 21)

    // MARK: Drawing

    static func draw(_ wearer: MascotWearer, _ pose: OfficePose) -> PixelGrid {
        var c = PixelGrid(width, height)
        let claude = wearer.provider == .claude, fade = Double(4 - pose.awake) / 4, ground = Int(feet.y), cx = Int(feet.x)
        let t = (claude ? Mascot.claude : Mascot.codex).faded(fade), side = pose.facing == .left ? -1 : pose.facing == .right ? 1 : 0
        let w = (claude ? 12 : 14) + 2 * pose.squash, h = (claude ? 8 : 9) - pose.squash
        let stand = pose.legs == .none ? 0 : 2, top = ground - stand - pose.lift - h, left = cx - w / 2
        if claude && pose.legs != .none {
            for (i, dx) in [-5, -2, 1, 3].enumerated() {
                var up = pose.lift > 0 ? 1 : 0
                if case .walk(let step) = pose.legs { up = step % 2 == 1 ? 0 : (i % 2 == step / 2 % 2 ? 1 : 0) }
                c.fill(cx + dx, top + h - 1, i % 3 == 0 ? 2 : 1, stand + 1 - up, i == 1 || i == 2 ? t.deep : t.shade)
            }
        }
        Mascot.shape(&c, left, top, w, h, t, lean: pose.lean) { x, y in
            guard x >= 0, x < w, y >= 0, y < h else { return false }
            if claude { let edge = min(y, h - 1 - y), cut = edge == 0 ? 2 : 0; return x >= cut && x < w - cut }
            let u = (Double(x) + 0.5) * 14 / Double(w), v = (Double(y) + 0.5) * 9 / Double(h)
            func puff(_ px: Double, _ py: Double, _ r: Double) -> Bool { (u - px) * (u - px) + (v - py) * (v - py) <= r * r }
            return v > 4 && (min(v - 3, 9 - v) > 1 || (u > 1.6 && u < 12.4)) || puff(3.4, 4.8, 3) || puff(7.4, 3.7, 3.8) || puff(11, 5, 2.8)
        }
        let ink = Tones.fade(Mascot.ink, fade * 0.3), fx = cx + pose.lean / 2 + side * 2
        if pose.facing != .up {
            if claude {
                let y = top + max(1, 3 - pose.squash)
                for x in [fx - 4 + (side > 0 ? 1 : 0) + pose.gaze, fx + 3 - (side < 0 ? 1 : 0) + pose.gaze] {
                    switch pose.eyes {
                    case .open: c.fill(x, y, 1, 2, ink)
                    case .closed: c.fill(x - 1, y + 1, 2, 1, ink)
                    case .happy: c.set(x - 1, y + 1, ink); c.set(x, y, ink); c.set(x + 1, y + 1, ink)
                    case .wide: c.fill(x - 1, y - 1, 2, 3, 0xFFF6EC); c.set(x, y, ink)
                    case .crossed: c.set(x - 1, y, ink); c.set(x + 1, y, ink); c.set(x, y + 1, ink); c.set(x - 1, y + 2, ink); c.set(x + 1, y + 2, ink)
                    }
                }
            } else {
                let y = top + max(2, 3 - pose.squash), sx = fx - 5 + pose.gaze
                c.fill(sx, y, 10, 5, 0x232C42); c.fill(sx + 1, y, 8, 5, 0x131A2B)
                let lit = Tones.fade(pose.eyes == .crossed ? 0xFF7A70 : pose.eyes == .happy ? 0x86F09A : Mascot.glow, fade * 0.8)
                func marks(_ rows: [String]) { c.rows(rows, sx + 1, y + 1, ["#": lit]) }
                switch pose.eyes {
                case .open: marks(pose.cursor ? ["#.......", ".#......", "#..###.."] : ["#.......", ".#......", "#......."])
                case .closed: marks(["........", ".##..##."])
                case .happy: marks([".#....#.", "#.#..#.#"])
                case .wide: marks([".##..##.", ".##..##."])
                case .crossed: marks(["#.#..#.#", ".#....#.", "#.#..#.#"])
                }
            }
            if wearer.outfit.eyewear != .none && pose.eyes != .crossed && claude {
                let y = top + max(1, 3 - pose.squash)
                if wearer.outfit.eyewear == .sunglasses {
                    c.fill(fx - 5, y, 10, 1, 0x1B1E26); c.fill(fx - 5, y + 1, 4, 1, 0x262B38); c.fill(fx + 1, y + 1, 4, 1, 0x262B38); c.set(fx - 4, y, 0x8FA2C4); c.set(fx + 2, y, 0x8FA2C4)
                } else {
                    let x = fx + 3 - (side < 0 ? 1 : 0)
                    c.fill(x - 1, y - 1, 3, 1, 0xF6CF5E); c.fill(x - 1, y + 2, 3, 1, 0xC79632); c.fill(x + 2, y, 1, 2, 0xC79632); c.fill(x - 2, y, 1, 2, 0xF6CF5E)
                }
            }
        }
        hat(&c, wearer, cx + pose.lean, top - pose.hat, side, w)
        // Hands: two pixels each; over the head for joy, at the chin for a thought.
        let mid = top + h / 2 + 1, reach = w / 2
        func hand(_ side: Int, _ y: Int) {
            // Just outside the body; a raised hand keeps its arm.
            let x = side < 0 ? cx - reach - 1 : cx + reach - 1
            if y < top { c.fill(side < 0 ? x : x + 1, y + 1, 1, top + 3 - y, t.shade) }
            if claude { c.fill(x, y, 2, 2, t.base); c.fill(x, y + 1, 2, 1, t.shade); c.set(x, y, t.light) }
            else { c.fill(side < 0 ? x - 1 : x, y - 1, 3, 3, t.base); c.fill(side < 0 ? x - 1 : x, y + 1, 3, 1, t.shade); c.set(side < 0 ? x - 1 : x, y - 1, t.light) }
        }
        switch pose.hands {
        case .rest: hand(-1, mid); hand(1, mid)
        case .left: hand(-1, mid - 2); hand(1, mid + 1)
        case .right: hand(-1, mid + 1); hand(1, mid - 2)
        case .up: hand(-1, top - 2); hand(1, top - 2)
        case .wave: hand(-1, mid); hand(1, top - 3)
        case .chin:
            hand(-1, mid)
            let x = cx + (claude ? 1 : 3), y = top + h - 3
            c.fill(x - 1, y - 1, 4, 3, claude ? t.deep : t.shade); c.fill(x, y, claude ? 2 : 3, 2, t.base); c.fill(x, y, 1, 1, t.light)
        }
        return c
    }

    private static func hat(_ c: inout PixelGrid, _ wearer: MascotWearer, _ cx: Int, _ top: Int, _ side: Int, _ body: Int) {
        let tones = Tones.hat(Mascot.hats[wearer.hat % Mascot.hats.count])
        let palette: [Character: UInt32] = ["H": tones.base, "i": tones.light, "h": tones.shade, "d": tones.deep, "W": 0xF7F8FA, "R": 0xE4485A, "K": 0x434853, "k": 0x747B89]
        let rows: [String]
        switch wearer.outfit.headwear {
        case .cap: rows = side < 0 ? ["...HHHH..", "..iHHHHh.", "HHHHHHHh."] : ["..HHHH...", ".iHHHHh..", ".iHHHHHHH"]
        case .topHat: rows = [".kKKKK.", ".kKKKK.", ".iHHHh.", "kKKKKKK"]
        case .beanie: rows = ["...WW...", "..iHHh..", ".iHHHHh.", ".hdhdhd."]
        case .crown: rows = ["i..ii..i", "HiHHHHhH", "hHWHHRHh"]
        case .headphones:
            c.fill(cx - 4, top - 2, 8, 1, 0x747B89); c.fill(cx - body / 2, top - 1, 3, 1, 0x5A606C); c.fill(cx + body / 2 - 3, top - 1, 3, 1, 0x434853)
            for x in [cx - body / 2 - 1, cx + body / 2 - 1] { c.fill(x, top, 1, 1, 0x5A606C); c.fill(x, top + 1, 2, 4, tones.base); c.fill(x, top + 4, 2, 1, tones.deep) }
            return
        }
        c.rows(rows, cx - (rows[0].count) / 2, top - rows.count + 1, palette)
    }

    /// A helper: half the size of its employee, in a cap of the same colour. `dissolve` 1...5 takes its pixels away.
    static func drawHelper(hat: Int, facing: OfficeFacing, nod: Bool, blink: Bool, dissolve: Int) -> PixelGrid {
        var c = PixelGrid(12, 13)
        let t = Mascot.claude, cap = Tones.hat(Mascot.hats[hat % Mascot.hats.count]), y = nod ? 4 : 3
        c.fill(3, 11, 1, 2, t.deep); c.fill(5, 11, 1, 2, t.deep); c.fill(8, 11, 1, 2, t.deep)
        Mascot.shape(&c, 1, y, 10, 12 - y, t) { px, py in
            guard px >= 0, px < 10, py >= 0, py < 12 - y else { return false }
            return min(py, 11 - y - py) > 0 || (px >= 2 && px < 8)
        }
        if facing != .up {
            let dx = facing == .left ? -1 : facing == .right ? 1 : 0
            for x in [3, 7] { c.fill(x + dx, y + 3 + (blink ? 1 : 0), 1, blink ? 1 : 2, Mascot.ink) }
        }
        c.fill(3, y - 3, 6, 1, cap.light); c.fill(2, y - 2, 8, 2, cap.base); c.fill(2, y, facing == .left ? 8 : 9, 1, cap.shade); if facing == .left { c.set(1, y, cap.shade) }
        if dissolve > 0 {
            for py in 0..<13 { for px in 0..<12 where scatter(px, py, hat) >= 1 - Double(dissolve) / 5 { c.clear(px, py) } }
        }
        return c
    }
    /// The order in which pixels go when a helper dissolves: a fixed scatter, 0..<1.
    static func scatter(_ x: Int, _ y: Int, _ seed: Int) -> Double {
        var hash = UInt32(truncatingIfNeeded: seed &* 31 &+ x &* 7919 &+ y &* 104_729)
        hash ^= hash >> 13; hash = hash &* 0x5BD1_E995; hash ^= hash >> 15
        return Double(hash % 1000) / 1000
    }

    // MARK: The boss

    enum BossPose: Hashable { case reads(Bool), looks, blinks, nods, sips }
    /// The boss: not anyone in particular, in a dark suit and a red tie.
    static func drawBoss(_ pose: BossPose) -> PixelGrid {
        var c = PixelGrid(20, 16)
        let suit = Tones(light: 0x46527A, base: 0x333D60, shade: 0x262E4A, deep: 0x1A2036), skin = Tones(light: 0xF6CDAA, base: 0xE8B48E, shade: 0xCB9270, deep: 0xA87256)
        let nod = pose == .nods ? 1 : 0
        Mascot.shape(&c, 2, 9, 16, 7, suit) { x, y in y >= 0 && y < 7 && x >= (y == 0 ? 3 : y == 1 ? 1 : 0) && x < 16 - (y == 0 ? 3 : y == 1 ? 1 : 0) }
        c.fill(8, 9, 4, 4, 0xF4F5F7); c.fill(9, 10, 2, 5, 0xC8403A); c.fill(9, 9, 2, 1, 0xE0605A)
        Mascot.shape(&c, 5, 1 + nod, 10, 9, skin) { x, y in y >= 0 && y < 9 && x >= (y > 7 ? 2 : y > 6 ? 1 : 0) && x < 10 - (y > 7 ? 2 : y > 6 ? 1 : 0) }
        // Greying hair with a parting, and a moustache.
        c.fill(5, 0 + nod, 10, 2, 0x4A3A36); c.fill(4, 1 + nod, 2, 4, 0x4A3A36); c.fill(14, 1 + nod, 2, 4, 0x4A3A36); c.fill(6, nod, 3, 1, 0x6E5A54); c.fill(11, 2 + nod, 3, 1, 0x4A3A36)
        let down: Int
        switch pose { case .reads: down = 1; case .looks, .nods: down = 1; default: down = 0 }
        let y = 4 + nod + down
        if pose == .blinks || pose == .sips { c.fill(7, y + 1, 2, 1, 0x3A2A26); c.fill(11, y + 1, 2, 1, 0x3A2A26) }
        else if case .reads(let right) = pose { c.fill(right ? 8 : 7, y + 1, 1, 1, 0x1C1A19); c.fill(right ? 12 : 11, y + 1, 1, 1, 0x1C1A19) }
        else { c.fill(7, y, 1, 2, 0x1C1A19); c.fill(12, y, 1, 2, 0x1C1A19) }
        c.fill(8, 8 + nod, 4, 1, 0x4A3A36)
        if pose == .sips { c.fill(8, 7, 5, 4, 0xF4F5F7); c.fill(13, 8, 1, 2, 0xC9CED8); c.fill(8, 10, 5, 1, 0xC9CED8); c.fill(6, 9, 2, 2, skin.base) }
        return c
    }
    /// With people in front of the desk the boss listens and nods; alone nothing moves.
    static let bossListens = MotionClip<BossPose>(cuts: [MotionCut(pose: .looks, hold: 10), MotionCut(pose: .nods, hold: 3), MotionCut(pose: .looks, hold: 3), MotionCut(pose: .nods, hold: 3),
                                                        MotionCut(pose: .looks, hold: 8), MotionCut(pose: .blinks, hold: 2), MotionCut(pose: .looks, hold: 9), MotionCut(pose: .sips, hold: 10)])

    // MARK: Animations

    private struct Key: Hashable { var act: MascotAct; var seated: Bool; var claude: Bool }
    private static var made: [Key: OfficeClip] = [:]
    /// What a person does in the room, seated or standing. Every act of the Sessions window has one here, so both show the same.
    static func clip(_ act: MascotAct, seated: Bool, _ provider: SessionProvider) -> OfficeClip {
        let key = Key(act: act, seated: seated, claude: provider == .claude)
        if let clip = made[key] { return clip }
        let clip = make(act, seated, provider == .claude)
        made[key] = clip
        return clip
    }
    private static func make(_ act: MascotAct, _ seated: Bool, _ claude: Bool) -> OfficeClip {
        var base = OfficePose(); base.legs = seated ? .none : .stand
        var reel = MotionReel(base)
        switch act {
        case .think:
            // Hand at the chin, a look to one side, a look to the other.
            reel.shot(12) { p in p.hands = .chin; p.gaze = 1 }
            reel.shot(2) { p in p.hands = .chin; p.gaze = 1; p.eyes = claude ? .closed : .open; p.cursor = false }
            reel.shot(10) { p in p.hands = .chin; p.gaze = 1 }
            reel.shot(12) { p in p.hands = .chin; p.gaze = -1; p.lean = -1 }
            reel.shot(4) { p in p.hands = .chin; p.gaze = -1; p.lean = -1; p.cursor = false }
            reel.shot(8) { p in p.gaze = 0; p.lift = 1 }
            return OfficeClip(cuts: reel.cuts, still: 0)
        case .tool(let kind):
            let types: Bool
            switch kind { case .edit, .shell, .other, .mcp: types = true; default: types = false }
            if types {
                // Bursts of typing with a breath in between.
                for i in 0..<6 { reel.shot(2) { p in p.hands = i % 2 == 0 ? .left : .right; p.lean = i == 3 ? 1 : 0 } }
                reel.shot(6) { p in p.hands = .rest; p.lift = 1 }
                for i in 0..<3 { reel.shot(2) { p in p.hands = i % 2 == 0 ? .right : .left } }
            } else {
                // Reads along the lines and scrolls on.
                for line in 0..<3 {
                    for x in -1...1 { reel.shot(4) { p in p.gaze = x; if line == 1 && x == 0 && claude { p.eyes = .closed } } }
                    reel.shot(4) { p in p.gaze = -1; p.hands = .right }
                }
            }
            return OfficeClip(cuts: reel.cuts, still: 0)
        case .ask(let hunger):
            if hunger < 2 {
                reel.shot(2) { p in p.squash = 1; p.hat = -1 }
                reel.shot(1) { p in p.lift = 2; p.hands = .wave }
                reel.shot(2) { p in p.lift = 3; p.hands = .wave; p.hat = 1 }
                reel.shot(1) { p in p.lift = 1; p.hands = .wave; p.hat = 1 }
                reel.shot(2) { p in p.squash = 1; p.hands = .wave }
                for i in 0..<2 { reel.shot(3) { p in p.hands = i == 0 ? .rest : .wave } }
                reel.shot(16) { p in p.hands = .rest }
                reel.shot(2) { p in p.eyes = .closed }
                reel.shot(16)
            } else {
                // Too weak to hop: it sags and sighs.
                reel.shot(20) { p in p.squash = 2; p.eyes = .closed; p.awake = 3; p.hat = -1 }
                reel.shot(4) { p in p.squash = 1; p.awake = 3 }
                reel.shot(20) { p in p.squash = 1; p.awake = 3; p.hands = .wave }
                reel.shot(4) { p in p.squash = 2; p.awake = 3 }
            }
            return OfficeClip(cuts: reel.cuts, still: 1)
        case .arrive:
            reel.shot(12)
            return OfficeClip(cuts: reel.cuts, once: true)
        case .cheer:
            for _ in 0..<2 {
                reel.shot(2) { p in p.squash = 2; p.hat = -1; p.eyes = .closed }
                reel.shot(1) { p in p.lift = 3; p.hands = .up; p.eyes = .happy }
                reel.shot(3) { p in p.lift = 5; p.hands = .up; p.eyes = .happy; p.hat = 1 }
                reel.shot(1) { p in p.lift = 3; p.hands = .up; p.eyes = .happy; p.hat = 2 }
                reel.shot(2) { p in p.squash = 1; p.hands = .up; p.eyes = .happy }
            }
            reel.shot(30) { p in p.eyes = .happy }
            return OfficeClip(cuts: reel.cuts, once: true, still: 2)
        case .startle:
            reel.shot(1) { p in p.squash = 1; p.eyes = .wide }
            reel.shot(3) { p in p.lift = 3; p.eyes = .wide; p.hands = .up; p.hat = 1 }
            reel.shot(2) { p in p.squash = 1; p.eyes = .wide; p.hat = -1 }
            reel.shot(1) { p in p.lean = -1; p.eyes = .closed }
            reel.shot(1) { p in p.lean = 1; p.eyes = .closed }
            reel.shot(5)
            return OfficeClip(cuts: reel.cuts, once: true, still: 1)
        case .faint:
            for i in 0..<4 { reel.shot(1) { p in p.lean = i % 2 == 0 ? -2 : 2; p.lift = 1; p.eyes = .wide; p.hands = .up } }
            reel.shot(4) { p in p.lean = 1; p.eyes = .crossed }
            reel.shot(4) { p in p.lean = -1; p.eyes = .crossed }
            reel.shot(2) { p in p.squash = 3; p.eyes = .crossed; p.hat = 2 }
            reel.shot(11) { p in p.squash = 2; p.eyes = .crossed; p.awake = 2 }
            return OfficeClip(cuts: reel.cuts, once: true, still: 5)
        case .stop:
            reel.shot(3) { p in p.lean = 1; p.eyes = .wide }
            reel.shot(6) { p in p.gaze = -1 }
            reel.shot(6) { p in p.gaze = 1 }
            reel.shot(6) { p in p.hands = .up; p.eyes = .closed }
            for level in [3, 2, 1] { reel.shot(2) { p in p.eyes = .closed; p.awake = level; p.squash = 1 } }
            return OfficeClip(cuts: reel.cuts, once: true, still: 1)
        case .sleep, .lost: reel.shot(1) { p in p.eyes = .closed; p.awake = 0; p.squash = 1; p.hat = -1 }; return OfficeClip(cuts: reel.cuts)
        case .down: reel.shot(1) { p in p.eyes = .crossed; p.awake = 1; p.squash = 2 }; return OfficeClip(cuts: reel.cuts)
        }
    }
    /// A walk of four drawings: step, pass, other step, pass; the body rises as the feet pass. Codex leans into its flight.
    static func walk(_ step: Int, _ facing: OfficeFacing, _ provider: SessionProvider) -> OfficePose {
        var p = OfficePose()
        p.facing = facing; p.legs = .walk(step); p.lift = step % 2
        p.hands = step == 0 ? .left : step == 2 ? .right : .rest
        let ahead = facing == .left ? -1 : facing == .right ? 1 : 0
        p.lean = ahead * (provider == .claude ? 1 : 2)
        p.hat = provider == .claude ? (step == 2 ? 1 : 0) : 0
        p.cursor = step < 2
        return p
    }
}
