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

/// The colours of the office, one set for all rooms.
struct OfficePalette {
    /// The tops of the walls, the wallpaper, and the painted wood of frames, doors and skirting.
    var cap: Tones, wall: Tones, trim: Tones
    /// Floors: boards in the boss's office and the lounge, tiles in the corridor, carpet at the desks and in the meeting room.
    var boards: Tones, tiles: Tones, carpet: Tones
    /// Furniture: desks and benches, the boss's own wood, office chairs, soft things (sofa, curtains), the rug and its pattern.
    var desk: Tones, dark: Tones, chair: Tones, soft: Tones, rug: Tones, pattern: UInt32

    /// Warm loft: cream walls, walnut boards, teal carpet and rug, honey desks, navy chairs.
    static let loft = OfficePalette(
        cap: Tones(light: 0x7A5560, base: 0x543845, shade: 0x422B38, deep: 0x2C1C28),
        wall: Tones(light: 0xF2DFB8, base: 0xE2C795, shade: 0xC4A172, deep: 0x94704F),
        trim: Tones(light: 0xFFF3DA, base: 0xEAD3AC, shade: 0xB78F67, deep: 0x7A5542),
        boards: Tones(light: 0x9C6240, base: 0x7F4B33, shade: 0x683A2B, deep: 0x4A2824),
        tiles: Tones(light: 0x638380, base: 0x456463, shade: 0x375254, deep: 0x283D44),
        carpet: Tones(light: 0x43737A, base: 0x315A63, shade: 0x274852, deep: 0x1B333E),
        desk: Tones(light: 0xF0BF7C, base: 0xD0955A, shade: 0xA36A3E, deep: 0x6B4030),
        dark: Tones(light: 0xB06A48, base: 0x86452F, shade: 0x632F27, deep: 0x40201F),
        chair: Tones(light: 0x7FA3DC, base: 0x4F72B0, shade: 0x385388, deep: 0x26375E),
        soft: Tones(light: 0x5CC0AE, base: 0x35958A, shade: 0x26716F, deep: 0x1A4D52),
        rug: Tones(light: 0x3F9490, base: 0x2A7078, shade: 0x205560, deep: 0x163B48), pattern: 0xF0C46C)

    /// Mint and honey: mint walls, white frames, blue carpet, birch desks, green chairs.
    static let mint = OfficePalette(
        cap: Tones(light: 0x5F86A0, base: 0x3F6079, shade: 0x304A62, deep: 0x1F3247),
        wall: Tones(light: 0xD3F0DC, base: 0xACDCC4, shade: 0x80B8A6, deep: 0x558A84),
        trim: Tones(light: 0xFFFFFF, base: 0xE6EEEA, shade: 0xA9BFC2, deep: 0x64808C),
        boards: Tones(light: 0xA37048, base: 0x835639, shade: 0x6B4331, deep: 0x4B2E28),
        tiles: Tones(light: 0x7691B4, base: 0x506C90, shade: 0x415A7C, deep: 0x304562),
        carpet: Tones(light: 0x5479A8, base: 0x41628F, shade: 0x334F78, deep: 0x243A5C),
        desk: Tones(light: 0xFBDDA8, base: 0xE3B677, shade: 0xB88550, deep: 0x7C5639),
        dark: Tones(light: 0xC98A56, base: 0x9E633B, shade: 0x77462F, deep: 0x4E2D25),
        chair: Tones(light: 0x9CDB8C, base: 0x62B26E, shade: 0x43885C, deep: 0x2C5F49),
        soft: Tones(light: 0xF7D774, base: 0xE0B044, shade: 0xB38130, deep: 0x7B5528),
        rug: Tones(light: 0x4FA486, base: 0x35806C, shade: 0x28625A, deep: 0x1B4444), pattern: 0xFBE6A6)

