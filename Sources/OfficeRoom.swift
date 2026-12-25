import CoreGraphics
import Foundation

// The Office's rooms and furniture, drawn like its people: four tones of every material with the light from the upper left,
// grain and weave, and a shadow where a thing meets the floor. The room is one picture per sky; furniture people sit behind is
// separate. Where everything stands is in Office.swift; the people are in OfficePeople.swift.

extension Tones {
    /// `share` 0...1 of the way from one colour to another.
    static func mix(_ a: UInt32, _ b: UInt32, _ share: Double) -> UInt32 {
        func c(_ shift: UInt32) -> UInt32 {
            let from = Double(a >> shift & 0xFF), to = Double(b >> shift & 0xFF)
            return UInt32((from + (to - from) * share).rounded())
        }
        return c(16) << 16 | c(8) << 8 | c(0)
    }
}

/// The colours of the office, one set for all rooms: a warm loft.
enum OfficePalette {
    /// The tops of the walls, the wallpaper, and the painted wood of frames, doors and skirting.
    static let cap = Tones(light: 0x7A5560, base: 0x543845, shade: 0x422B38, deep: 0x2C1C28)
    static let wall = Tones(light: 0xF2DFB8, base: 0xE2C795, shade: 0xC4A172, deep: 0x94704F)
    static let trim = Tones(light: 0xFFF3DA, base: 0xEAD3AC, shade: 0xB78F67, deep: 0x7A5542)
    /// Floors: boards in the boss's office and the lounge, tiles in the corridor, carpet at the desks and in the meeting room.
    static let boards = Tones(light: 0x9C6240, base: 0x7F4B33, shade: 0x683A2B, deep: 0x4A2824)
    static let tiles = Tones(light: 0x638380, base: 0x456463, shade: 0x375254, deep: 0x283D44)
    static let carpet = Tones(light: 0x43737A, base: 0x315A63, shade: 0x274852, deep: 0x1B333E)
    static let rug = Tones(light: 0x3F9490, base: 0x2A7078, shade: 0x205560, deep: 0x163B48), pattern: UInt32 = 0xF0C46C
    /// Furniture: honey desks and benches, the dark wood of the boss and the meeting table, office chairs, the sofa, curtains.
    static let desk = Tones(light: 0xF0BF7C, base: 0xD0955A, shade: 0xA36A3E, deep: 0x6B4030)
    static let dark = Tones(light: 0xB06A48, base: 0x86452F, shade: 0x632F27, deep: 0x40201F)
    static let chair = Tones(light: 0x7FA3DC, base: 0x4F72B0, shade: 0x385388, deep: 0x26375E)
    static let sofa = Tones(light: 0x6A8CC8, base: 0x405C96, shade: 0x2F4475, deep: 0x1F2D52)
    static let curtain = Tones(light: 0x5CC0AE, base: 0x35958A, shade: 0x26716F, deep: 0x1A4D52)
    /// Accents: metal, brass, leaves, clay, plum and coral.
    static let steel = Tones(light: 0xC3CCDA, base: 0x8A95A8, shade: 0x5D677C, deep: 0x373E52)
    static let gold = Tones(light: 0xFFE48E, base: 0xE0B044, shade: 0xA87830, deep: 0x6E4A24)
    static let leaf = Tones(light: 0x9CDD6E, base: 0x55AF55, shade: 0x34804B, deep: 0x205640)
    static let clay = Tones(light: 0xF09A68, base: 0xC9683F, shade: 0x994730, deep: 0x662C28)
    static let plum = Tones(light: 0xB48AE0, base: 0x7E58B4, shade: 0x5C3E8C, deep: 0x3C2862)
    static let coral = Tones(light: 0xFF9C84, base: 0xE8604C, shade: 0xA83A3C, deep: 0x6E2430)
    static let sheet: UInt32 = 0xFBF7EA, sheetShade: UInt32 = 0xD3CDBF, ink: UInt32 = 0x232838
}

extension PixelGrid {
    /// A block of one material: a lit top edge, a shaded right side, a dark bottom.
    mutating func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: Tones) {
        fill(x, y, w, h, t.base); fill(x, y, w, 1, t.light); fill(x + w - 1, y + 1, 1, h - 1, t.shade); fill(x, y + h - 1, w, 1, t.deep)
    }
    /// The shadow of a thing on the floor, softer at its lower edge.
    mutating func shadow(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        fill(x, y, w, h - 1, 0x0A0614, 0.3); fill(x + 1, y + h - 1, w - 2, 1, 0x0A0614, 0.16)
    }
    /// Rows of marks in four tones: L, b, s, d from lit to dark; `more` adds other marks.
    mutating func tones(_ rows: [String], _ x: Int, _ y: Int, _ t: Tones, _ more: [Character: UInt32] = [:]) {
        self.rows(rows, x, y, more.merging(["L": t.light, "b": t.base, "s": t.shade, "d": t.deep]) { a, _ in a })
    }
}

extension OfficeArt {
    private typealias P = OfficePalette
    private static func chance(_ x: Int, _ y: Int, _ seed: Int) -> Double { OfficePeople.scatter(x, y, seed) }

    // MARK: The room, drawn once per sky

