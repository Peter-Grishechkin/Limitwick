import CoreGraphics
import Foundation

// The mascots of the Sessions window, drawn from code: a pose says where the body, hands, eyes and props are, and `Mascot.draw`
// turns it into a small pixel picture. The poses of every animation are in MascotMotion.swift; the Office draws its own small
// people (OfficePeople.swift). CoreGraphics only, so the tests can draw without a window.

// MARK: - Pixels

/// A small RGBA picture with its origin at the top left. Pixels outside it are ignored, so a jump may leave the stage.
struct PixelGrid {
    let width: Int, height: Int
    private(set) var pixels: [UInt32]
    init(_ width: Int, _ height: Int) {
        self.width = width; self.height = height
        pixels = Array(repeating: 0, count: width * height)
    }
    /// 0xAARRGGBB, 0 where nothing is drawn.
    subscript(x: Int, y: Int) -> UInt32 { x >= 0 && x < width && y >= 0 && y < height ? pixels[y * width + x] : 0 }
    mutating func set(_ x: Int, _ y: Int, _ rgb: UInt32, _ alpha: Double = 1) {
        guard x >= 0, x < width, y >= 0, y < height, alpha > 0 else { return }
        let i = y * width + x, old = pixels[i], under = Double(old >> 24) / 255
        if alpha >= 1 || under == 0 { pixels[i] = UInt32(min(1, alpha) * 255) << 24 | rgb; return }
        let out = alpha + under * (1 - alpha)
        func mix(_ shift: UInt32) -> UInt32 {
            let top = Double(rgb >> shift & 0xFF), bottom = Double(old >> shift & 0xFF)
            return UInt32((top * alpha + bottom * under * (1 - alpha)) / out)
        }
        pixels[i] = UInt32(out * 255) << 24 | mix(16) << 16 | mix(8) << 8 | mix(0)
    }
    mutating func clear(_ x: Int, _ y: Int) {
        if x >= 0, x < width, y >= 0, y < height { pixels[y * width + x] = 0 }
    }
    mutating func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ rgb: UInt32, _ alpha: Double = 1) {
        guard w > 0, h > 0 else { return }
        for dy in 0..<h { for dx in 0..<w { set(x + dx, y + dy, rgb, alpha) } }
    }
    /// Rows of marks: "." is clear, "-" erases, other marks take their colour from the palette.
    mutating func rows(_ rows: [String], _ x: Int, _ y: Int, _ palette: [Character: UInt32], alpha: Double = 1) {
        for (dy, row) in rows.enumerated() {
            for (dx, mark) in row.enumerated() {
                if mark == "-" { clear(x + dx, y + dy) } else if let rgb = palette[mark] { set(x + dx, y + dy, rgb, alpha) }
            }
        }
    }
    mutating func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ rgb: UInt32) {
        let steps = max(abs(x1 - x0), abs(y1 - y0))
        for i in 0...max(1, steps) {
            let k = Double(i) / Double(max(1, steps))
            set(Int((Double(x0) + Double(x1 - x0) * k).rounded()), Int((Double(y0) + Double(y1 - y0) * k).rounded()), rgb)
        }
    }
    func image() -> CGImage {
        // Premultiplied RGBA bytes, as CoreGraphics wants them.
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for (i, p) in pixels.enumerated() where p >> 24 != 0 {
            let a = p >> 24
            bytes[i * 4] = UInt8((p >> 16 & 0xFF) * a / 255); bytes[i * 4 + 1] = UInt8((p >> 8 & 0xFF) * a / 255)
            bytes[i * 4 + 2] = UInt8((p & 0xFF) * a / 255); bytes[i * 4 + 3] = UInt8(a)
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

/// Four tones of one material, from lit to dark.
struct Tones: Equatable {
    var light: UInt32, base: UInt32, shade: UInt32, deep: UInt32
    /// Towards a tired grey, `share` 0...1: a mascot that falls asleep loses its colour.
    func faded(_ share: Double) -> Tones {
        Tones(light: Self.fade(light, share), base: Self.fade(base, share), shade: Self.fade(shade, share), deep: Self.fade(deep, share))
    }
    static func fade(_ rgb: UInt32, _ share: Double) -> UInt32 {
        guard share > 0 else { return rgb }
        let r = Double(rgb >> 16 & 0xFF), g = Double(rgb >> 8 & 0xFF), b = Double(rgb & 0xFF)
        let grey = (r * 0.3 + g * 0.59 + b * 0.11) * 0.62 + 22
        func mix(_ c: Double, _ tint: Double) -> UInt32 { UInt32(max(0, min(255, c + (grey * tint - c) * share))) }
        return mix(r, 0.97) << 16 | mix(g, 1) << 8 | mix(b, 1.09)
    }
    /// Tones of a hat from its one session colour.
    static func hat(_ rgb: UInt32) -> Tones {
        func scale(_ k: Double, _ lift: Double) -> UInt32 {
            func c(_ shift: UInt32) -> UInt32 { UInt32(min(255, Double(rgb >> shift & 0xFF) * k + lift)) }
            return c(16) << 16 | c(8) << 8 | c(0)
        }
        return Tones(light: scale(0.8, 62), base: rgb, shade: scale(0.76, 0), deep: scale(0.55, 0))
    }
}

// MARK: - A pose

/// Everything that can move. Offsets are in pixels of the stage; y grows down, `lift` grows up.
struct MascotPose: Hashable {
    enum Eyes: Hashable { case open, wide, half, closed, happy, crossed, pleading }
    enum Mouth: Hashable { case none, smile, open, flat, tongue }
    /// What the Codex screen shows instead of eyes.
    enum Screen: Hashable { case prompt(cursor: Bool), dots(Int), happy, closed, wide, crossed, pleading, code(Int), check, battery(low: Bool) }
    enum Legs: Hashable { case stand, tuck }

    var x = 0
    var lift = 0
    /// Above 0 flatter and wider, below 0 taller and narrower.
    var squash = 0
    /// The head goes this far sideways while the feet stay.
    var lean = 0
    /// How far each of Claude's four feet is off the ground.
    var feet = [0, 0, 0, 0]
    var legs = Legs.stand
    /// Hands from the middle of the body; nil rests at its side.
    var left: Spot? = nil
    var right: Spot? = nil
    var eyes = Eyes.open
    var gazeX = 0, gazeY = 0
    var mouth = Mouth.none
    var screen = Screen.prompt(cursor: true)
    /// The hat lags behind the head: above 0 it floats, below 0 it is pressed on.
    var hat = 0
    /// 4 is full colour, 0 asleep.
    var awake = 4
    /// On its back, feet in the air, the hat on the ground beside it.
    var fallen = false
    var props: [MascotProp] = []

    /// Under the pointer: awake for a moment, eyes up.
    var lookingUp: MascotPose {
        var p = self
        if p.eyes == .closed { p.eyes = .open }
        if p.screen == .closed { p.screen = .prompt(cursor: true) }
        p.gazeX = 0; p.gazeY = -1
        return p
    }

    struct Spot: Hashable { var x: Int, y: Int; init(_ x: Int, _ y: Int) { self.x = x; self.y = y } }
}

/// Things around a mascot, at stage pixels. Numbers are frames of the prop's own movement.
enum MascotProp: Hashable {
    case thought(dots: Int)
    case page(written: Int), pencil(x: Int, y: Int)
    case laptop(blink: Bool), glyph(Int, x: Int, y: Int)
    case book(turn: Int)
    case lens(x: Int, y: Int)
    case globe(x: Int, y: Int, turn: Int)
    case buddy(x: Int, lift: Int, blink: Bool)
    case board(done: Int, pop: Bool)
    case plug(gap: Int), spark(Int)
    case gears(Int)
    case bowl(x: Int, y: Int), spoon(x: Int, y: Int, tilt: Int), ladle(x: Int, y: Int), clang(x: Int, y: Int)
    case alert(y: Int), badge(Int), confetti(Int), star(x: Int, y: Int, big: Bool), sweat(x: Int, y: Int)
    case zed(x: Int, y: Int, big: Bool), question(x: Int, y: Int), puff(x: Int, y: Int, size: Int)
}

/// Who wears what: the hat colour tells sessions apart, so it is part of the picture.
struct MascotWearer: Hashable {
    var provider: SessionProvider
    var hat = 0
    var outfit = SessionOutfit()
    init(_ provider: SessionProvider, hat: Int = 0, outfit: SessionOutfit = SessionOutfit()) {
        self.provider = provider; self.hat = hat; self.outfit = outfit
    }
    init(_ session: Session) {
        self.init(session.provider, hat: SessionStore.hat(for: session.id, count: Mascot.hats.count), outfit: SessionOutfit.of(session.id))
    }
}

// MARK: - Drawing

enum Mascot {
    /// The stage of a tile: as wide as the tile, 2 pt per pixel. Everyone stands on `ground`.
    static let width = 50, height = 32, ground = 30, scale: CGFloat = 2
    /// Hat colours tell sessions apart, for example two sessions in one folder.
    static let hats: [UInt32] = [0x5AB0E8, 0x7BC86C, 0xE8E8E8, 0x8E7CE0, 0xF2C94C, 0xE86FA0]

    static let claude = Tones(light: 0xFF9A66, base: 0xEE7440, shade: 0xCC5528, deep: 0x9E3B1A)
    static let codex = Tones(light: 0xFFFFFF, base: 0xE4EAF5, shade: 0xB7C3DB, deep: 0x8391B0)
    static let ink: UInt32 = 0x2A1410, glow: UInt32 = 0x8CEBFF, green: UInt32 = 0x5BD16B, red: UInt32 = 0xEF4F4A, orange: UInt32 = 0xF58A3C

    /// The measures of a body in one pose, on the stage.
    struct Body {
        var cx: Int, top: Int, width: Int, height: Int
        var bottom: Int { top + height }
        var middle: Int { top + height / 2 }
    }
    static func body(_ provider: SessionProvider, _ pose: MascotPose) -> Body {
        let claude = provider == .claude
        let w = (claude ? 20 : 26) + 2 * pose.squash, h = (claude ? 13 : 15) - 2 * pose.squash
        // Claude stands on its feet; the Codex cloud hovers and only touches the ground when it lies down.
        let stand = pose.fallen ? 0 : pose.legs == .tuck ? (claude ? 1 : 0) : 3
        return Body(cx: width / 2 + pose.x, top: ground - stand - pose.lift - h, width: w, height: h)
    }

    static func draw(_ wearer: MascotWearer, _ pose: MascotPose) -> PixelGrid {
        var c = PixelGrid(width, height)
        let b = body(wearer.provider, pose), fade = Double(4 - pose.awake) / 4
        shadow(&c, b, pose)
        for prop in pose.props { behind(&c, prop, b, wearer) }
        let tones = (wearer.provider == .claude ? claude : codex).faded(fade)
        if wearer.provider == .claude { drawClaude(&c, b, pose, tones) } else { drawCodex(&c, b, pose, tones, fade) }
        eyewear(&c, b, pose, wearer)
        headwear(&c, b, pose, wearer)
        for prop in pose.props { front(&c, prop, b, wearer) }
        hands(&c, b, pose, tones, wearer.provider)
        for prop in pose.props { above(&c, prop, b, wearer) }
        return c
    }

    private static func shadow(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose) {
        // The higher the body, the smaller and fainter its shadow.
        let air = max(0, ground - 3 - b.bottom), half = max(4, b.width / 2 - 1 - air), alpha = max(0.14, 0.42 - Double(air) * 0.05)
        c.fill(b.cx - half, ground, half * 2, 1, 0x000000, alpha)
        c.fill(b.cx - half + 2, ground + 1, max(0, half * 2 - 4), 1, 0x000000, alpha * 0.6)
    }
    /// Fills a shape with light from the upper left: a lit top edge, a shaded right side and belly.
    static func shape(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: Tones, lean: Int = 0, _ inside: (Int, Int) -> Bool) {
        for dy in 0..<max(0, h) {
            let shift = lean == 0 ? 0 : Int((Double(lean) * (1 - Double(dy) / Double(max(1, h - 1)))).rounded())
            for dx in 0..<w where inside(dx, dy) {
                let tone: UInt32
                if !inside(dx, dy + 1) { tone = t.deep }
                else if !inside(dx, dy + 2) || !inside(dx + 1, dy) || !inside(dx, dy + 3) && dx > w / 2 { tone = t.shade }
                else if !inside(dx, dy - 1) || !inside(dx - 1, dy) && dy < h / 2 { tone = t.light }
                else { tone = t.base }
                c.set(x + dx + shift, y + dy, tone)
            }
        }
    }

    private static func drawClaude(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose, _ t: Tones) {
        let left = b.cx - b.width / 2
        // Feet under the body, or in the air when it lies on its back.
        for (i, dx) in [-8, -4, 2, 6].enumerated() {
            if pose.fallen {
                let long = i % 2 == 0 ? 3 : 2
                c.fill(b.cx + dx, b.top - long, 2, long + 1, t.shade); c.fill(b.cx + dx, b.top - long, 2, 1, t.light)
            } else if pose.legs == .stand {
                let foot = pose.lift > 0 ? b.bottom + 2 + (i % 2) : ground - pose.feet[i]
                c.fill(b.cx + dx, b.bottom - 1, 2, max(1, foot - b.bottom + 1), i == 1 || i == 2 ? t.deep : t.shade)
            } else {
                c.fill(b.cx + dx, b.bottom, 2, 1, t.deep)
            }
        }
        let w = b.width, h = b.height
        shape(&c, left, b.top, w, h, t, lean: pose.lean) { x, y in
            guard x >= 0, x < w, y >= 0, y < h else { return false }
            let edge = min(y, h - 1 - y), cut = edge == 0 ? 3 : edge == 1 ? 1 : 0
            return x >= cut && x < w - cut
        }
        if !pose.fallen { c.fill(left + 4 + pose.lean, b.top + 2, 2, 1, 0xFFC7A0, pose.awake > 1 ? 0.9 : 0.25) }
        face(&c, b, pose, t)
    }

    private static func face(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose, _ t: Tones) {
        let cx = b.cx + (pose.squash > 1 ? 0 : pose.lean), y = b.top + max(2, 4 - pose.squash) + pose.gazeY
        for (side, base) in [(0, cx - 6), (1, cx + 4)] {
            let x = base + pose.gazeX
            switch pose.eyes {
            case .open: c.fill(x, y, 2, 4, ink); c.set(x, y, 0xFFFFFF)
            case .wide: c.fill(x - 1, y - 1, 4, 5, 0xFFF6EC); c.fill(x, y, 2, 3, ink); c.set(x, y, 0xFFFFFF)
            case .half: c.fill(x, y + 2, 2, 2, ink); c.fill(x - 1, y + 1, 4, 1, t.deep)
            case .closed: c.set(x - 1, y + 2, ink); c.fill(x, y + 3, 2, 1, ink); c.set(x + 2, y + 2, ink)
            case .happy: c.set(x - 1, y + 3, ink); c.fill(x, y + 2, 2, 1, ink); c.set(x + 2, y + 3, ink)
            case .crossed: for i in 0..<4 { c.set(x - 1 + i, y + i, ink); c.set(x + 2 - i, y + i, ink) }
            case .pleading: c.fill(x - 1, y, 4, 4, ink); c.fill(x - 1, y, 2, 2, 0xFFFFFF); c.set(x + 1, y + 2, 0xFFFFFF)
            }
            _ = side
        }
        if pose.awake > 1 && pose.eyes != .crossed {
            c.fill(cx - 8, y + 5 - pose.gazeY, 2, 1, 0xFF6F61, 0.55); c.fill(cx + 6, y + 5 - pose.gazeY, 2, 1, 0xFF6F61, 0.55)
        }
        let my = y + 5 - pose.gazeY
        switch pose.mouth {
        case .none: break
        case .smile: c.set(cx - 2, my, ink); c.fill(cx - 1, my + 1, 2, 1, ink); c.set(cx + 1, my, ink)
        case .open: c.fill(cx - 1, my - 1, 2, 3, ink); c.fill(cx - 2, my, 4, 1, ink); c.fill(cx - 1, my + 1, 2, 1, 0xE0525A)
        case .flat: c.fill(cx - 2, my, 4, 1, ink)
        case .tongue: c.fill(cx - 2, my, 4, 1, ink); c.fill(cx, my + 1, 2, 2, 0xE8707A)
        }
    }

    private static func drawCodex(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose, _ t: Tones, _ fade: Double) {
        let w = b.width, h = b.height, left = b.cx - w / 2
        func puff(_ x: Double, _ y: Double, _ px: Double, _ py: Double, _ r: Double) -> Bool { (x - px) * (x - px) + (y - py) * (y - py) <= r * r }
        shape(&c, left, b.top, w, h, t, lean: pose.lean) { x, y in
            guard x >= 0, x < w, y >= 0, y < h else { return false }
            // The cloud is drawn at 26 × 15 and stretched with the body.
            let u = (Double(x) + 0.5) * 26 / Double(w), v = (Double(y) + 0.5) * 15 / Double(h)
            if v > 7 {
                let edge = min(v - 5, 15 - v), cut = edge < 1 ? 3.5 : edge < 2 ? 1.5 : edge < 3 ? 0.5 : 0
                if u > cut && u < 26 - cut { return true }
            }
            return puff(u, v, 6, 8, 5.4) || puff(u, v, 13.5, 6.6, 6.6) || puff(u, v, 20.6, 8.4, 4.9)
        }
        // The screen is its face.
        let sx = b.cx - 8 + pose.lean + pose.gazeX, sy = b.top + max(4, 6 - pose.squash) + pose.gazeY, sh = 8 - min(2, max(0, pose.squash))
        c.fill(sx + 1, sy, 14, sh, 0x232C42); c.fill(sx, sy + 1, 16, sh - 2, 0x232C42)
        c.fill(sx + 1, sy + 1, 14, sh - 2, 0x131A2B); c.fill(sx + 1, sy, 13, 1, 0x3E4B6B)
        let lit: UInt32
        switch pose.screen { case .crossed, .battery: lit = 0xFF7A70; case .happy, .check: lit = 0x86F09A; default: lit = glow }
        let color = Tones.fade(lit, fade * 0.8), x = sx + 3, y = sy + 1 + max(0, (sh - 7) / 2)
        func marks(_ rows: [String], _ dx: Int, _ dy: Int) { c.rows(rows, x + dx, y + dy, ["#": color]) }
        switch pose.screen {
        case .prompt(let cursor): marks(["#...", ".#..", "..#.", ".#..", "#..."], 0, 0); if cursor { marks(["####"], 5, 4) }
        case .dots(let n): for i in 0..<3 { marks(["##", "##"], i * 4, i < n ? 1 : 2); if i >= n { c.fill(x + i * 4, y + 2, 2, 2, 0x2E4560) } }
        case .happy: marks([".##.", "#..#"], 0, 1); marks([".##.", "#..#"], 6, 1); marks(["##"], 4, 4)
        case .closed: marks(["#..#", ".##."], 0, 2); marks(["#..#", ".##."], 6, 2)
        case .wide: marks([".##.", "####", "####", ".##."], 0, 0); marks([".##.", "####", "####", ".##."], 6, 0)
        case .crossed: marks(["#..#", ".##.", ".##.", "#..#"], 0, 0); marks(["#..#", ".##.", ".##.", "#..#"], 6, 0)
        case .pleading: marks(["####", "#..#", "#.##", "####"], 0, 0); marks(["####", "#..#", "#.##", "####"], 6, 0)
        case .code(let n):
            let lines = [[0, 6], [2, 5], [2, 7], [0, 4], [2, 6], [0, 8]]
            for row in 0..<3 { let l = lines[(n + row) % lines.count]; c.fill(x + l[0], y + row * 2, l[1], 1, row == 2 ? 0x86F09A : color) }
        case .battery(let low): marks(["#########.", "#.......##", "#.......##", "#.......##", "#########."], 0, 0); if low { marks(["##", "##", "##"], 1, 1) }
        case .check: marks(["......#", ".....#.", "#...#..", ".#.#...", "..#...."], 1, 0)
        }
    }

    private static func hands(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose, _ t: Tones, _ provider: SessionProvider) {
        let reach = b.width / 2
        for (spot, side) in [(pose.left, -1), (pose.right, 1)] {
            if pose.fallen && spot == nil && provider == .claude {
                c.fill(side < 0 ? b.cx - reach - 2 : b.cx + reach, b.bottom - 3, 2, 2, t.shade); continue
            }
            let rest = provider == .claude ? MascotPose.Spot(side * (reach + 1), 1) : MascotPose.Spot(side * (reach + 1), 3)
            let at = spot ?? rest, x = b.cx + at.x, y = b.middle + at.y
            if provider == .claude {
                // An arm from the shoulder to the hand, only where it leaves the body.
                let sx = b.cx + side * (reach - 1), sy = b.middle + 1
                if abs(x - sx) > 2 || abs(y - sy) > 2 { c.line(sx, sy, x, y, t.shade); c.line(sx, sy + 1, x, y + 1, t.shade) }
                // Over the body the hand gets an edge, or it would melt into it.
                if abs(at.x) < reach - 1 { c.fill(x - 2, y - 1, 5, 3, t.deep); c.fill(x - 1, y - 2, 3, 5, t.deep) }
                c.fill(x - 1, y - 1, 3, 3, t.base); c.fill(x - 1, y - 1, 2, 1, t.light); c.fill(x - 1, y + 1, 3, 1, t.shade)
            } else {
                if abs(at.x) < reach - 1 { c.fill(x - 2, y - 2, 5, 6, t.shade); c.fill(x - 3, y - 1, 7, 3, t.shade) }
                // Codex has little puffs instead of arms.
                c.fill(x - 1, y - 2, 3, 5, t.base); c.fill(x - 2, y - 1, 5, 3, t.base)
                c.fill(x - 1, y - 2, 2, 1, t.light); c.fill(x - 1, y + 2, 3, 1, t.shade); c.set(x + 2, y + 1, t.shade)
            }
        }
    }

    // MARK: Hats and glasses

    static func headwearRows(_ kind: SessionOutfit.Headwear) -> [String] {
        switch kind {
        case .cap: return ["....HHHHHH......", "..HiiHHHHHHh....", ".HiiHHHHHHHHh...", ".HiHHHHHHHHhh...", ".hhhhhhhiiHHHHHHh", ".........ddddddd."]
        case .topHat: return ["..kKKKKKKx..", "..kKKKKKKx..", "..kKKKKKKx..", "..kKKKKKKx..", "..iHHHHHHh..", "kKKKKKKKKKKx"]
        case .beanie: return [".....WWw......", "....WWWWw.....", "...iiHHHHHh...", "..iiHHHHHHHh..", "..iHHHHHHHHh..", ".iiiHiHiHiHhh.", ".hdhdhdhdhdhd."]
        case .crown: return ["i....ii....i", "Hi..iHHh..Hh", "HHiHHHHHhHHh", "HHHWWHHRRHHh", "hhhhhhhhhhhh"]
        case .headphones: return ["....kKKKKKKx....", "..kK........Kx.."]
        }
    }
    private static func headwear(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose, _ wearer: MascotWearer) {
        let tones = Tones.hat(hats[wearer.hat % hats.count]), rows = headwearRows(wearer.outfit.headwear)
        let palette: [Character: UInt32] = ["H": tones.base, "i": tones.light, "h": tones.shade, "d": tones.deep, "W": 0xF7F8FA, "w": 0xC9CED8,
                                            "R": 0xE4485A, "K": 0x434853, "k": 0x747B89, "x": 0x2C3038]
        let w = rows.map(\.count).max() ?? 0, claude = wearer.provider == .claude
        if pose.fallen {
            // Knocked off: it lies on the ground beside its owner.
            if wearer.outfit.headwear == .headphones {
                let x = b.cx + b.width / 2 + 3
                c.fill(x + 2, ground - 7, 7, 1, 0x747B89); c.fill(x + 1, ground - 6, 1, 3, 0x5A606C); c.fill(x + 9, ground - 6, 1, 3, 0x434853)
                for cup in [x, x + 8] { c.fill(cup, ground - 5, 3, 5, tones.base); c.fill(cup, ground - 5, 3, 1, tones.light); c.fill(cup, ground - 1, 3, 1, tones.deep) }
                return
            }
            c.rows(rows, min(width - w, b.cx + b.width / 2 + 2), ground - rows.count, palette); return
        }
        let cx = b.cx + pose.lean + (claude ? 0 : 1), y = b.top - rows.count - pose.hat + (claude ? 1 : 2) + (wearer.outfit.headwear == .cap ? 1 : 0)
        if wearer.outfit.headwear == .headphones {
            let span = claude ? b.width / 2 : 9
            c.fill(cx - span + 3, b.top - 2 - pose.hat, span * 2 - 6, 1, 0x747B89); c.fill(cx - span + 1, b.top - 1 - pose.hat, 3, 1, 0x5A606C)
            c.fill(cx + span - 4, b.top - 1 - pose.hat, 3, 1, 0x434853)
            c.fill(cx - span, b.top - pose.hat, 1, 4, 0x5A606C); c.fill(cx + span - 1, b.top - pose.hat, 1, 4, 0x434853)
            for (x, near) in [(cx - span - 2, true), (cx + span - 1, false)] {
                let top = b.top + 3 - pose.hat
                c.fill(x, top, 3, 6, tones.base); c.fill(x, top, 3, 1, tones.light); c.fill(x, top + 5, 3, 1, tones.deep)
                c.fill(near ? x + 2 : x, top + 1, 1, 4, tones.shade)
            }
            return
        }
        c.rows(rows, cx - w / 2 + (wearer.outfit.headwear == .cap ? 1 : 0), y, palette)
    }

    private static func eyewear(_ c: inout PixelGrid, _ b: Body, _ pose: MascotPose, _ wearer: MascotWearer) {
        // A failed turn knocks the glasses off too.
        guard !pose.fallen, wearer.outfit.eyewear != .none else { return }
        let claude = wearer.provider == .claude, cx = b.cx + (pose.squash > 1 && claude ? 0 : pose.lean)
        let y = claude ? b.top + max(2, 4 - pose.squash) : b.top + max(4, 6 - pose.squash) + pose.gazeY
        switch wearer.outfit.eyewear {
        case .none: break
        case .sunglasses where claude:
            // They slide down the nose when the eyes behind them have something to say.
            let down = pose.eyes == .wide || pose.eyes == .pleading ? 3 : 0
            c.fill(cx - 9, y + down, 18, 1, 0x1B1E26)
            for x in [cx - 8, cx + 2] {
                c.fill(x, y + down, 6, 3, 0x262B38); c.fill(x + 1, y + 3 + down, 4, 1, 0x262B38)
                c.set(x + 1 + max(0, pose.gazeX), y + 1 + down, 0x8FA2C4); c.set(x + 2 + max(0, pose.gazeX), y + down, 0x8FA2C4)
            }
        case .sunglasses:
            // Pushed up above the screen, so the face stays readable.
            c.fill(cx - 7, y - 3, 14, 1, 0x1B1E26)
            for x in [cx - 7, cx + 1] { c.fill(x, y - 3, 6, 2, 0x262B38); c.fill(x + 1, y - 1, 4, 1, 0x262B38); c.set(x + 1, y - 2, 0x8FA2C4) }
        case .monocle:
            let x = claude ? cx + 2 : cx - 7 + pose.gazeX, top = y - 1, w = claude ? 6 : 8, h = claude ? 6 : 10
            c.fill(x + 1, top, w - 2, 1, 0xF6CF5E); c.fill(x + 1, top + h - 1, w - 2, 1, 0xC79632)
            c.fill(x, top + 1, 1, h - 2, 0xF6CF5E); c.fill(x + w - 1, top + 1, 1, h - 2, 0xC79632)
            c.set(x + w - 1, top + h, 0xC79632); c.set(x + w, top + h + 1, 0xC79632)
        }
    }

    // MARK: Props

    private static func behind(_ c: inout PixelGrid, _ prop: MascotProp, _ b: Body, _ wearer: MascotWearer) {
        switch prop {
        case .thought(let dots):
            // A thought: two bubbles rising from the head into a small cloud with dots.
            c.fill(33, 13, 2, 2, 0x4A505E); c.fill(35, 9, 3, 3, 0x4A505E)
            c.fill(31, 2, 10, 6, 0x4A505E); c.fill(30, 3, 12, 4, 0x4A505E); c.fill(32, 1, 5, 1, 0x4A505E); c.fill(32, 2, 5, 1, 0x5E6575)
            for i in 0..<3 { c.fill(32 + i * 3, 4, 2, 2, i < dots ? 0xF2F4F8 : 0x343944) }
        case .gears(let n):
            gear(&c, 38, 17, 6, n, Tones(light: 0xC3CAD6, base: 0x99A2B1, shade: 0x727B8A, deep: 0x535A67))
            gear(&c, 45, 25, 4, -n + 1, Tones(light: 0xF0C27A, base: 0xD39A4A, shade: 0xA87432, deep: 0x7A5222))
        case .page(let written):
            c.fill(32, 9, 15, 20, 0x3B414D); c.fill(33, 10, 13, 18, 0x20242C); c.fill(33, 10, 13, 2, 0x2C313B)
            c.set(34, 11, 0xE05A4F); c.set(36, 11, 0xE8B84A); c.set(38, 11, 0x5DBB63)
            // Six lines of code, eight pixels each; the one being written is green.
            let inks: [UInt32] = [0x8E9BB3, 0x5BD16B, 0x5BD16B, 0x8E9BB3, 0x5BD16B, 0x5BD16B], indents = [0, 2, 2, 0, 1, 1]
            for line in 0..<6 {
                let n = max(0, min(8 - indents[line], written - line * 8))
                if n > 0 { c.fill(35 + indents[line], 14 + line * 2, n, 1, inks[line]) }
            }
        case .board(let done, let pop):
            c.fill(31, 8, 15, 21, 0x7A5638); c.fill(32, 9, 13, 19, 0xF3EFE4); c.fill(36, 7, 5, 2, 0x9AA3B1); c.fill(37, 6, 3, 1, 0xC3CAD6)
            for row in 0..<3 {
                let y = 12 + row * 5
                c.fill(33, y, 3, 3, 0xC9C2B0); c.fill(34, y + 1, 1, 1, 0xF3EFE4)
                c.fill(38, y + 1, row == 1 ? 4 : 6, 1, row < done ? 0xB9B2A2 : 0x6D6A63)
                if row < done { c.rows(["....#", "...#.", "#.#..", ".#..."], 32, y - 1 - (pop && row == done - 1 ? 1 : 0), ["#": 0x2FA84A]) }
            }
        case .buddy(let x, let lift, let blink): buddy(&c, x, lift, blink, wearer)
        case .plug(let gap):
            // A socket on a stand, with a light that turns green when the plug is in.
            c.fill(41, 14, 7, 11, 0x5B6371); c.fill(41, 14, 7, 1, 0x8790A0); c.fill(41, 24, 7, 1, 0x3D434E); c.fill(43, 25, 3, 5, 0x3D434E)
            c.fill(41, 18, 2, 1, 0x15181E); c.fill(41, 21, 2, 1, 0x15181E); c.set(45, 16, gap == 0 ? green : 0xB5423C); if gap == 0 { c.set(46, 16, green, 0.5) }
        case .confetti(let n):
            // Thrown up with the jump, then falling, a little further out with every frame.
            let paper: [UInt32] = [0xF2C94C, 0x5AB0E8, 0xE86FA0, 0x7BC86C, 0x8E7CE0, 0xF7F8FA]
            for i in 0..<14 {
                let side = i % 2 == 0 ? -1.0 : 1.0, out = 6 + Double(i / 2) * 2.3, t = Double(n) / 8
                let x = 25 + side * (out * min(1, 0.45 + t * 0.5)), rise = 13 + Double((i * 5) % 7), y = 18 - rise * 4 * t * (1 - t * 0.78) * 0.62 + 20 * t * t * 0.5
                if Int(y) < ground { c.fill(Int(x), Int(y), (n + i) % 3 == 0 ? 1 : 2, (n + i) % 3 == 0 ? 2 : 1, paper[i % paper.count], n > 9 ? 0.55 : 1) }
            }
        default: break
        }
    }
    private static func gear(_ c: inout PixelGrid, _ cx: Int, _ cy: Int, _ r: Int, _ turn: Int, _ t: Tones) {
        let teeth = r > 5 ? 8.0 : 6.0, phase = Double(turn) / 4 * 2 * .pi / teeth
        for y in -r - 1...r + 1 {
            for x in -r - 1...r + 1 {
                let d = (Double(x * x + y * y)).squareRoot(), a = atan2(Double(y), Double(x)) + phase
                let edge = cos(a * teeth) > -0.15 ? Double(r) + 0.45 : Double(r) - 1.2
                guard d <= edge, d > (r > 5 ? 1.8 : 1.2) else { continue }
                c.set(cx + x, cy + y, d > Double(r) - 1.6 ? (y < 0 ? t.light : t.shade) : (x + y < 0 ? t.base : t.shade))
            }
        }
    }
    /// A small helper of the mascot, in a cap of the same colour.
    private static func buddy(_ c: inout PixelGrid, _ x: Int, _ lift: Int, _ blink: Bool, _ wearer: MascotWearer) {
        let t = wearer.provider == .claude ? claude : codex, hat = Tones.hat(hats[wearer.hat % hats.count]), y = ground - 9 - lift
        c.fill(x - 4, ground, 9 - min(3, lift), 1, 0x000000, 0.35)
        c.fill(x - 3, y + 7, 2, 2, t.deep); c.fill(x + 2, y + 7, 2, 2, t.deep)
        shape(&c, x - 5, y, 11, 8, t) { px, py in
            guard px >= 0, px < 11, py >= 0, py < 8 else { return false }
            let edge = min(py, 7 - py); return edge > 0 || (px >= 2 && px < 9)
        }
        if blink { c.fill(x - 3, y + 4, 2, 1, ink); c.fill(x + 2, y + 4, 2, 1, ink) } else { c.fill(x - 2, y + 3, 1, 3, ink); c.fill(x + 2, y + 3, 1, 3, ink) }
        c.fill(x - 3, y - 3, 6, 1, hat.light); c.fill(x - 4, y - 2, 8, 2, hat.base); c.fill(x - 4, y, 11, 1, hat.deep)
    }

    /// In front of the body, behind the hands.
    private static func front(_ c: inout PixelGrid, _ prop: MascotProp, _ b: Body, _ wearer: MascotWearer) {
        switch prop {
        case .laptop(let blink):
            c.fill(b.cx - 8, 23, 16, 6, 0x8C95A5); c.fill(b.cx - 7, 22, 14, 1, 0xC3CAD6); c.fill(b.cx - 8, 23, 1, 5, 0xAEB6C4)
            c.fill(b.cx + 7, 23, 1, 6, 0x687082); c.fill(b.cx - 10, 28, 20, 2, 0x5B6371); c.fill(b.cx - 10, 28, 20, 1, 0xAEB6C4)
            c.rows(["#...", ".#..", "#..."], b.cx - 4, 24, ["#": 0xF7F8FA]); if blink { c.fill(b.cx, 26, 3, 1, 0xF7F8FA) }
            // The light of the screen on whoever sits behind it.
            c.fill(b.cx - 6, 21, 12, 1, glow, 0.5)
        case .book(let turn):
            let x = b.cx - 11, y = 22
            c.fill(x, y + 1, 22, 8, 0x2E6BB8); c.fill(x, y + 8, 22, 1, 0x1F4C86)
            c.fill(x + 1, y, 10, 8, 0xF6F1E2); c.fill(x + 11, y, 10, 8, 0xEAE3CF); c.fill(x + 10, y + 1, 2, 7, 0xC9C0A6)
            for row in 0..<3 { c.fill(x + 2, y + 2 + row * 2, row == 1 ? 5 : 7, 1, 0xA8A08C); c.fill(x + 13, y + 2 + row * 2, row == 2 ? 4 : 6, 1, 0xA8A08C) }
            // A page on its way over: right, up, left.
            switch turn {
            case 1: c.fill(x + 13, y - 3, 6, 10, 0xFFFBEF); c.fill(x + 12, y - 1, 1, 9, 0xFFFBEF); c.fill(x + 18, y - 3, 1, 10, 0xD8CFB6)
            case 2: c.fill(x + 9, y - 6, 4, 14, 0xFFFBEF); c.fill(x + 12, y - 6, 1, 14, 0xD8CFB6)
            case 3: c.fill(x + 3, y - 3, 6, 10, 0xFFFBEF); c.fill(x + 9, y - 1, 1, 9, 0xD8CFB6)
            default: break
            }
        case .bowl(let x, let y):
            // Empty, tipped towards you so the bottom shows.
            c.rows(["..WWWWWWWWW..", ".WddddddddDw.", "WddddddddddDw", ".wwddddddDww.", ".BbwwwwwwwbB.", "..BbbbbbbbB..", "...BBBBBBB..."], b.cx + x - 6, b.middle + y - 3,
                   ["W": 0xF4F7FB, "w": 0xC6CFDD, "d": 0x22344F, "D": 0x35507A, "b": 0x5A97DE, "B": 0x3C6FB0])
        default: break
        }
    }

    /// Over everything: held tools and what flies.
    private static func above(_ c: inout PixelGrid, _ prop: MascotProp, _ b: Body, _ wearer: MascotWearer) {
        switch prop {
        case .pencil(let x, let y):
            // The point is at x, y; the shaft goes up and to the left, into the hand.
            c.set(x, y, 0x2B2B2B); c.set(x - 1, y - 1, 0xF1D9B0)
            for i in 2..<6 { c.set(x - i, y - i, 0xF2C94C); c.set(x - i + 1, y - i, 0xFFE28A); c.set(x - i, y - i + 1, 0xC79632) }
            c.fill(x - 7, y - 7, 2, 2, 0xE86FA0)
        case .glyph(let kind, let x, let y):
            let shapes = [["#..", ".#.", "#.."], ["..#", ".#.", "#.."], ["###"], ["#.#", "...", "#.#"], ["##.", "#..", "##."], [".##", "..#", ".##"]]
            c.rows(shapes[kind % shapes.count], x, y, ["#": y < 8 ? 0x3E8C6A : 0x6FE3A0])
        case .lens(let x, let y):
            // Glass with a grip; the eye behind it looks twice as large.
            let cx = b.cx + x, cy = b.middle + y
            for dy in -5...5 { for dx in -5...5 { let d = dx * dx + dy * dy; if d <= 14 { c.set(cx + dx, cy + dy, 0xCDEBFF, 0.45) } else if d <= 27 { c.set(cx + dx, cy + dy, dx + dy < 0 ? 0xE8ECF3 : 0x8790A0) } } }
            for i in 0..<5 { c.fill(cx + 4 + i, cy + 4 + i, 2, 2, i < 1 ? 0x8790A0 : 0x9A5B34) }
            let eyes = wearer.provider == .claude ? [b.cx - 5, b.cx + 5] : [b.cx - 4, b.cx + 4]
            if eyes.contains(where: { abs($0 - cx) < 3 }) {
                let claude = wearer.provider == .claude
                if !claude { c.fill(cx - 3, cy - 3, 7, 7, 0x131A2B) }
                c.fill(cx - 2, cy - 2, 4, 5, claude ? ink : glow); c.fill(cx - 2, cy - 2, 2, 2, 0xFFFFFF)
            }
            c.set(cx - 3, cy - 2, 0xFFFFFF); c.set(cx - 2, cy - 3, 0xFFFFFF)
        case .globe(let x, let y, let turn):
            let land = ["..##....##......", ".####..####...#.", ".####.######..##", "..##...####...#.", "...#....##......", "..##....##..#...", "..#......#......"]
            for dy in -5...5 {
                for dx in -5...5 where dx * dx + dy * dy <= 29 {
                    let row = min(6, max(0, (dy + 5) * 7 / 11)), column = ((dx + turn) % 16 + 16) % 16
                    let isLand = Array(land[row])[column] == "#", dark = dx + dy > 4
                    c.set(x + dx, y + dy, isLand ? (dark ? 0x3E8C4E : 0x68C46F) : (dark ? 0x2B65AD : 0x4A97E0))
                }
            }
            c.fill(x - 3, y - 4, 2, 1, 0xCFE8FF); c.set(x - 4, y - 3, 0xCFE8FF)
        case .plug(let gap):
            let x = 36 - gap
            c.fill(x - 1, 17, 4, 6, 0xF2F4F8); c.fill(x - 1, 17, 4, 1, 0xFFFFFF); c.fill(x - 1, 22, 4, 1, 0xB4BBC8)
            c.fill(x + 3, 18, 2, 1, 0xE0B84A); c.fill(x + 3, 21, 2, 1, 0xE0B84A)
            c.line(x - 2, 20, x - 5, 24, 0x8E96A5); c.line(x - 5, 24, x - 9, 28, 0x8E96A5)
        case .spark(let n):
            let far = 2 + n
            for (dx, dy) in [(0, -1), (-1, -1), (1, -1), (-1, 1), (0, 1)] { c.set(40 + dx * far, 19 + dy * far, 0xFFE98A); if n < 2 { c.set(40 + dx * (far - 1), 19 + dy * (far - 1), 0xFFFFFF) } }
        case .spoon(let x, let y, let tilt):
            let sx = b.cx + x, sy = b.middle + y
            c.line(sx, sy, sx + tilt, sy - 6, 0xC3CAD6); c.rows([".W.", "Www", "Wgw", "Www", ".w."], sx + tilt - 1, sy - 11, ["W": 0xFFFFFF, "w": 0xC3CAD6, "g": 0x8E98A8])
        case .ladle(let x, let y):
            // The same spoon, head down on the bowl.
            let sx = b.cx + x, sy = b.middle + y
            c.line(sx, sy, sx - 5, sy + 3, 0xC3CAD6); c.rows([".WW.", "Wwgw", ".ww."], sx - 9, sy + 2, ["W": 0xFFFFFF, "w": 0xC3CAD6, "g": 0x8E98A8])
        case .clang(let x, let y):
            let sx = b.cx + x, sy = b.middle + y
            c.set(sx - 2, sy - 2, 0xFFE98A); c.set(sx - 3, sy - 3, 0xFFE98A); c.set(sx + 2, sy - 2, 0xFFE98A); c.set(sx + 3, sy - 3, 0xFFE98A); c.fill(sx, sy - 4, 1, 2, 0xFFE98A)
        case .alert(let y):
            c.fill(35, y, 7, 9, 0xFFF3E6); c.fill(36, y - 1, 5, 11, 0xFFF3E6); c.set(35, y + 10, 0xFFF3E6); c.set(36, y + 10, 0xFFF3E6); c.set(34, y + 11, 0xFFF3E6)
            c.fill(38, y + 1, 1, 5, red); c.set(38, y + 7, red); c.fill(39, y + 1, 1, 5, red); c.set(39, y + 7, red)
        case .badge(let size):
            // The stamp of a finished turn: it lands large and settles.
            let r = [3, 6, 5][min(2, max(0, size))], cx = 41, cy = 16
            for dy in -r...r { for dx in -r...r where dx * dx + dy * dy <= r * r + 1 { c.set(cx + dx, cy + dy, dx * dx + dy * dy > (r - 1) * (r - 1) ? 0x2F9E48 : green) } }
            if size > 0 { c.rows(["......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."], cx - 3, cy - 3, ["#": 0xFFFFFF]) }
        case .star(let x, let y, let big):
            c.set(x, y, 0xFFFFFF); let far = big ? 2 : 1
            for i in 1...far { c.set(x + i, y, 0xFFE98A); c.set(x - i, y, 0xFFE98A); c.set(x, y + i, 0xFFE98A); c.set(x, y - i, 0xFFE98A) }
        case .sweat(let x, let y): c.rows(["..b..", "..b..", ".bbb.", "wbbbd", "wbbbd", ".bdd."], x - 2, y - 1, ["b": 0x6FC3F5, "w": 0xDDF3FF, "d": 0x4A97E0])
        case .zed(let x, let y, let big):
            if big { c.rows(["#####", "...#.", "..#..", ".#...", "#####"], x, y, ["#": 0x858D9B]) } else { c.rows(["###", ".#.", "###"], x, y, ["#": 0x666D79]) }
        case .question(let x, let y): c.rows([".####.", "##..##", "....##", "...##.", "..##..", "......", "..##.."], x, y, ["#": 0x858D9B])
        case .puff(let x, let y, let size):
            c.fill(x - size, y - size / 2, size * 2, max(1, size), 0x5E6575, 0.8); c.fill(x - size + 1, y - size / 2 - 1, max(1, size * 2 - 2), 1, 0x7A8292, 0.8)
        default: break
        }
    }
}

// MARK: - Pictures kept

/// Pictures of poses, made on first use: an animation repeats the same few, so a frame only swaps a ready image.
/// Main thread only, like the views.
enum MascotCache {
    private struct Key: Hashable { var wearer: MascotWearer; var pose: MascotPose }
    private static var images: [Key: CGImage] = [:]
    static func image(_ wearer: MascotWearer, _ pose: MascotPose) -> CGImage {
        let key = Key(wearer: wearer, pose: pose)
        if let image = images[key] { return image }
        // 16 sessions with every animation stay far below this; start again rather than grow without end.
        if images.count > 3000 { images = [:] }
        let image = Mascot.draw(wearer, pose).image()
        images[key] = image
        return image
    }
}