    /// Plum evening: lavender walls, wine boards, indigo carpet, rose wood, turquoise chairs, gold.
    static let plum = OfficePalette(
        cap: Tones(light: 0x6F5494, base: 0x4A3570, shade: 0x392859, deep: 0x251A3F),
        wall: Tones(light: 0xC5AEE6, base: 0xA389CE, shade: 0x7D65AA, deep: 0x56437F),
        trim: Tones(light: 0xFFE9D2, base: 0xEBC6B0, shade: 0xB48890, deep: 0x6F4E6B),
        boards: Tones(light: 0x90566A, base: 0x744157, shade: 0x5D3249, deep: 0x40213A),
        tiles: Tones(light: 0x7472A6, base: 0x545182, shade: 0x43406E, deep: 0x312E57),
        carpet: Tones(light: 0x57589A, base: 0x43447D, shade: 0x353567, deep: 0x25244C),
        desk: Tones(light: 0xF2B48E, base: 0xCF8568, shade: 0x9F5C54, deep: 0x683A45),
        dark: Tones(light: 0xA85C6A, base: 0x7E3C52, shade: 0x5E2A43, deep: 0x3D1A32),
        chair: Tones(light: 0x79E0D2, base: 0x3FB0AC, shade: 0x2C8390, deep: 0x205B70),
        soft: Tones(light: 0xF6CF6E, base: 0xDDA23F, shade: 0xAD7337, deep: 0x764936),
        rug: Tones(light: 0x4189AC, base: 0x2C668E, shade: 0x224E74, deep: 0x183656), pattern: 0xF6CF6E)

    static let all = ["loft": loft, "mint": mint, "plum": plum]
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
    static var palette = OfficePalette.loft
    static let steel = Tones(light: 0xC3CCDA, base: 0x8A95A8, shade: 0x5D677C, deep: 0x373E52)
    static let leaf = Tones(light: 0x9CDD6E, base: 0x55AF55, shade: 0x34804B, deep: 0x205640)
    static let clay = Tones(light: 0xF09A68, base: 0xC9683F, shade: 0x994730, deep: 0x662C28)
    static let sheet: UInt32 = 0xFBF7EA, sheetShade: UInt32 = 0xD3CDBF
    private static func chance(_ x: Int, _ y: Int, _ seed: Int) -> Double { OfficePeople.scatter(x, y, seed) }

    // MARK: The room, drawn once per sky