    static func room(hour: Int) -> CGImage {
        OfficeSprites.keep("room|\(skyName(hour))") { drawRoom(skyName(hour)).image() }
    }
    static func skyName(_ hour: Int) -> String {
        switch hour { case 6..<8: return "dawn"; case 8..<17: return "day"; case 17..<20: return "dusk"; default: return "night" }
    }
    private static func drawRoom(_ sky: String) -> PixelGrid {
        var c = PixelGrid(Int(OfficePlan.width), Int(OfficePlan.height))
        c.fill(0, 0, 240, 192, void)
        // Floors.
        boards(&c, 3, 22, 63, 64, P.boards); carpet(&c, 69, 22, 100, 64, P.carpet); boards(&c, 172, 22, 65, 64, P.boards)
        carpet(&c, 3, 116, 237, 74, P.carpet); tiles(&c, 3, 92, 234, 24, P.tiles)
        rug(&c, 8, 64, 50, 20, P.rug, P.pattern)
        rug(&c, 194, 50, 42, 22, P.rug, P.pattern)
        // Windows let the sky in: a patch of its light on the floor under each.
        for (x, w) in windows { sunlight(&c, x, 23, w, sky) }

        // The north wall.
        for (x, w) in [(3, 63), (69, 100), (172, 65)] { wallpaper(&c, x, w) }
        for (x, w) in windows { window(&c, x, 6, w, sky) }
        bookshelf(&c, 4, 4)
        screen(&c, 100, 5)
        // Walls between the rooms and above the corridor, with three doors; outer walls with the entrance on the right.
        c.fill(0, 0, 240, 3, P.cap.base); c.fill(0, 2, 240, 1, P.cap.light)
        for x in [66, 169] { c.fill(x, 3, 3, 84, P.cap.base); c.fill(x, 3, 1, 84, P.cap.light); c.fill(x + 2, 3, 1, 84, P.cap.shade); c.fill(x + 3, 22, 2, 64, 0x0A0614, 0.2) }
        c.fill(0, 85, 240, 1, P.cap.shade); c.fill(0, 86, 240, 1, P.cap.light); c.fill(0, 87, 240, 1, P.cap.base)
        c.fill(0, 88, 240, 3, P.wall.base); c.fill(0, 88, 240, 1, P.wall.shade); c.fill(0, 91, 240, 1, P.trim.shade)
        c.shadow(3, 92, 234, 3)
        for door in [46, 104, 178] {
            tiles(&c, door, 85, 16, 8, P.tiles)
            c.fill(door, 85, 16, 1, 0x0A0614, 0.25)
            for x in [door - 2, door + 16] { c.fill(x, 85, 2, 8, P.trim.base); c.fill(x, 85, 1, 8, P.trim.light); c.fill(x, 92, 2, 1, P.trim.deep) }
        }
        c.fill(0, 0, 3, 192, P.cap.base); c.fill(2, 3, 1, 187, P.cap.shade); c.fill(3, 22, 1, 168, 0x0A0614, 0.2)
        c.fill(237, 0, 3, 172, P.cap.base); c.fill(237, 3, 1, 169, P.cap.light); c.fill(237, 190, 3, 2, P.cap.base)
        c.fill(0, 190, 240, 2, P.cap.base); c.fill(0, 190, 240, 1, P.cap.light)

        // The boss's office: a high-backed chair, a lamp and a tall plant.
        c.shadow(13, 62, 36, 3)
        bossChair(&c, 21, 37)
        lamp(&c, 4, 25, lit: sky == "night" || sky == "dusk")
        plant(&c, 54, 23)
        // The corridor.
        whiteboard(&c, 128, 92)
        bench(&c, 5, 93, 42); bench(&c, 65, 93, 28)
        // The lounge.
        coffeeCounter(&c, 172, 24); waterCooler(&c, 173, 50)
        picture(&c, 181, 6)
        sofa(&c, 194, 28)
        beanBag(&c, 199, 73, P.gold); beanBag(&c, 221, 73, P.plum)
        // By the entrance, and green in the corners.
        doormat(&c, 224, 175, 13, 14)
        plant(&c, 223, 89); pot(&c, 3, 147)
        // Chairs behind the people at the desks and the far side of the meeting table, and the shadows of the desks.
        for d in 0..<OfficePlan.desks {
            let seat = OfficePlan.seat(d), x = Int(seat.x), y = Int(seat.y)
            c.shadow(x - 11, y + 5, 23, 4)
            chair(&c, x - 6, y - 13)
        }
        c.shadow(83, 63, 76, 4)
        for x in OfficePlan.meetingX { chair(&c, Int(x) - 6, 41); c.shadow(Int(x) - 5, 73, 13, 4) }
        return c
    }
    private static let windows = [(22, 24), (76, 20), (142, 20), (198, 32)]