    static func room(hour: Int) -> CGImage {
        OfficeSprites.keep("room|\(skyName(hour))") { drawRoom(skyName(hour)).image() }
    }
    static func skyName(_ hour: Int) -> String {
        switch hour { case 6..<8: return "dawn"; case 8..<17: return "day"; case 17..<20: return "dusk"; default: return "night" }
    }
    private static func drawRoom(_ sky: String) -> PixelGrid {
        let p = palette
        var c = PixelGrid(Int(OfficePlan.width), Int(OfficePlan.height))
        c.fill(0, 0, 240, 192, void)
        // Floors.
        boards(&c, 3, 22, 63, 64, p.boards); carpet(&c, 69, 22, 100, 64, p.carpet); boards(&c, 172, 22, 65, 64, p.boards)
        carpet(&c, 3, 116, 237, 74, p.carpet); tiles(&c, 3, 92, 234, 24, p.tiles)
        rug(&c, 8, 64, 50, 20, p.rug, p.pattern)
        rug(&c, 194, 50, 42, 22, p.rug, p.pattern)
        // Windows let the sky in: a patch of its light on the floor under each.
        for (x, w) in windows { sunlight(&c, x, 23, w, sky) }

        // The north wall.
        for (x, w) in [(3, 63), (69, 100), (172, 65)] { wallpaper(&c, x, w) }
        for (x, w) in windows { window(&c, x, 6, w, sky) }
        bookshelf(&c, 6, 4)
        screen(&c, 100, 5)
        // Walls between the rooms and above the corridor, with three doors; outer walls with the entrance on the right.
        c.fill(0, 0, 240, 3, p.cap.base); c.fill(0, 2, 240, 1, p.cap.light)
        for x in [66, 169] { c.fill(x, 3, 3, 84, p.cap.base); c.fill(x, 3, 1, 84, p.cap.light); c.fill(x + 2, 3, 1, 84, p.cap.shade); c.fill(x + 3, 22, 2, 64, 0x0A0614, 0.2) }
        c.fill(0, 85, 240, 1, p.cap.shade); c.fill(0, 86, 240, 1, p.cap.light); c.fill(0, 87, 240, 1, p.cap.base)
        c.fill(0, 88, 240, 3, p.wall.base); c.fill(0, 88, 240, 1, p.wall.shade); c.fill(0, 91, 240, 1, p.trim.shade)
        c.shadow(3, 92, 234, 3)
        for door in [46, 104, 178] {
            tiles(&c, door, 85, 16, 8, p.tiles)
            c.fill(door, 85, 16, 1, 0x0A0614, 0.25)
            for x in [door - 2, door + 16] { c.fill(x, 85, 2, 8, p.trim.base); c.fill(x, 85, 1, 8, p.trim.light); c.fill(x, 92, 2, 1, p.trim.deep) }
        }
        c.fill(0, 0, 3, 192, p.cap.base); c.fill(2, 3, 1, 187, p.cap.shade); c.fill(3, 22, 1, 168, 0x0A0614, 0.2)
        c.fill(237, 0, 3, 172, p.cap.base); c.fill(237, 3, 1, 169, p.cap.light); c.fill(237, 190, 3, 2, p.cap.base)
        c.fill(0, 190, 240, 2, p.cap.base); c.fill(0, 190, 240, 1, p.cap.light)

        // The boss's office: a high-backed chair, a lamp and a tall plant.
        c.shadow(13, 62, 36, 3)
        bossChair(&c, 21, 37)
        lamp(&c, 4, 25, lit: sky == "night" || sky == "dusk")
        plant(&c, 54, 23)
        // The corridor.
        whiteboard(&c, 128, 92)
        bench(&c, 5, 93, 42); bench(&c, 65, 93, 28)
        // The lounge.
        coffeeCounter(&c, 172, 24); waterCooler(&c, 174, 52)
        sofa(&c, 194, 28)
        beanBag(&c, 199, 73, purple: false); beanBag(&c, 221, 73, purple: true)
        // Chairs behind the people at the desks and the far side of the meeting table, and the shadows of the desks.
        for d in 0..<OfficePlan.desks {
            let seat = OfficePlan.seat(d), x = Int(seat.x), y = Int(seat.y)
            c.shadow(x - 11, y + 5, 23, 4)
            chair(&c, x - 6, y - 13)
        }
        for x in OfficePlan.meetingX { chair(&c, Int(x) - 6, 41) }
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
        let t = palette.wall, trim = palette.trim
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
        let trim = palette.trim, h = 9, tones = skyTones(sky), night = sky == "night"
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
            if night || sky == "dusk" { for i in 0..<2 where chance(house, i, 12) < 0.7 && left + 1 + i < w { c.set(x + left + 1 + i, y + h - tall + 1 + i % 2, 0xFFD36B) } }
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
            for dy in -3..<h - 1 + 1 { c.tones([folds], cx, y + dy, palette.soft) }
            c.tones(["sdd"], cx, y + 5, palette.soft)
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
        let t = palette.dark
        c.fill(x + 1, y + 18, 13, 2, 0x0A0614, 0.25)
        c.fill(x, y, 13, 18, t.base); c.fill(x, y, 13, 1, t.light); c.fill(x, y, 1, 18, t.light); c.fill(x + 12, y + 1, 1, 17, t.shade); c.fill(x, y + 17, 13, 1, t.deep)
        let spines: [(UInt32, UInt32)] = [(0xE8604C, 0xA83A3C), (0x4F9BE0, 0x2F66A8), (0xF2C94C, 0xB98A2E), (0x63B96A, 0x3B8050), (0xA678D8, 0x6E4AA0), (0xF3EBD8, 0xBFB29C)]
        for shelf in 0..<3 {
            let top = y + 2 + shelf * 5
            c.fill(x + 1, top - 1, 11, 5, t.deep); c.fill(x + 1, top + 3, 11, 1, t.light)
            var dx = 1, book = shelf * 2
            while dx < 11 {
                if shelf == 1 && dx == 7 { c.fill(x + dx + 1, top + 1, 3, 2, clay.base); c.fill(x + dx + 1, top - 1, 3, 2, leaf.base); c.set(x + dx + 1, top - 1, leaf.light); dx = 11; continue }
                let spine = spines[book % spines.count], wide = book % 3 == 0 ? 2 : 1, tall = chance(book, shelf, 21) < 0.4 ? 3 : 4
                c.fill(x + dx, top + 3 - tall, wide, tall, spine.0); c.fill(x + dx + wide - 1, top + 2, 1, 1, spine.1); if wide == 2 { c.fill(x + dx + 1, top + 3 - tall, 1, tall, spine.1) }
                dx += wide; book += 1
            }
        }
    }
    private static func bossChair(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        let t = palette.rug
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
        c.fill(x + 4, y + 5, 1, 16, steel.shade); c.fill(x + 3, y + 5, 1, 16, steel.light)
        c.fill(x + 1, y + 20, 6, 1, steel.light); c.fill(x + 1, y + 21, 6, 1, steel.deep)
    }
    static func plant(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.shadow(x + 2, y + 14, 9, 3)
        c.tones(["....LL..L..", ".LL.LbsLbs.", "LbbsLbsbbs.", ".sbbsbsbs..", "LL.sbsbsLLs", "bbbLsbsLbbs", ".dsbbsbbsd.", "..LLbsbbsL.", ".Lbbsdsbbbs", ".bsd.b..dsd", ".....d....."], x, y, leaf)
        c.tones([".LLbbbs.", ".dddddd.", "..Lbbs..", "..Lbbs..", "..bbss..", "...dd..."], x + 1, y + 10, clay)
    }
    private static func bench(_ c: inout PixelGrid, _ x: Int, _ y: Int, _ w: Int) {
        let wood = palette.desk, soft = palette.chair, seats = w / 14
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
        c.tones(["..LLLLLLLL..", ".LbbbbbbbbS.", ".LbbbbbbbbS.", ".LbbbbbbbbS.", "LLbbbbbbbbSS", "LbbbssssbbsS", "LbbbbbbbbbsS", "bssssssssssd", ".dddddddddd.", "...d.dd.d..."], x, y, palette.chair, ["S": palette.chair.shade])
    }
    static func chair() -> CGImage { OfficeSprites.keep("chair") { var c = PixelGrid(12, 10); chair(&c, 0, 0); return c.image() } }