    /// Boards five pixels wide, each a little lighter or darker than the next, with grain and staggered joints.
    private static func boards(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: Tones) {
        let seam = Tones.mix(t.shade, t.deep, 0.2), joint = Tones.mix(t.base, t.shade, 0.9)
        for row in 0..<(h + 4) / 5 {
            var left = -Int(chance(row, 0, 5) * 34), board = 0
            while left < w {
                let length = 27 + Int(chance(row, board, 9) * 18), mood = chance(row, board, 3)
                let base = mood < 0.3 ? Tones.mix(t.base, t.shade, 0.45) : mood > 0.72 ? Tones.mix(t.base, t.light, 0.3) : t.base
                for dy in 0..<5 where row * 5 + dy < h {
                    for px in max(0, left)..<max(0, min(w, left + length)) {
                        let grain = dy > 0 && chance((px - left) / 6, row * 5 + dy, board + 1) < 0.2
                        let tone = dy == 4 ? seam : px == left ? joint : dy == 0 ? Tones.mix(base, t.light, 0.28) : grain ? Tones.mix(base, t.shade, 0.4) : base
                        c.set(x + px, y + row * 5 + dy, tone)
                    }
                    if dy == 2, left + 2 >= 0, left + 2 < w { c.set(x + left + 2, y + row * 5 + dy, seam) }
                }
                left += length; board += 1
            }
        }
    }
    /// Carpet tiles of twelve pixels, woven: a soft chequer with threads that catch the light.
    private static func carpet(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: Tones) {
        for py in y..<y + h {
            for px in x..<x + w {
                let tint = (px / 12 + py / 12) % 2 == 0 ? t.base : Tones.mix(t.base, t.shade, 0.35), thread = chance(px, py, 7)
                let seam = px % 12 == 0 || py % 12 == 0
                c.set(px, py, seam ? Tones.mix(tint, t.shade, 0.6) : thread < 0.06 ? Tones.mix(tint, t.light, 0.3) : thread > 0.93 ? Tones.mix(tint, t.shade, 0.5) : tint)
            }
        }
    }
    /// Polished tiles, wider than tall as the floor is seen at an angle: a lit edge, a grout line, here and there a reflection.
    private static func tiles(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: Tones) {
        for py in y..<y + h {
            for px in x..<x + w {
                let col = px / 12, row = (py - 92 + 8) / 8, dx = px % 12, dy = (py - 92 + 8) % 8
                let base = (col + row) % 2 == 0 ? t.base : Tones.mix(t.base, t.shade, 0.55)
                let shine = chance(col, row, 11) < 0.35 && (dx + dy == 8 || dx + dy == 9) && dy > 1 && dy < 6
                c.set(px, py, dx == 11 || dy == 7 ? Tones.mix(t.shade, t.deep, 0.35) : dx == 0 || dy == 0 ? Tones.mix(base, t.light, 0.5) : shine ? Tones.mix(base, t.light, 0.4) : base)
            }
        }
    }
    /// A woven rug: a dark hem, a band of the pattern's colour, diamonds along the middle and a fringe at both ends.
    private static func rug(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: Tones, _ pattern: UInt32) {
        c.fill(x + 1, y + h, w - 1, 1, 0x0A0614, 0.25)
        for dy in 1..<h - 1 where dy % 2 == 1 { c.set(x - 1, y + dy, Tones.mix(pattern, t.light, 0.3)); c.set(x + w, y + dy, Tones.mix(pattern, t.shade, 0.4)) }
        for dy in 0..<h {
            for dx in 0..<w {
                let edge = min(dx, dy, w - 1 - dx, h - 1 - dy)
                let weave = (dx + dy) % 2 == 0 ? t.base : Tones.mix(t.base, t.shade, 0.35)
                c.set(x + dx, y + dy, edge == 0 ? t.deep : edge == 1 ? t.light : edge == 2 ? Tones.mix(pattern, t.base, 0.25) : edge == 3 ? t.shade : weave)
            }
        }
        let middle = y + h / 2, count = (w - 12) / 10, start = x + (w - (count * 10 - 1)) / 2
        for i in 0..<count {
            let cx = start + i * 10 + 4
            for d in -4...4 {
                let half = 4 - abs(d)
                c.set(cx + d, middle - half, t.light); c.set(cx + d, middle + half, t.shade)
            }
            c.fill(cx - 1, middle, 3, 1, pattern); c.fill(cx, middle - 1, 1, 3, pattern)
        }
    }

    // MARK: Walls and windows

    /// The wall behind a room: striped paper with a small pattern, a shadow under the ceiling, painted panels and a skirting board.
    private static func wallpaper(_ c: inout PixelGrid, _ x: Int, _ w: Int) {
        let t = P.wall, trim = P.trim
        c.fill(x, 3, w, 11, t.base)
        for i in stride(from: 2, to: w, by: 6) {
            c.fill(x + i, 3, min(3, w - i), 11, Tones.mix(t.base, t.light, 0.55))
            for y in [6, 11] where i + 1 < w { c.set(x + i + 1, y, t.shade) }
        }
        c.fill(x, 3, w, 1, t.deep); c.fill(x, 4, w, 1, Tones.mix(t.shade, t.base, 0.4))
        // Panels.
        c.fill(x, 14, w, 1, trim.light); c.fill(x, 15, w, 4, trim.base); c.fill(x, 18, w, 1, trim.shade)
        for i in stride(from: 1, to: w - 7, by: 9) { c.fill(x + i, 15, 7, 1, trim.shade); c.fill(x + i, 16, 1, 2, trim.shade); c.fill(x + i + 6, 16, 1, 2, trim.light) }
        c.fill(x, 19, w, 1, trim.light); c.fill(x, 20, w, 1, trim.base); c.fill(x, 21, w, 1, trim.deep)
        c.shadow(x, 22, w, 3)
    }
    /// Colours of the sky from the top of the window down, and what stands against it.
    private static func skyTones(_ sky: String) -> (bands: [UInt32], city: UInt32, near: UInt32) {
        switch sky {
        case "dawn": return ([0x8FA6E0, 0xD9A9CF, 0xFFB99A, 0xFFDDA0], 0xB07FA6, 0x7C5A8C)
        case "day": return ([0x4FA8EE, 0x74C0F6, 0x9CD8FA, 0xC9EEFC], 0x7FB6D8, 0x4F9A78)
        case "dusk": return ([0x4B3F8C, 0x9A4F9E, 0xE8697F, 0xFFAF66], 0x5C3A78, 0x3B2559)
        default: return ([0x0E1433, 0x172050, 0x222F6B, 0x34458A], 0x1A2350, 0x10163A)
        }
    }
    private static func window(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ sky: String) {
        let trim = P.trim, h = 9, tones = skyTones(sky), night = sky == "night"
        c.fill(x - 2, y - 2, w + 4, h + 4, trim.deep)
        c.fill(x - 1, y - 1, w + 2, h + 2, trim.base); c.fill(x - 1, y - 1, w + 2, 1, trim.light); c.fill(x - 1, y - 1, 1, h + 2, trim.light)
        // The sky in bands, dithered where they meet.
        for dy in 0..<h {
            for dx in 0..<w {
                let level = Double(dy) / Double(h - 1) * 3, band = min(2, Int(level)), rest = level - Double(band)
                c.set(x + dx, y + dy, tones.bands[rest > ((dx + dy) % 2 == 0 ? 0.35 : 0.75) ? band + 1 : band])
            }
        }
        switch sky {
        case "night":
            for i in 0..<w / 4 { c.set(x + 1 + i * 4 + Int(chance(i, x, 2) * 3), y + Int(chance(i, x, 4) * 4), i % 3 == 0 ? 0xFFFFFF : 0x9FB2E8) }
            c.fill(x + w - 7, y + 1, 3, 3, 0xF6EFC8); c.set(x + w - 7, y + 1, tones.bands[0]); c.set(x + w - 6, y + 2, 0xD9CD9A)
        case "day":
            c.fill(x + 3, y + 3, 6, 1, 0xFFFFFF); c.fill(x + 4, y + 2, 3, 1, 0xFFFFFF); c.fill(x + 3, y + 4, 5, 1, 0xE0F2FC)
            c.fill(x + w - 8, y + 1, 4, 1, 0xFFFFFF); c.fill(x + w - 9, y + 2, 6, 1, 0xEAF7FE)
        default:
            c.fill(x + w / 2 + 3, y + 4, 4, 4, 0xFFF0B8); c.fill(x + w / 2 + 4, y + 3, 2, 1, 0xFFE08A); c.fill(x + 2, y + 2, 6, 1, 0xFFD3C0); c.fill(x + 4, y + 3, 7, 1, 0xF4A8A8)
        }
        // The city, and trees nearer by.
        var left = 0, house = 0
        while left < w {
            let wide = 3 + Int(chance(house, x, 6) * 3), tall = 2 + Int(chance(house, x, 8) * 3)
            c.fill(x + left, y + h - tall, min(wide, w - left), tall, tones.city)
            if night || sky == "dusk" { for i in 0..<2 where tall > 1 + i && chance(house, i, 12) < 0.7 && left + 1 + i < w { c.set(x + left + 1 + i, y + h - tall + 1 + i % 2, 0xFFD36B) } }
            left += wide + (house % 3 == 2 ? 2 : 0); house += 1
        }
        for i in 0..<w where chance(i / 3, x, 14) < 0.6 { c.set(x + i, y + h - 1, tones.near) }
        // Glass: a slanting glint, the bar in the middle, a sill that catches the light.
        for i in 0..<5 { c.set(x + w / 2 - 3 - i, y + 1 + i, 0xFFFFFF, 0.28); c.set(x + w / 2 - 4 - i, y + 1 + i, 0xFFFFFF, 0.28) }
        c.fill(x + w / 2 - 1, y, 1, h, trim.light); c.fill(x + w / 2, y, 1, h, trim.shade)
        c.fill(x - 3, y + h + 1, w + 6, 1, trim.light); c.fill(x - 3, y + h + 2, w + 6, 1, trim.shade)
        c.fill(x - 2, y + h + 3, w + 4, 1, 0x0A0614, 0.2)
        // Curtains, gathered at both sides.
        for (cx, folds) in [(x - 3, "Lbs"), (x + w, "Lbs")] {
            for dy in -3..<h - 1 + 1 { c.tones([folds], cx, y + dy, P.curtain) }
            c.tones(["sdd"], cx, y + 5, P.curtain)
        }
        c.fill(x - 4, y - 3, w + 8, 1, trim.deep); c.set(x - 4, y - 3, trim.light); c.set(x + w + 3, y - 3, trim.light)
    }
    /// The window's light on the floor: slanting, fading into the room, with the shadow of the bar across it.
    private static func sunlight(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ sky: String) {
        let light: (UInt32, Double)
        switch sky {
        case "dawn": light = (0xFFC79A, 0.26)
        case "day": light = (0xFFF3C4, 0.26)
        case "dusk": light = (0xFF8E5E, 0.26)
        default: light = (0x86A6FF, 0.14)
        }
        for dy in 0..<15 {
            for dx in 0..<w where abs(dx - w / 2) > 0 { c.set(x + dx + dy / 2, y + dy, light.0, light.1 * (1 - Double(dy) / 19)) }
        }
    }