    /// A desk with its laptop, lid towards you: 22 × 12, drawn 6 pixels above the feet of the person at it.
    /// `glow` is 0 with the laptop off; 1 and 2 are its flicker while someone types. Every desk has its own things on it.
    static func desk(_ index: Int, glow: Int) -> CGImage {
        OfficeSprites.keep("desk|\(index)|\(glow)") {
            var c = PixelGrid(22, 12)
            let t = palette.desk, on = glow > 0
            // The top with its grain and a lit front lip, then drawers either side of the knees.
            c.fill(0, 2, 22, 5, t.base); c.fill(0, 2, 22, 1, t.light)
            for px in 0..<22 { for y in 3..<6 where chance(px / 4, y, index + 30) < 0.22 { c.set(px, y, Tones.mix(t.base, t.shade, 0.4)) } }
            c.fill(0, 6, 22, 1, t.light); c.fill(0, 7, 22, 1, t.deep)
            c.fill(0, 8, 22, 4, t.shade); c.fill(8, 8, 6, 4, t.deep); c.fill(0, 11, 22, 1, t.deep)
            for x in [1, 15] { c.fill(x, 8, 6, 1, Tones.mix(t.shade, t.base, 0.7)); c.fill(x, 10, 6, 1, Tones.mix(t.shade, t.deep, 0.5)); c.fill(x + 2, 9, 2, 1, steel.light) }
            // The laptop lid from behind; a lit screen spills over its edge and onto the desk.
            if on {
                let reach = glow == 2 ? 5 : 6
                c.fill(reach, 2, 22 - reach * 2, 1, Tones.mix(t.light, 0xBFF4FF, glow == 2 ? 0.75 : 0.55)); c.fill(reach + 1, 3, 20 - reach * 2, 1, Tones.mix(t.base, 0x9FE6FF, glow == 2 ? 0.5 : 0.35))
                c.fill(reach + 2, 4, 18 - reach * 2, 1, Tones.mix(t.base, 0x9FE6FF, 0.18))
            }
            c.fill(8, 0, 6, 2, on ? steel.base : steel.shade); c.fill(8, 0, 6, 1, glow == 2 ? 0xE4FBFF : on ? 0xA6EAFF : steel.base); c.fill(13, 1, 1, 1, steel.deep)
            c.fill(8, 2, 6, 1, steel.deep); if on { c.fill(10, 1, 2, 1, 0xF4FAFF) }
            thing(&c, 0, index * 5 % 9); thing(&c, 16, (index * 7 + 4) % 9)
            return c.image()
        }
    }
    /// Something on a desk: up to 6 × 7, standing on the wood.
    private static func thing(_ c: inout PixelGrid, _ x: Int, _ kind: Int) {
        let paint: [Character: UInt32] = ["W": sheet, "w": sheetShade, "r": 0xE8604C, "R": 0xA83A3C, "y": 0xF7D35E, "Y": 0xBE8C30, "u": 0x5AA6EA, "U": 0x3068AC, "k": 0x2B2F3E, "K": 0x555D73,
                                          "p": 0xF2A0B8, "o": clay.base, "O": clay.shade]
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
        c.tones(rows, x, 1, leaf, paint)
    }
    /// The boss's desk: dark wood with a gold line, a laptop, a green lamp, letters, and the tray for reports.
    static func bossDesk() -> CGImage {
        OfficeSprites.keep("bossDesk") {
            var c = PixelGrid(36, 12)
            let t = palette.dark, gold = Tones(light: 0xFFE48E, base: 0xE0B044, shade: 0xA87830, deep: 0x6E4A24)
            c.fill(0, 2, 36, 5, t.base); c.fill(0, 2, 36, 1, t.light)
            for px in 0..<36 { for y in 3..<6 where chance(px / 5, y, 44) < 0.22 { c.set(px, y, Tones.mix(t.base, t.shade, 0.6)) } }
            c.fill(0, 6, 36, 1, t.light); c.fill(0, 7, 36, 1, gold.base); for x in stride(from: 1, to: 36, by: 4) { c.set(x, 7, gold.light) }
            c.fill(0, 8, 36, 4, t.shade); c.fill(0, 11, 36, 1, t.deep)
            for x in [1, 13, 25] { c.fill(x, 8, 10, 1, t.base); c.fill(x, 9, 1, 2, t.base); c.fill(x + 1, 9, 9, 2, Tones.mix(t.shade, t.deep, 0.5)); c.set(x + 5, 9, gold.light) }
            c.fill(13, 2, 8, 1, 0xBFF4FF); c.fill(14, 3, 6, 1, Tones.mix(t.base, 0x9FE6FF, 0.35))
            c.fill(13, 0, 8, 2, steel.base); c.fill(13, 0, 8, 1, 0xA6EAFF); c.fill(16, 1, 2, 1, 0xF4FAFF); c.fill(20, 1, 1, 1, steel.deep)
            c.tones(["LLbbs.", ".dGGd.", "..gg..", "..gG..", ".gggG."], 1, 0, leaf, ["g": gold.light, "G": gold.shade])
            c.fill(7, 4, 4, 2, sheet); c.fill(8, 3, 4, 2, sheet); c.fill(8, 5, 3, 1, sheetShade); c.set(9, 4, 0xE8604C)
            // The tray for reports.
            c.fill(25, 3, 10, 4, steel.deep); c.fill(26, 4, 8, 2, steel.shade); c.fill(25, 3, 10, 1, steel.base); c.fill(25, 6, 10, 1, steel.base)
            return c.image()
        }
    }