    // MARK: Things nobody walks behind

    private static func bookshelf(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        let t = P.dark
        c.fill(x + 1, y + 18, 13, 2, 0x0A0614, 0.25)
        c.fill(x, y, 13, 18, t.base); c.fill(x, y, 13, 1, t.light); c.fill(x, y, 1, 18, t.light); c.fill(x + 12, y + 1, 1, 17, t.shade); c.fill(x, y + 17, 13, 1, t.deep)
        let spines: [(UInt32, UInt32)] = [(0xE8604C, 0xA83A3C), (0x4F9BE0, 0x2F66A8), (0xF2C94C, 0xB98A2E), (0x63B96A, 0x3B8050), (0xA678D8, 0x6E4AA0), (0xF3EBD8, 0xBFB29C)]
        for shelf in 0..<3 {
            let top = y + 2 + shelf * 5
            c.fill(x + 1, top - 1, 11, 5, t.deep); c.fill(x + 1, top + 3, 11, 1, t.light)
            var dx = 1, book = shelf * 2
            while dx < 11 {
                if shelf == 1 && dx == 7 { c.fill(x + dx + 1, top + 1, 3, 2, P.clay.base); c.fill(x + dx + 1, top - 1, 3, 2, P.leaf.base); c.set(x + dx + 1, top - 1, P.leaf.light); dx = 11; continue }
                let spine = spines[book % spines.count], wide = book % 3 == 0 ? 2 : 1, tall = chance(book, shelf, 21) < 0.4 ? 3 : 4
                c.fill(x + dx, top + 3 - tall, wide, tall, spine.0); c.fill(x + dx + wide - 1, top + 2, 1, 1, spine.1); if wide == 2 { c.fill(x + dx + 1, top + 3 - tall, 1, tall, spine.1) }
                dx += wide; book += 1
            }
        }
    }
    private static func bossChair(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        let t = P.rug
        c.shadow(x + 1, y + 15, 17, 4)
        c.tones(["...LLLLLLLLLLLL...", "..LbbbbbbbbbbbbS..", ".LbbbbbbbbbbbbbsS.", ".LbbdbbbdbbbdbbsS.", ".LbbbbbbbbbbbbbsS.", ".LbbbbdbbbdbbbbsS.", ".LbbbbbbbbbbbbbsS.", ".LbbdbbbdbbbdbbsS.",
                 "LLbbbbbbbbbbbbbsSS", "LbbbbbbbbbbbbbbssS", "LbbbbbbbbbbbbbbssS", "LbbbbbbbbbbbbbbssS", "bbsbbbbbbbbbbbsssd", "bssssssssssssssssd", ".dddddddddddddddd."], x, y, t, ["S": t.shade])
    }
    /// A standing lamp; after sunset it lights the corner.
    private static func lamp(_ c: inout PixelGrid, _ x: Int, _ y: Int, lit: Bool) {
        c.shadow(x, y + 21, 9, 3)
        if lit {
            for dy in -6..<30 { for dx in -8..<22 {
                let d = (Double(dx - 4) * Double(dx - 4) / 1.4 + Double(dy - 6) * Double(dy - 6) / 2.2).squareRoot()
                if d < 12, x + dx >= 3, y + dy >= 22 { c.set(x + dx, y + dy, 0xFFD27A, d < 5 ? 0.3 : d < 8.5 ? 0.2 : 0.1) }
            } }
        }
        let shade = lit ? Tones(light: 0xFFF6CF, base: 0xFFE08A, shade: 0xF2B451, deep: 0xC07F3A) : Tones(light: 0xFFF1D6, base: 0xEBD3A6, shade: 0xC2A078, deep: 0x8E6E58)
        c.tones(["..LLbb...", ".LLbbbs..", ".LbbbbsS.", "LLbbbbssS", "dddddddd."], x, y, shade, ["S": shade.shade])
        c.fill(x + 4, y + 5, 1, 16, P.steel.shade); c.fill(x + 3, y + 5, 1, 16, P.steel.light)
        c.fill(x + 1, y + 20, 6, 1, P.steel.light); c.fill(x + 1, y + 21, 6, 1, P.steel.deep)
    }
    static func plant(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.shadow(x + 2, y + 14, 9, 3)
        c.tones(["....LL..L..", ".LL.LbsLbs.", "LbbsLbsbbs.", ".sbbsbsbs..", "LL.sbsbsLLs", "bbbLsbsLbbs", ".dsbbsbbsd.", "..LLbsbbsL.", ".Lbbsdsbbbs", ".bsd.b..dsd", ".....d....."], x, y, P.leaf)
        c.tones([".LLbbbs.", ".dddddd.", "..Lbbs..", "..Lbbs..", "..bbss..", "...dd..."], x + 1, y + 10, P.clay)
    }
    /// A small plant in a pot, 7 × 11.
    private static func pot(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.shadow(x + 1, y + 9, 7, 3)
        c.tones(["..L.L..", ".Lb.bL.", "LbsLsbs", ".sbbbs.", "Lbsbsbs", ".dsbsd."], x, y, P.leaf)
        c.tones([".LLbbs.", ".ddddd.", "..Lbs..", "..Lbs..", "..ddd.."], x, y + 6, P.clay)
    }
    private static func bench(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int) {
        let wood = P.desk, soft = P.chair, seats = w / 14
        c.shadow(x, y + 6, w + 1, 3)
        for leg in [x + 1, x + w - 3] { c.fill(leg, y + 5, 2, 3, wood.shade); c.fill(leg, y + 5, 1, 3, wood.base); c.fill(leg, y + 7, 2, 1, wood.deep) }
        c.fill(x, y, w, 1, wood.light); c.fill(x, y + 1, w, 1, wood.shade)
        c.fill(x, y + 5, w, 1, wood.base); c.fill(x, y + 6, w, 1, wood.deep)
        for i in 0..<seats {
            let left = x + i * 14 + (i == 0 ? 1 : 0), wide = 14 - (i == 0 ? 1 : 0) - (i == seats - 1 ? 1 : 0)
            c.fill(left, y + 1, wide - 1, 4, soft.base); c.fill(left, y + 1, wide - 1, 1, soft.light); c.fill(left, y + 4, wide - 1, 1, soft.shade); c.fill(left + wide - 1, y + 1, 1, 4, soft.deep)
        }
    }