    // MARK: The meeting room, the corridor's board and the lounge

    private static func screen(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x, y, 38, 13, 0x2A2E35); c.fill(x + 1, y + 1, 36, 11, 0x15181D)
        // A small chart on the meeting room screen.
        let bars: [(Int, UInt32)] = [(3, 0x5AB0E8), (5, 0x7BC86C), (4, 0xF2C94C), (7, 0xF0702E), (6, 0x8E7CE0)]
        for (i, bar) in bars.enumerated() { c.fill(x + 6 + i * 6, y + 10 - bar.0, 4, bar.0, bar.1) }
        c.fill(x + 4, y + 10, 30, 1, 0x4A505A)
    }
    private static func coffeeCounter(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x, y, 8, 24, 0x6A7078); c.fill(x, y, 7, 23, 0x9AA0A8); c.fill(x, y, 7, 1, 0xB8BEC6)
        c.fill(x + 1, y + 3, 6, 8, 0x2A2D33); c.fill(x + 2, y + 4, 4, 2, 0x3C4048); c.set(x + 5, y + 9, 0xE04B3A)
        c.fill(x + 2, y + 13, 3, 3, 0xEDEAE2); c.fill(x + 2, y + 18, 3, 3, 0xEDEAE2); c.set(x + 3, y + 14, 0x6B4226)
    }
    private static func waterCooler(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x + 1, y, 4, 5, 0x8CC7EC); c.fill(x + 1, y, 1, 5, 0xB5DCF4)
        c.fill(x, y + 5, 6, 9, 0xE5E8EC); c.fill(x, y + 13, 6, 1, 0xB9BEC5); c.set(x + 4, y + 8, 0x4A90D9); c.set(x + 1, y + 8, 0xE05A4A)
    }
    private static func whiteboard(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x + 2, y + 11, 1, 3, 0x5E646C); c.fill(x + 45, y + 11, 1, 3, 0x5E646C)
        c.fill(x, y, 48, 11, 0x8E949C); c.fill(x + 1, y + 1, 46, 9, 0xEEF1F3)
        // Notes from earlier meetings.
        c.fill(x + 4, y + 3, 12, 1, 0x4A7FD0); c.fill(x + 4, y + 5, 8, 1, 0x4A7FD0); c.fill(x + 4, y + 7, 10, 1, 0x4A7FD0)
        c.fill(x + 22, y + 3, 1, 5, 0x3E9E5A); c.fill(x + 22, y + 7, 9, 1, 0x3E9E5A); c.fill(x + 24, y + 5, 2, 2, 0xD05A4A); c.fill(x + 28, y + 3, 2, 4, 0xD05A4A)
        c.fill(x + 35, y + 3, 8, 5, 0xF2D46B); c.fill(x + 36, y + 4, 6, 1, 0xC9A93A)
        c.fill(x + 1, y + 10, 46, 1, 0x6E747C)
    }
    private static func sofa(_ c: inout PixelGrid, _ x: Int, _ y: Int) {
        c.fill(x, y, 42, 7, 0x2F6B66); c.fill(x + 1, y, 40, 1, 0x3F857F)
        c.fill(x, y + 7, 42, 7, 0x3A7A74); c.fill(x + 14, y + 7, 1, 7, 0x2F6B66); c.fill(x + 27, y + 7, 1, 7, 0x2F6B66)
        c.fill(x, y + 14, 42, 4, 0x28524E)
        c.fill(x, y + 3, 4, 15, 0x285A55); c.fill(x + 38, y + 3, 4, 15, 0x285A55); c.fill(x, y + 3, 4, 1, 0x3F857F); c.fill(x + 38, y + 3, 4, 1, 0x3F857F)
    }
    private static func beanBag(_ c: inout PixelGrid, _ x: Int, _ y: Int, purple: Bool) {
        let (base, light, dark): (UInt32, UInt32, UInt32) = purple ? (0x7A58A8, 0x9471C2, 0x5B4080) : (0xC9952F, 0xE0B04A, 0x9C7022)
        c.fill(x + 2, y, 10, 9, base); c.fill(x, y + 2, 14, 6, base); c.fill(x + 1, y + 1, 12, 7, base)
        c.fill(x + 3, y + 1, 6, 2, light); c.fill(x + 1, y + 7, 12, 1, dark); c.fill(x + 3, y + 8, 8, 1, dark)
    }
    static func meetingTable() -> CGImage {
        OfficeSprites.keep("meetingTable") {
            var c = PixelGrid(74, 14)
            c.fill(0, 0, 74, 10, 0x8A6A4A); c.fill(0, 0, 74, 1, 0x9E7C58); c.fill(0, 9, 74, 1, 0x7A5C3E)
            c.fill(0, 10, 74, 4, 0x5F4630); c.fill(0, 13, 74, 1, 0x47331F)
            // Papers and mugs at the places, a speakerphone in the middle.
            for (i, x) in OfficePlan.meetingX.enumerated() {
                let px = Int(x) - 82 - 2
                c.fill(px, 2, 4, 2, 0xEDEDE6); c.fill(px + 1, 6, 3, 2, 0xEDEDE6)
                if i % 2 == 0 { c.fill(px + 5, 2, 2, 2, 0xE9E4DA) }
            }
            c.fill(34, 4, 6, 2, 0x2A2D33); c.set(36, 4, 0x5BD16B)
            return c.image()
        }
    }
}