    // MARK: Furniture people sit at or walk past

    /// An office chair from the front: a padded back and two arms, 12 × 10.
    static func chair(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.tones(["..LLLLLLLL..", ".LbbbbbbbbS.", ".LbbbbbbbbS.", ".LbbbbbbbbS.", "LLbbbbbbbbSS", "LbbbssssbbsS", "LbbbbbbbbbsS", "bssssssssssd", ".dddddddddd.", "...d.dd.d..."], x, y, P.chair, ["S": P.chair.shade])
    }
    static func chair() -> CGImage { OfficeSprites.keep("chair") { var c = PixelGrid(12, 10); chair(&c, 0, 0); return c.image() } }

    /// A desk with its laptop, lid towards you: 22 × 12, drawn 6 pixels above the feet of the person at it.
    /// `glow` is 0 with the laptop off; 1 and 2 are its flicker while someone types. Every desk has its own things on it.
    static func desk(_ index: Int, glow: Int) -> CGImage {
        OfficeSprites.keep("desk|\(index)|\(glow)") {
            var c = PixelGrid(22, 12)
            let t = P.desk, on = glow > 0
            // The top with its grain and a lit front lip, then drawers either side of the knees.
            c.fill(0, 2, 22, 5, t.base); c.fill(0, 2, 22, 1, t.light)
            for px in 0..<22 { for y in 3..<6 where chance(px / 4, y, index + 30) < 0.22 { c.set(px, y, Tones.mix(t.base, t.shade, 0.4)) } }
            c.fill(0, 6, 22, 1, t.light); c.fill(0, 7, 22, 1, t.deep)
            c.fill(0, 8, 22, 4, t.shade); c.fill(8, 8, 6, 4, t.deep); c.fill(0, 11, 22, 1, t.deep)
            for x in [1, 15] { c.fill(x, 8, 6, 1, Tones.mix(t.shade, t.base, 0.7)); c.fill(x, 10, 6, 1, Tones.mix(t.shade, t.deep, 0.5)); c.fill(x + 2, 9, 2, 1, P.steel.light) }
            // The laptop lid from behind; a lit screen spills over its edge and onto the desk.
            if on {
                let reach = glow == 2 ? 5 : 6
                c.fill(reach, 2, 22 - reach * 2, 1, Tones.mix(t.light, 0xBFF4FF, glow == 2 ? 0.75 : 0.55)); c.fill(reach + 1, 3, 20 - reach * 2, 1, Tones.mix(t.base, 0x9FE6FF, glow == 2 ? 0.5 : 0.35))
                c.fill(reach + 2, 4, 18 - reach * 2, 1, Tones.mix(t.base, 0x9FE6FF, 0.18))
            }
            c.fill(8, 0, 6, 2, on ? P.steel.base : P.steel.shade); c.fill(8, 0, 6, 1, glow == 2 ? 0xE4FBFF : on ? 0xA6EAFF : P.steel.base); c.fill(13, 1, 1, 1, P.steel.deep)
            c.fill(8, 2, 6, 1, P.steel.deep); if on { c.fill(10, 1, 2, 1, 0xF4FAFF) }
            thing(&c, 0, index * 5 % 9); thing(&c, 16, (index * 7 + 4) % 9)
            return c.image()
        }
    }
    /// Something on a desk: up to 6 × 7, standing on the wood.
    private static func thing(_ c: inout PixelGrid, _ x: Int, _ kind: Int) {
        let paint: [Character: UInt32] = ["W": P.sheet, "w": P.sheetShade, "r": 0xE8604C, "R": 0xA83A3C, "y": 0xF7D35E, "Y": 0xBE8C30, "u": 0x5AA6EA, "U": 0x3068AC, "k": 0x2B2F3E, "K": 0x555D73,
                                          "p": 0xF2A0B8, "o": P.clay.base, "O": P.clay.shade]
        let rows: [String]
        switch kind {
        case 0: rows = ["......", "......", ".WWW..", ".rrrW.", ".RrrW.", ".wRR.."]
        case 1: rows = ["..L...", ".LbLs.", ".sbbs.", ".ooO..", ".oOO.."]
        case 2: rows = ["......", "......", "......", ".WWWW.", "WuuWw.", "wwwww."]
        case 3: rows = [".yyy..", "yyYk..", "...k..", "...k..", "..KKk."]
        case 4: rows = ["......", "......", ".uuuW.", ".yyyyw", ".rrrW."]
        case 5: rows = [".r.y..", ".ruy..", ".KKk..", ".Kkk..", ".Kkk.."]
        case 6: rows = ["......", ".kkkk.", ".kpuk.", ".kLbk.", ".kkkk."]
        case 7: rows = ["......", "..yy..", ".oykk.", "..yyyy", "..YYy."]
        default: rows = ["......", "......", ".yyyp.", ".yYyp.", ".yyyp."]
        }
        c.tones(rows, x, 1, P.leaf, paint)
    }
    /// The boss's desk: dark wood with a gold line, a laptop, a green lamp, letters, and the tray for reports.
    static func bossDesk() -> CGImage {
        OfficeSprites.keep("bossDesk") {
            var c = PixelGrid(36, 12)
            let t = P.dark, gold = P.gold
            c.fill(0, 2, 36, 5, t.base); c.fill(0, 2, 36, 1, t.light)
            for px in 0..<36 { for y in 3..<6 where chance(px / 5, y, 44) < 0.22 { c.set(px, y, Tones.mix(t.base, t.shade, 0.6)) } }
            c.fill(0, 6, 36, 1, t.light); c.fill(0, 7, 36, 1, gold.base); for x in stride(from: 1, to: 36, by: 4) { c.set(x, 7, gold.light) }
            c.fill(0, 8, 36, 4, t.shade); c.fill(0, 11, 36, 1, t.deep)
            for x in [1, 13, 25] { c.fill(x, 8, 10, 1, t.base); c.fill(x, 9, 1, 2, t.base); c.fill(x + 1, 9, 9, 2, Tones.mix(t.shade, t.deep, 0.5)); c.set(x + 5, 9, gold.light) }
            c.fill(13, 2, 8, 1, 0xBFF4FF); c.fill(14, 3, 6, 1, Tones.mix(t.base, 0x9FE6FF, 0.35))
            c.fill(13, 0, 8, 2, P.steel.base); c.fill(13, 0, 8, 1, 0xA6EAFF); c.fill(16, 1, 2, 1, 0xF4FAFF); c.fill(20, 1, 1, 1, P.steel.deep)
            c.tones(["LLbbs.", ".dGGd.", "..gg..", "..gG..", ".gggG."], 7, 0, P.leaf, ["g": gold.light, "G": gold.shade])
            c.fill(1, 4, 4, 2, P.sheet); c.fill(2, 3, 4, 2, P.sheet); c.fill(2, 5, 3, 1, P.sheetShade); c.set(3, 4, P.coral.base)
            // The lamp and the tray for reports stand between the bubbles of the three visitors; a photo is at the end.
            c.fill(22, 3, 7, 4, P.steel.deep); c.fill(23, 4, 5, 2, P.steel.shade); c.fill(22, 3, 7, 1, P.steel.base); c.fill(22, 6, 7, 1, P.steel.base)
            c.fill(30, 1, 5, 5, gold.base); c.fill(30, 1, 5, 1, gold.light); c.fill(34, 2, 1, 4, gold.shade); c.fill(31, 2, 3, 2, 0x9CD8FA); c.fill(31, 4, 3, 1, P.leaf.base); c.fill(30, 6, 5, 1, t.deep)
            return c.image()
        }
    }

    // MARK: The meeting room, the corridor's board and the lounge

    /// The meeting room's screen: a bar chart on dark glass, in a metal case.
    private static func screen(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x + 1, y + 13, 38, 2, 0x0A0614, 0.25)
        c.fill(x, y, 38, 13, P.steel.deep); c.fill(x, y, 38, 1, P.steel.base); c.fill(x, y + 1, 1, 11, P.steel.shade); c.fill(x, y + 12, 38, 1, P.ink)
        for dy in 0..<11 { c.fill(x + 1, y + 1 + dy, 36, 1, Tones.mix(0x223A63, 0x0E1630, Double(dy) / 10)) }
        for dy in [3, 6] { for dx in stride(from: 4, to: 34, by: 2) { c.set(x + dx, y + dy, 0x3A5482) } }
        let blue = Tones(light: 0xA4DCFF, base: 0x4FA8EE, shade: 0x2F6FB8, deep: 0x1F4A80)
        for (i, bar) in [(3, blue), (5, P.leaf), (4, P.gold), (7, P.clay), (6, P.plum)].enumerated() {
            let left = x + 6 + i * 6, top = y + 10 - bar.0
            c.fill(left, top, 4, bar.0, bar.1.base); c.fill(left, top, 4, 1, bar.1.light); c.fill(left, top, 1, bar.0, bar.1.light); c.fill(left + 3, top + 1, 1, bar.0 - 1, bar.1.shade)
        }
        c.fill(x + 4, y + 10, 30, 1, 0x7F9CCB)
        for i in 0..<7 { c.fill(x + 33 - i, y + 1 + i, 2, 1, 0xFFFFFF, 0.12) }
        c.set(x + 35, y + 12, green)
    }
    /// The coffee corner along the wall: a machine with its cup, then mugs and sugar on the wood. 8 × 24.
    private static func coffeeCounter(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.shadow(x + 1, y + 23, 8, 3); c.fill(x + 8, y + 3, 2, 21, 0x0A0614, 0.2)
        c.tones(["LLLLLLLs", "LbbbbbbS", "LkkkkkbS", "LkgkrkbS", "LkkkkkbS", "LbbbbbbS", "bddddddS", "bdKssKdS", "bdkWWwdS", "bdkWWkdS", "LLLLLLLS", "dddddddd",
                 "yyyyyyyn", "oWWWooon", "oWcWWoon", "owWwwoon", "ooooooon", "orrrouUn", "orcrruUn", "oRrRRuUn", "yyyyyyyn", "mmmmmmmm", "nnmnnmnn", "mmmmmmmm"], x, y, P.steel,
                ["S": P.steel.shade, "k": P.ink, "K": 0x55607A, "g": green, "r": P.coral.base, "R": P.coral.shade, "W": P.sheet, "w": P.sheetShade, "c": 0x6B3A22,
                 "y": P.desk.light, "o": P.desk.base, "n": P.desk.shade, "m": P.desk.deep, "u": 0x8CD0F4, "U": 0x4A8EC4])
    }
    /// 8 × 17: a bottle that catches the light, taps for hot and cold.
    private static func waterCooler(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.shadow(x, y + 15, 9, 3)
        let white = Tones(light: 0xFFFFFF, base: 0xE4E9F0, shade: 0xB2BCCB, deep: 0x77839A)
        c.tones(["..uuuu..", ".uWvvvu.", ".uWvvvV.", ".uvvvvV.", ".uvWvvV.", ".VvvvVV.", "..VVVV..",
                 "LLLLLLLs", "LbbbbbbS", "LbrbbUbS", "LbkkkkbS", "LbkWWkbS", "LbkkkkbS", "LbbbbbbS", "LbssssbS", "SSSSSSSd", ".d....d."], x, y, white,
                ["S": white.shade, "u": 0xC4ECFF, "v": 0x86CBF4, "V": 0x4F97D0, "W": 0xFFFFFF, "U": 0x3F86D6, "r": P.coral.base, "k": P.steel.deep])
    }
    /// The corridor's whiteboard on wheels, with notes from earlier meetings.
    private static func whiteboard(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.shadow(x + 1, y + 13, 47, 3)
        for leg in [x + 3, x + 43] { c.fill(leg, y + 11, 2, 3, P.steel.shade); c.fill(leg, y + 11, 1, 3, P.steel.light); c.fill(leg - 1, y + 14, 4, 1, P.steel.deep) }
        c.block(x, y, 48, 11, P.steel)
        c.fill(x + 1, y + 1, 46, 9, 0xF4F7FB); c.fill(x + 1, y + 1, 46, 1, 0xCBD6E4); c.fill(x + 1, y + 2, 1, 8, 0xDDE5EF)
        for i in 0..<8 { c.fill(x + 39 - i, y + 2 + i, 8 + i, 1, 0xDCE7F4, 0.7) }
        c.rows(["BB.BBB.BB.B", "...........", "BBBB.BB....", "...........", "BB.BB.BBB.."], x + 3, y + 3, ["B": 0x3F78CC])
        c.rows(["g..........", "g......oo..", "g...rr.oo..", "g...rr.oo..", "g.yyrr.oo..", "ggggggggggg"], x + 17, y + 3, ["g": 0x3E9E5A, "r": P.coral.base, "o": 0x4FA8EE, "y": P.gold.base])
        for (dx, dy, t) in [(31, 2, P.gold), (37, 3, P.coral), (42, 2, P.leaf)] { c.fill(x + dx, y + dy, 4, 4, t.base); c.fill(x + dx, y + dy, 4, 1, t.light); c.fill(x + dx + 1, y + dy + 2, 2, 1, t.shade) }
        // The ledge with markers and a sponge.
        c.fill(x, y + 10, 48, 1, P.steel.shade); c.fill(x + 8, y + 10, 20, 1, P.steel.light)
        for (dx, t) in [(10, P.coral.base), (14, 0x3F78CC), (18, 0x3E9E5A), (23, P.ink)] { c.fill(x + dx, y + 10, 3, 1, t) }
    }
    /// 42 × 18: three seats with buttoned backs, two arms, a cushion at each end.
    private static func sofa(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        let t = P.sofa, seat = Tones.mix(t.base, t.light, 0.3)
        c.shadow(x, y + 16, 43, 4)
        for foot in [x + 2, x + 37] { c.fill(foot, y + 17, 3, 1, P.dark.shade) }
        c.fill(x + 1, y, 40, 9, t.base); c.fill(x + 2, y, 38, 1, t.light)
        for (left, wide) in [(4, 11), (15, 12), (27, 11)] {
            let px = x + left
            c.fill(px, y + 1, wide - 1, 1, Tones.mix(t.base, t.light, 0.5)); c.fill(px + wide - 1, y + 1, 1, 7, t.shade)
            for button in [px + 2, px + wide - 4] { c.set(button, y + 4, t.deep); c.set(button, y + 3, t.shade); c.set(button + 1, y + 4, t.light) }
            c.fill(px, y + 7, wide, 1, t.deep)
            c.fill(px, y + 8, wide - 1, 5, seat); c.fill(px, y + 8, wide - 1, 1, t.light); c.fill(px, y + 12, wide, 1, t.base); c.fill(px + wide - 1, y + 8, 1, 5, t.deep)
        }
        c.fill(x + 4, y + 13, 34, 1, t.deep); c.fill(x + 4, y + 14, 34, 2, t.shade); c.fill(x + 4, y + 16, 34, 1, t.deep)
        for arm in [x, x + 37] {
            c.fill(arm, y + 4, 5, 13, t.base); c.fill(arm + 1, y + 3, 3, 1, t.light); c.fill(arm, y + 4, 5, 1, t.light); c.fill(arm + 1, y + 5, 3, 1, seat)
            c.fill(arm, y + 5, 1, 11, t.light); c.fill(arm + 4, y + 5, 1, 11, t.shade); c.fill(arm + 1, y + 8, 3, 8, Tones.mix(t.base, t.shade, 0.5)); c.fill(arm, y + 16, 5, 1, t.deep)
        }
        for (dx, cushion) in [(5, P.gold), (32, P.curtain)] { c.tones(["LLLLs", "LbbLs", "LbLbs", "LLbbs", "ssssd"], x + dx, y + 5, cushion) }
    }
    /// 14 × 10: slumped, with a seam down the middle.
    private static func beanBag(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ t: Tones) {
        c.shadow(x, y + 8, 15, 4)
        c.tones(["....LLLLb.....", "..LLLbbbbbs...", ".LLbbbbbbbss..", ".Lbbbbbsbbbss.", "LLbbbbsbbbbssd", "LbbbbsbbbbbssD", "bbbbbsbbbbsssd", "bbbbbbbbbssssd", ".ssssssssssdd.", "..dddddddddd.."], x, y, t, ["D": t.deep])
    }
    /// A framed picture on the lounge wall: two limit bars, as in the menu bar.
    private static func picture(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x + 1, y + 8, 10, 1, 0x0A0614, 0.25)
        c.fill(x, y, 10, 8, P.dark.shade); c.fill(x, y, 10, 1, P.dark.light); c.fill(x, y, 1, 8, P.dark.base); c.fill(x + 1, y + 1, 8, 6, P.sheet)
        c.fill(x + 2, y + 2, 6, 1, P.sheetShade); c.fill(x + 2, y + 2, 4, 1, P.clay.base); c.fill(x + 2, y + 4, 6, 1, P.sheetShade); c.fill(x + 2, y + 4, 3, 1, 0x4FA8EE)
    }
    /// The mat inside the entrance.
    private static func doormat(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        let t = P.boards
        for dy in 0..<h { for dx in 0..<w { c.set(x + dx, y + dy, dx == 0 || dy == 0 || dx == w - 1 || dy == h - 1 ? t.deep : dx == 2 || dx == w - 3 ? P.gold.shade : (dx + dy) % 2 == 0 ? t.light : t.base) } }
    }
    /// 74 × 14: dark wood with papers, pads and mugs at the places, a speakerphone in the middle.
    static func meetingTable() -> CGImage {
        OfficeSprites.keep("meetingTable") {
            var c = PixelGrid(74, 14)
            let t = P.dark
            c.fill(0, 0, 74, 9, t.base); c.fill(0, 0, 74, 1, t.light); c.fill(0, 1, 1, 8, t.light); c.fill(73, 1, 1, 8, t.shade)
            for x in 1..<73 { for y in 1..<8 where chance(x / 6, y, 51) < 0.22 { c.set(x, y, Tones.mix(t.base, t.shade, 0.5)) } }
            for (x, w) in [(16, 5), (44, 7), (66, 3)] { for y in 1..<8 { c.fill(x - y, y, w, 1, t.light, 0.25) } }
            c.fill(0, 8, 74, 1, t.light); c.fill(0, 9, 74, 1, t.deep); c.fill(0, 10, 74, 3, t.shade); c.fill(0, 13, 74, 1, t.deep)
            for x in stride(from: 3, to: 70, by: 14) { c.fill(x, 10, 12, 1, Tones.mix(t.shade, t.base, 0.6)); c.fill(x + 11, 11, 1, 2, t.deep) }
            for (i, seat) in OfficePlan.meetingX.enumerated() {
                let x = Int(seat) - 82
                // On the far side a sheet of notes or a pad, and a mug at every other place; on the near side the other way round.
                func sheet(_ y: Int) { c.fill(x - 3, y, 5, 3, P.sheet); c.fill(x - 3, y + 2, 5, 1, P.sheetShade); c.fill(x - 2, y + 1, 3, 1, 0x8FA3C4) }
                func pad(_ y: Int, _ t: Tones) { c.fill(x - 3, y, 4, 3, t.base); c.fill(x - 3, y, 4, 1, t.light); c.fill(x - 3, y + 2, 4, 1, t.shade); c.fill(x + 2, y, 1, 3, P.gold.light) }
                func mug(_ dx: Int, _ y: Int, _ t: Tones) { c.fill(x + dx, y, 2, 2, t.light); c.set(x + dx, y, 0x6B3A22); c.fill(x + dx, y + 1, 2, 1, t.shade) }
                if i % 2 == 0 { sheet(1); mug(4, 1, i == 2 ? P.coral : P.curtain); pad(5, i == 2 ? P.leaf : P.chair) } else { pad(1, i == 1 ? P.coral : P.leaf); sheet(5); if i == 1 { mug(-6, 5, P.gold) } }
            }
            c.fill(41, 4, 7, 2, P.ink); c.fill(41, 4, 7, 1, P.steel.shade); c.set(43, 5, green); c.set(45, 5, 0x55607A)
            return c.image()
        }
    }
}
