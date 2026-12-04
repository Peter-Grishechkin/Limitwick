import SwiftUI
import AppKit

// Office window: a pixel office seen from above, where each session is an employee (Sources/Office.swift decides where).
// One warm dark style, not themed, like the Sessions window. Pixels of the drawing are 2 pt; small icons use 1 pt pixels,
// as the Sessions tiles do. Everything is drawn from pixel images made once and kept in OfficeSprites.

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
        // Mascot poses make many keys over a day; start again rather than grow without end.
        if cache.count > 3000 { cache = [:] }
        let canvas = PixelCanvas(size.0, size.1)
        draw(canvas)
        let image = canvas.image()
        cache[key] = image
        return image
    }
    /// A grid of marks with a colour for each, "." clear.
    static func grid(_ key: String, _ rows: [[Character]], _ color: (Character, Int, Int) -> UInt32?) -> CGImage {
        image(key, (rows.map(\.count).max() ?? 1, rows.count)) { canvas in
            for (y, row) in rows.enumerated() {
                for (x, mark) in row.enumerated() where mark != "." { if let rgb = color(mark, x, y) { canvas.dot(x, y, rgb) } }
            }
        }
    }
    /// A one-colour icon from rows of "#".
    static func icon(_ name: String, _ rows: [String], _ rgb: UInt32) -> CGImage {
        grid("icon|\(name)|\(rgb)", rows.map(Array.init)) { _, _, _ in rgb }
    }
}

/// The drawing: the room, the furniture, the people and the little signs over them.
enum OfficeArt {
    // MARK: Colours
    static let void: UInt32 = 0x0F1012
    static let wallTop: UInt32 = 0x24212B, wallFace: UInt32 = 0x3B3542, baseboard: UInt32 = 0x2A2630
    static let orange: UInt32 = 0xF0702E, green: UInt32 = 0x5BD16B, red: UInt32 = 0xEF4F4A

    // MARK: The room, drawn once per hour (the sky in the windows follows the time of day)

    static func room(hour: Int) -> CGImage {
        OfficeSprites.image("room|\(skyName(hour))", (Int(OfficePlan.width), Int(OfficePlan.height))) { c in drawRoom(c, hour: hour) }
    }
    static func skyName(_ hour: Int) -> String {
        switch hour { case 6..<8: return "dawn"; case 8..<17: return "day"; case 17..<20: return "dusk"; default: return "night" }
    }
    private static func drawRoom(_ c: PixelCanvas, hour: Int) {
        c.fill(0, 0, 240, 192, void)
        // Floors: parquet for the boss, carpet in the meeting room, warm planks in the lounge, tiles and carpet outside.
        planks(c, 3, 22, 63, 64, 0x5C4030, 0x51382A)
        for y in stride(from: 22, to: 86, by: 4) { for x in stride(from: 69, to: 169, by: 4) { c.fill(x, y, 4, 4, (x / 4 + y / 4) % 2 == 0 ? 0x33404C : 0x364452) } }
        planks(c, 172, 22, 65, 64, 0x6A4A34, 0x5E412D)
        for y in stride(from: 92, to: 190, by: 8) {
            for x in stride(from: 3, to: 237, by: 8) {
                let corridor = y < 114
                let a: UInt32 = corridor ? 0x3A4046 : 0x2C373C, b: UInt32 = corridor ? 0x363C42 : 0x2F3B40
                c.fill(x, y, 8, 8, (x / 8 + y / 8) % 2 == 0 ? a : b)
                if corridor { c.fill(x, y, 8, 1, 0x30353B); c.fill(x, y, 1, 8, 0x30353B) }
            }
        }
        // Rugs: under the boss's visitors and in the lounge; a mat at the entrance.
        rug(c, 8, 64, 50, 20, 0x6E2F35, 0x8A3E44)
        rug(c, 194, 50, 42, 22, 0x4E4470, 0x6E6194)
        c.fill(226, 174, 11, 16, 0x4A3A2A); c.fill(227, 175, 9, 14, 0x55432F)

        // North wall with windows, the meeting room screen, a bookshelf.
        c.fill(0, 0, 240, 3, wallTop)
        c.fill(3, 3, 63, 17, 0x3F3A47); c.fill(69, 3, 100, 17, 0x37404A); c.fill(172, 3, 65, 17, 0x47393A)
        c.fill(0, 20, 240, 2, baseboard)
        window(c, 22, 6, 24, 11, hour); window(c, 76, 6, 20, 11, hour); window(c, 142, 6, 20, 11, hour); window(c, 198, 6, 32, 11, hour)
        bookshelf(c, 6, 4)
        screen(c, 100, 5)
        // Walls between the rooms and above the corridor, with three doors; outer walls with the entrance on the right.
        c.fill(66, 3, 3, 89, wallTop); c.fill(169, 3, 3, 89, wallTop)
        c.fill(0, 86, 240, 2, wallTop); c.fill(0, 88, 240, 4, wallFace)
        for door in [46, 104, 178] {
            c.fill(door, 86, 16, 6, 0x3A4046)
            c.fill(door - 1, 86, 1, 6, 0x6B5A48); c.fill(door + 16, 86, 1, 6, 0x6B5A48)
        }
        c.fill(0, 0, 3, 192, wallTop); c.fill(237, 0, 3, 172, wallTop); c.fill(237, 190, 3, 2, wallTop); c.fill(0, 190, 240, 2, wallTop)
        c.fill(236, 171, 1, 1, 0x6B5A48); c.fill(236, 190, 1, 1, 0x6B5A48)
        // Things nobody walks behind: coffee counter, water cooler, whiteboard, benches, plants in corners.
        coffeeCounter(c, 172, 24)
        waterCooler(c, 174, 52)
        whiteboard(c, 128, 92)
        bench(c, 5, 94, 42); bench(c, 65, 94, 28)
        plant(c, 57, 24); plant(c, 4, 150)
    }
    private static func planks(_ c: PixelCanvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ base: UInt32, _ line: UInt32) {
        c.fill(x, y, w, h, base)
        for row in stride(from: 0, to: h, by: 4) {
            c.fill(x, y + row, w, 1, line)
            // Joints of the boards, staggered row by row.
            for joint in stride(from: (row / 4) % 2 == 0 ? 6 : 16, to: w, by: 20) { c.fill(x + joint, y + row, 1, 4, line) }
        }
    }
    private static func rug(_ c: PixelCanvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ base: UInt32, _ border: UInt32) {
        c.fill(x, y, w, h, border); c.fill(x + 2, y + 2, w - 4, h - 4, base)
        for i in stride(from: 4, to: w - 4, by: 6) { c.fill(x + i, y + h / 2, 2, 1, border) }
    }
    private static func window(_ c: PixelCanvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ hour: Int) {
        let sky: (UInt32, UInt32)
        switch skyName(hour) {
        case "dawn": sky = (0xF2B28A, 0xF7D9A8)
        case "day": sky = (0x8EC9F0, 0xBFE3F7)
        case "dusk": sky = (0x9A6FB0, 0xE88A6A)
        default: sky = (0x1B2340, 0x2A3560)
        }
        c.fill(x - 1, y - 1, w + 2, h + 2, 0xCFC7BA)
        c.fill(x, y, w, h / 2, sky.0); c.fill(x, y + h / 2, w, h - h / 2, sky.1)
        if skyName(hour) == "night" { for i in stride(from: 3, to: w, by: 7) { c.dot(x + i, y + 1 + i % 3, 0xE8ECF5) } }
        else { c.fill(x + 3, y + h - 3, 6, 1, 0xFFFFFF); c.fill(x + 5, y + h - 4, 3, 1, 0xFFFFFF) }
        c.fill(x + w / 2, y, 1, h, 0xCFC7BA); c.fill(x, y + h / 2, w, 1, 0xCFC7BA)
        c.fill(x - 1, y + h + 1, w + 2, 1, 0x2A2630)
    }
    private static func bookshelf(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x, y, 12, 16, 0x6B4A33)
        let books: [UInt32] = [0xC0563F, 0x3E7CB1, 0xE0B84A, 0x5A9E5A, 0x8E5AA8, 0xD0D0C8]
        for shelf in 0..<3 {
            c.fill(x + 1, y + 1 + shelf * 5, 10, 4, 0x3A281C)
            for b in 0..<5 { c.fill(x + 1 + b * 2, y + 2 + shelf * 5, 1, 3, books[(b + shelf * 2) % books.count]) }
        }
    }
    private static func screen(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x, y, 38, 13, 0x2A2E35); c.fill(x + 1, y + 1, 36, 11, 0x15181D)
        // A small chart on the meeting room screen.
        let bars: [(Int, UInt32)] = [(3, 0x5AB0E8), (5, 0x7BC86C), (4, 0xF2C94C), (7, 0xF0702E), (6, 0x8E7CE0)]
        for (i, bar) in bars.enumerated() { c.fill(x + 6 + i * 6, y + 10 - bar.0, 4, bar.0, bar.1) }
        c.fill(x + 4, y + 10, 30, 1, 0x4A505A)
    }
    private static func coffeeCounter(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x, y, 8, 24, 0x6A7078); c.fill(x, y, 7, 23, 0x9AA0A8); c.fill(x, y, 7, 1, 0xB8BEC6)
        c.fill(x + 1, y + 3, 6, 8, 0x2A2D33); c.fill(x + 2, y + 4, 4, 2, 0x3C4048); c.dot(x + 5, y + 9, 0xE04B3A)
        c.fill(x + 2, y + 13, 3, 3, 0xEDEAE2); c.fill(x + 2, y + 18, 3, 3, 0xEDEAE2); c.dot(x + 3, y + 14, 0x6B4226)
    }
    private static func waterCooler(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x + 1, y, 4, 5, 0x8CC7EC); c.fill(x + 1, y, 1, 5, 0xB5DCF4)
        c.fill(x, y + 5, 6, 9, 0xE5E8EC); c.fill(x, y + 13, 6, 1, 0xB9BEC5); c.dot(x + 4, y + 8, 0x4A90D9); c.dot(x + 1, y + 8, 0xE05A4A)
    }
    private static func whiteboard(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x + 2, y + 11, 1, 3, 0x5E646C); c.fill(x + 45, y + 11, 1, 3, 0x5E646C)
        c.fill(x, y, 48, 11, 0x8E949C); c.fill(x + 1, y + 1, 46, 9, 0xEEF1F3)
        // Notes from earlier meetings.
        c.fill(x + 4, y + 3, 12, 1, 0x4A7FD0); c.fill(x + 4, y + 5, 8, 1, 0x4A7FD0); c.fill(x + 4, y + 7, 10, 1, 0x4A7FD0)
        c.fill(x + 22, y + 3, 1, 5, 0x3E9E5A); c.fill(x + 22, y + 7, 9, 1, 0x3E9E5A); c.fill(x + 24, y + 5, 2, 2, 0xD05A4A); c.fill(x + 28, y + 3, 2, 4, 0xD05A4A)
        c.fill(x + 35, y + 3, 8, 5, 0xF2D46B); c.fill(x + 36, y + 4, 6, 1, 0xC9A93A)
        c.fill(x + 1, y + 10, 46, 1, 0x6E747C)
    }
    private static func bench(_ c: PixelCanvas, _ x: Int, _ y: Int, _ w: Int) {
        c.fill(x, y, w, 3, 0xA07A52); c.fill(x, y, w, 1, 0xB58E63)
        c.fill(x + 1, y + 3, 1, 2, 0x5A4430); c.fill(x + w - 2, y + 3, 1, 2, 0x5A4430)
    }
    static func plant(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.rows([".g.G..", "gGgGg.", ".GgGgG", "gGGgG.", ".gGg..", ".PPPP.", ".PppP.", "..PP.."], at: x, y,
               ["g": 0x4E9A4E, "G": 0x6CC06A, "P": 0xB4693E, "p": 0x8E4F2C])
    }

    // MARK: Furniture people sit at or walk past

    /// A desk with its laptop, lid towards you: 22 × 12, drawn 6 pixels above the feet of the person at it.
    static func desk(_ index: Int, on: Bool) -> CGImage {
        OfficeSprites.image("desk|\(index % 4)|\(on)", (22, 12)) { c in
            c.fill(0, 2, 22, 6, 0x9A7350); c.fill(0, 2, 22, 1, 0xAE8660); c.fill(0, 7, 22, 1, 0x8A6646)
            c.fill(0, 8, 22, 4, 0x6D4F35); c.fill(0, 8, 22, 1, 0x5E432C); c.fill(0, 11, 22, 1, 0x4C3725)
            c.fill(1, 9, 1, 2, 0x5E432C); c.fill(20, 9, 1, 2, 0x5E432C)
            // The laptop lid, seen from behind; a lit screen spills light over its top edge and onto the desk.
            c.fill(8, 0, 6, 2, on ? 0x5B616B : 0x3E434B); c.fill(8, 0, 6, 1, on ? 0x9FE1FF : 0x50555E)
            if on { c.dot(10, 1, 0xDDE6EE); c.dot(11, 1, 0xDDE6EE); c.fill(7, 2, 8, 1, 0xC09A70) }
            switch index % 4 {
            case 0: c.fill(2, 3, 2, 2, 0xE9E4DA); c.dot(4, 3, 0xE9E4DA); c.dot(2, 3, 0xB0503A)
            case 1: c.fill(17, 3, 3, 2, 0xB4693E); c.fill(17, 1, 3, 2, 0x5DAA5A); c.dot(16, 2, 0x4E9A4E)
            case 2: c.fill(2, 4, 4, 2, 0xEDEDE6); c.fill(3, 3, 4, 2, 0xF7F7F0)
            default: c.fill(18, 4, 2, 2, 0x3A3D42); c.fill(18, 1, 1, 3, 0x3A3D42); c.fill(18, 1, 3, 1, 0xD9B44A)
            }
        }
    }
    /// The back of an office chair: 10 × 7.
    static func chair() -> CGImage {
        OfficeSprites.image("chair", (10, 7)) { c in
            c.fill(1, 0, 8, 6, 0x30343C); c.fill(0, 1, 10, 4, 0x30343C); c.fill(1, 0, 8, 1, 0x464B55); c.fill(2, 6, 6, 1, 0x23262C)
        }
    }
    static func bossDesk() -> CGImage {
        OfficeSprites.image("bossDesk", (36, 12)) { c in
            c.fill(0, 2, 36, 6, 0x6B4430); c.fill(0, 2, 36, 1, 0x80553C)
            c.fill(0, 8, 36, 4, 0x4E2F20); c.fill(0, 8, 36, 1, 0xB89150); c.fill(0, 11, 36, 1, 0x3A2218)
            c.fill(13, 0, 8, 2, 0x5B616B); c.fill(13, 0, 8, 1, 0x9FE1FF)
            c.fill(2, 3, 3, 1, 0xD9B44A); c.fill(3, 4, 1, 2, 0x3A3D42)
            // The tray for reports.
            c.fill(26, 3, 8, 4, 0x2E3138); c.fill(27, 4, 6, 2, 0x45494F)
        }
    }
    static func bossChair() -> CGImage {
        OfficeSprites.image("bossChair", (16, 10)) { c in
            c.fill(2, 0, 12, 9, 0x4A2E2E); c.fill(1, 2, 14, 6, 0x4A2E2E); c.fill(2, 0, 12, 1, 0x6A4444); c.fill(3, 9, 10, 1, 0x2E1C1C)
        }
    }
    /// The boss: not anyone in particular, in a dark suit and a red tie.
    static func boss(lookingDown: Bool) -> CGImage {
        let rows = [
            "................",
            ".....kkkkkk.....",
            "....kkkkkkkk....",
            "....kssssssk....",
            lookingDown ? "....ssssssss...." : "....sesssses....",
            lookingDown ? "....sesssses...." : "....ssssssss....",
            ".....ssmmss.....",
            "...nnnwttwnnn...",
            "..nnnnwttwnnnn..",
            "..nnnnnttnnnnn..",
            "..nnnnnnnnnnnn..",
            "................",
        ]
        let palette: [Character: UInt32] = ["k": 0x3A2A22, "s": 0xE8B894, "e": 0x1C1A19, "m": 0xB8785E, "n": 0x2E3550, "w": 0xF2F2EE, "t": 0xC8403A]
        return OfficeSprites.image("boss|\(lookingDown)", (16, 12)) { c in c.rows(rows, at: 0, 0, palette) }
    }
    static func meetingTable() -> CGImage {
        OfficeSprites.image("meetingTable", (74, 14)) { c in
            c.fill(0, 0, 74, 10, 0x8A6A4A); c.fill(0, 0, 74, 1, 0x9E7C58); c.fill(0, 9, 74, 1, 0x7A5C3E)
            c.fill(0, 10, 74, 4, 0x5F4630); c.fill(0, 13, 74, 1, 0x47331F)
            // Papers and mugs at the places, a speakerphone in the middle.
            for (i, x) in OfficePlan.meetingX.enumerated() {
                let px = Int(x) - 82 - 2
                c.fill(px, 2, 4, 2, 0xEDEDE6); c.fill(px + 1, 6, 3, 2, 0xEDEDE6)
                if i % 2 == 0 { c.fill(px + 5, 2, 2, 2, 0xE9E4DA) }
            }
            c.fill(34, 4, 6, 2, 0x2A2D33); c.dot(36, 4, 0x5BD16B)
        }
    }
    static func sofa() -> CGImage {
        OfficeSprites.image("sofa", (42, 18)) { c in
            c.fill(0, 0, 42, 7, 0x2F6B66); c.fill(1, 0, 40, 1, 0x3F857F)
            c.fill(0, 7, 42, 7, 0x3A7A74); c.fill(14, 7, 1, 7, 0x2F6B66); c.fill(27, 7, 1, 7, 0x2F6B66)
            c.fill(0, 14, 42, 4, 0x28524E)
            c.fill(0, 3, 4, 15, 0x285A55); c.fill(38, 3, 4, 15, 0x285A55); c.fill(0, 3, 4, 1, 0x3F857F); c.fill(38, 3, 4, 1, 0x3F857F)
        }
    }
    static func beanBag(_ purple: Bool) -> CGImage {
        let (base, light, dark): (UInt32, UInt32, UInt32) = purple ? (0x7A58A8, 0x9471C2, 0x5B4080) : (0xC9952F, 0xE0B04A, 0x9C7022)
        return OfficeSprites.image("beanBag|\(purple)", (14, 9)) { c in
            c.fill(2, 0, 10, 9, base); c.fill(0, 2, 14, 6, base); c.fill(1, 1, 12, 7, base)
            c.fill(3, 1, 6, 2, light); c.fill(1, 7, 12, 1, dark); c.fill(3, 8, 8, 1, dark)
        }
    }
    static func pottedPlant() -> CGImage { OfficeSprites.image("plant", (6, 8)) { c in plant(c, 0, 0) } }
    static let shadow = OfficeSprites.image("shadow", (10, 3)) { c in
        c.fill(2, 0, 6, 3, 0x000000, alpha: 0.32); c.fill(0, 1, 10, 1, 0x000000, alpha: 0.32)
    }

    // MARK: People

    /// Marks that make a face: Claude's eyes, the Codex prompt, and eyewear over them.
    private static let faceMarks: Set<Character> = ["E", "L", "g", "G", "R"]

    /// A mascot turned away (no face) or to one side (the face moves a pixel that way).
    static func turn(_ rows: [[Character]], _ facing: OfficeFacing) -> [[Character]] {
        var rows = rows
        switch facing {
        case .down: return rows
        case .up:
            for y in rows.indices { for x in rows[y].indices where faceMarks.contains(rows[y][x]) { rows[y][x] = "#" } }
            return rows
        case .left, .right:
            // The whole face moves a pixel, or stays when part of it would leave the head (wide shades at the edge).
            let dx = facing == .left ? -1 : 1
            var face: [(Int, Int, Character)] = []
            for y in rows.indices { for x in rows[y].indices where faceMarks.contains(rows[y][x]) { face.append((x, y, rows[y][x])) } }
            let fits = face.allSatisfy { x, y, _ in
                rows[y].indices.contains(x + dx) && (rows[y][x + dx] == "#" || faceMarks.contains(rows[y][x + dx]))
            }
            guard fits else { return rows }
            for (x, y, _) in face { rows[y][x] = "#" }
            for (x, y, mark) in face { rows[y][x + dx] = mark }
            return rows
        }
    }
    /// Sitting on a sofa, a bench or a bean bag: the legs fold away.
    static func sit(_ rows: [[Character]], _ provider: SessionProvider) -> [[Character]] {
        guard provider == .claude else { return rows }
        var rows = rows
        for y in 10..<min(12, rows.count) { rows[y] = Array(repeating: ".", count: rows[y].count) }
        return rows
    }
    static func mascot(_ rows: [[Character]], provider: SessionProvider, hat: Int, awake: Double, white: Bool = false) -> CGImage {
        let dither = [[0.125, 0.625], [0.875, 0.375]]
        let key = "m|\(provider.rawValue)|\(hat)|\(awake)|\(white)|" + String(rows.joined())
        return OfficeSprites.grid(key, rows) { mark, x, y in
            white ? 0xF4F5F7 : SessionMascot.rgb(mark, provider: provider, hat: hat, awake: dither[y % 2][x % 2] < awake)
        }
    }
    /// A helper: a small orange figure in a cap the colour of its session's hat.
    static let helperRows = ["..HHHH..", ".HHHHHH.", ".######.", ".#E##E#.", "########", ".######.", ".#.##.#."]
    static func helper(hat: Int, facing: OfficeFacing, dissolve: Int) -> CGImage {
        var rows = helperRows.map(Array.init)
        if facing == .up { rows = rows.map { $0.map { $0 == "E" ? "#" : $0 } } }
        let share = 1 - Double(dissolve) / 5
        return OfficeSprites.grid("helper|\(hat)|\(facing)|\(dissolve)", rows) { mark, x, y in
            if dissolve > 0 && SessionMascot.order(x, y, hat) >= share { return nil }
            return mark == "H" ? SessionMascot.hats[hat % SessionMascot.hats.count] : mark == "E" ? 0x1C1A19 : orange
        }
    }

    // MARK: Signs, 1 pt pixels

    static let bubbleRows = [".#########.", "#.........#", "#.........#", "#.........#", "#.........#", "#.........#", "#.........#", ".####.####.", ".....##....", "......#...."]
    static func bubble(_ rgb: UInt32) -> CGImage {
        OfficeSprites.image("bubble|\(rgb)", (11, 10)) { c in
            c.fill(1, 1, 9, 6, 0xF4F1EA)
            c.rows(bubbleRows, at: 0, 0, ["#": rgb])
            c.rows(SessionMascot.question, at: 3, 1, ["#": rgb])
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
            c.fill(2, 0, 5, 9, 0x2A2630); c.fill(0, 2, 9, 5, 0x2A2630); c.fill(1, 1, 7, 7, 0x2A2630)
            c.fill(2, 1, 5, 7, 0xF2EEE4); c.fill(1, 2, 7, 5, 0xF2EEE4)
            let ways = [(0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1)]
            for step in 1...3 { c.dot(4 + ways[m].0 * step, 4 + ways[m].1 * step, 0x2A2630) }
            for step in 1...2 { c.dot(4 + ways[h].0 * step, 4 + ways[h].1 * step, 0xC8403A) }
            c.dot(4, 4, 0x2A2630)
        }
    }
    static func steam(_ frame: Int) -> CGImage {
        OfficeSprites.image("steam|\(frame)", (4, 6)) { c in
            let rows = [[".#..", "..#.", ".#..", "....", "..#.", ".#.."], ["..#.", ".#..", "..#.", ".#..", "....", "..#."], ["....", ".#..", "..#.", ".#..", "..#.", "...."]]
            c.rows(rows[frame % 3], at: 0, 0, ["#": 0xDADDE2])
        }
    }
    static func paper(_ failed: Bool) -> CGImage {
        OfficeSprites.image("paper|\(failed)", (4, 3)) { c in c.fill(0, 0, 4, 3, 0xF4F1EA); c.fill(1, 1, 2, 1, failed ? red : green) }
    }
}

// MARK: - A frame of the office

/// One image to draw: in points, with its alpha.
struct OfficeDraw {
    var image: CGImage
    var rect: CGRect
    var alpha: CGFloat = 1
}

/// A person you can point at and click: where it is on screen and what it says.
struct OfficeFigure: Identifiable {
    var id: String
    var session: Session
    /// The middle of the figure, in points.
    var center: CGPoint
    var helper: Bool
    var tag: String
    var tooltip: String
    var spoken: String
}

struct OfficeFrame {
    var draws: [OfficeDraw] = []
    var figures: [OfficeFigure] = []
}

/// What the office looks like at time `t`: built outside the view so the view builder stays simple.
struct OfficeScene {
    var sessions: [Session] = []
    var walkers: [OfficeDirector.Walker] = []
    var desks: [String: Int] = [:]
    var tray: [Bool] = []
    var moments: [String: SessionMoment] = [:]
    var running: [String: SessionTool] = [:]
    var agents: [String: Int] = [:]

    private struct Item { var base: Double; var x: Double; var draws: [OfficeDraw] }

    func frame(at t: TimeInterval, motion: Bool) -> OfficeFrame {
        let s = OfficeLayout.scale
        func rect(_ x: Double, _ y: Double, _ image: CGImage, pixel: CGFloat = OfficeLayout.scale) -> CGRect {
            CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: CGFloat(image.width) * pixel, height: CGFloat(image.height) * pixel)
        }
        let byKey = Dictionary(sessions.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var items: [Item] = []
        var signs: [OfficeDraw] = []
        var figures: [OfficeFigure] = []
        func add(_ base: Double, _ x: Double, _ draws: [OfficeDraw]) { items.append(Item(base: base, x: x, draws: draws)) }

        // Who sits working at each desk, for the laptop light.
        var lit = Set<Int>()
        for walker in walkers where !walker.isHelper && !walker.walking(at: t) {
            if case .desk(let d) = walker.place, byKey[walker.key]?.state != .idle { lit.insert(d) }
        }
        // Furniture.
        for d in 0..<OfficePlan.desks {
            let p = OfficePlan.seat(d)
            let desk = OfficeArt.desk(d, on: lit.contains(d)), chair = OfficeArt.chair()
            add(p.y - 1, p.x, [OfficeDraw(image: chair, rect: rect(p.x - 5, p.y - 11, chair))])
            add(p.y + 6, p.x, [OfficeDraw(image: desk, rect: rect(p.x - 11, p.y - 6, desk))])
        }
        let bossChair = OfficeArt.bossChair(), bossDesk = OfficeArt.bossDesk()
        let visitors = walkers.contains { if case .boss = $0.place { return !$0.walking(at: t) }; return false }
        let boss = OfficeArt.boss(lookingDown: visitors)
        add(54, 30, [OfficeDraw(image: bossChair, rect: rect(22, 42, bossChair))])
        add(56, 30, [OfficeDraw(image: boss, rect: rect(22, 44, boss))])
        add(62, 30, [OfficeDraw(image: bossDesk, rect: rect(12, 50, bossDesk))])
        // Reports in the tray, a pixel each, up to six in the stack.
        for (i, failed) in tray.prefix(6).enumerated() {
            let sheet = OfficeArt.paper(failed)
            signs.append(OfficeDraw(image: sheet, rect: rect(39 + Double(i % 2), 53.0 - Double(i), sheet)))
        }
        let table = OfficeArt.meetingTable()
        add(64, 119, [OfficeDraw(image: table, rect: rect(82, 50, table))])
        for (i, x) in OfficePlan.meetingX.enumerated() {
            let chair = OfficeArt.chair()
            add(53, x, [OfficeDraw(image: chair, rect: rect(x - 5, 43, chair))])
            add(76, x + Double(i) * 0.01, [OfficeDraw(image: chair, rect: rect(x - 5, 66, chair))])
        }
        let sofa = OfficeArt.sofa()
        add(40, 215, [OfficeDraw(image: sofa, rect: rect(194, 28, sofa))])
        for (i, x) in [199.0, 221].enumerated() {
            let bag = OfficeArt.beanBag(i == 1)
            add(79, x, [OfficeDraw(image: bag, rect: rect(x, 73, bag))])
        }

        // People.
        let reduce = !motion
        for walker in walkers {
            guard let session = byKey[walker.session] else { continue }
            let hat = SessionStore.hat(for: session.id, count: SessionMascot.hats.count)
            let walking = walker.walking(at: t)
            let point = walker.position(at: t)
            let spot = OfficePlan.spot(walker.place)
            let facing = walking ? (walker.trip?.facing(at: t) ?? .down) : spot.facing
            let seated = !walking && spot.seated
            let bob = walking && Int((walker.trip?.walked(at: t) ?? 0) / 4) % 2 == 1 ? -1.0 : 0
            if walker.isHelper {
                let dissolve = walker.vanishing.map { min(5, Int((t - $0) / (OfficeDirector.vanishTime / 5)) + 1) } ?? 0
                let image = OfficeArt.helper(hat: hat, facing: facing, dissolve: dissolve)
                // Seated helpers sit up so their eyes clear the table; they nod as they talk.
                // Behind the table they sit up so their eyes clear it; in front of it their heads clear the chair backs.
                var lift = seated ? (facing == .down ? 2.0 : 5) : 0
                if !walking && motion, Int(t / SessionLook.tick + Double(hat + walker.key.count)) % 4 == 0 { lift += 1 }
                var draws: [OfficeDraw] = []
                if !seated { draws.append(OfficeDraw(image: OfficeArt.shadow, rect: rect(point.x - 5, point.y - 1, OfficeArt.shadow), alpha: 0.7)) }
                draws.append(OfficeDraw(image: image, rect: rect(point.x - 4, point.y - 7 - lift + bob, image)))
                add(point.y, point.x, draws)
                figures.append(OfficeFigure(id: walker.key, session: session, center: CGPoint(x: point.x * Double(s), y: (point.y - 4) * Double(s)),
                                            helper: true, tag: "", tooltip: SessionStore.tooltip(session, agents: agents[session.key] ?? 0), spoken: ""))
                continue
            }
            var look = SessionLook.of(session, moment: moments[session.key], tool: running[session.key], now: t, motion: motion)
            look.reveal = 1
            if walking {
                look.lift = 1; look.typing = .none; look.armUp = false; look.eyesClosed = false; look.awake = 1; look.hint = .none
                look.cursor = true; look.cursorShift = 0
                if session.provider == .claude { look.legs = Int((walker.trip?.walked(at: t) ?? 0) / 4) % 2 == 0 ? .leftUp : .rightUp }
            }
            var rows = SessionMascot.pose(session.provider, look: look, lookUp: false, outfit: SessionOutfit.of(session.id))
            rows = OfficeArt.turn(rows, facing)
            let soft: Bool
            switch walker.place { case .lounge, .bench: soft = seated; default: soft = false }
            if soft { rows = OfficeArt.sit(rows, session.provider) }
            let image = OfficeArt.mascot(rows, provider: session.provider, hat: hat, awake: look.awake)
            var dy = Double(1 - look.lift) + bob
            // At a desk or the meeting table people sit tall, so the table hides only their legs.
            if seated && !soft { dy -= 2 }
            if session.provider == .codex { dy -= 2 }
            if soft && session.provider == .claude { dy += 2 }
            let top = point.y - 12 + dy, left = point.x - 8 + Double(look.shake)
            var draws: [OfficeDraw] = []
            if !seated { draws.append(OfficeDraw(image: OfficeArt.shadow, rect: rect(point.x - 5, point.y - 1, OfficeArt.shadow))) }
            draws.append(OfficeDraw(image: image, rect: rect(left, top, image)))
            // A report in hand on the way to the tray.
            if case .inbox = walker.place, session.unseen == true {
                let sheet = OfficeArt.paper(session.outcome == .failed)
                draws.append(OfficeDraw(image: sheet, rect: rect(point.x + (facing == .left ? -9 : 5), point.y - 6, sheet)))
            }
            add(point.y, point.x, draws)
            signs += self.signs(session, look: look, walker: walker, walking: walking, at: point, top: top, t: t, reduce: reduce)
            figures.append(OfficeFigure(id: walker.key, session: session, center: CGPoint(x: point.x * Double(s), y: (point.y - 6) * Double(s)),
                                        helper: false, tag: OfficeScene.tag(session, now: t), tooltip: SessionStore.tooltip(session, agents: agents[session.key] ?? 0),
                                        spoken: SessionStore.spokenLabel(session, agents: agents[session.key] ?? 0, now: t) + ", " + OfficePlan.spokenPlace(walker.place, walking: walking)))
        }
        // "+N" over a meeting with more helpers than are drawn.
        for (key, count) in agents where count > OfficeDirector.shownHelpers {
            guard let last = walkers.first(where: { $0.key == key + "#\(OfficeDirector.shownHelpers - 1)" }) else { continue }
            let p = last.position(at: t), badge = OfficeArt.label("+\(count - OfficeDirector.shownHelpers)", OfficeArt.orange)
            signs.append(OfficeDraw(image: badge, rect: rect(p.x + 3, p.y - 13, badge, pixel: 1)))
        }
        // The clock and the coffee machine.
        let calendar = Calendar.current, date = Date(timeIntervalSince1970: t)
        let clock = OfficeArt.clock(hour: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date))
        signs.append(OfficeDraw(image: clock, rect: rect(52, 6, clock)))
        let coffee = walkers.contains { $0.place == .lounge(0) && !$0.walking(at: t) && !$0.isHelper }
        if coffee && motion {
            let steam = OfficeArt.steam(Int(t / SessionLook.tick))
            signs.append(OfficeDraw(image: steam, rect: rect(174, 20, steam)))
        }

        items.sort { $0.base != $1.base ? $0.base < $1.base : $0.x < $1.x }
        var frame = OfficeFrame()
        frame.draws = items.flatMap(\.draws) + signs
        frame.figures = figures
        return frame
    }

    /// Over a person's head: the running tool or the check and "!" of Sessions, z's while asleep, "?" for a silent session,
    /// a bubble while waiting for you (red once it is starving), the light of an unseen result.
    private func signs(_ session: Session, look: SessionLook, walker: OfficeDirector.Walker, walking: Bool, at point: OfficePoint,
                       top: Double, t: TimeInterval, reduce: Bool) -> [OfficeDraw] {
        let s = OfficeLayout.scale
        func at(_ x: Double, _ y: Double, _ image: CGImage) -> OfficeDraw {
            OfficeDraw(image: image, rect: CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: CGFloat(image.width), height: CGFloat(image.height)))
        }
        var out: [OfficeDraw] = []
        if walker.place.isQueue && !walking {
            let starving = t - session.changed >= 300
            out.append(at(point.x - 2.5, top - 6, OfficeArt.bubble(starving ? OfficeArt.red : OfficeArt.orange)))
            return out
        }
        guard !walking else { return out }
        let x = point.x + 7, y = top + 1
        switch look.hint {
        case .none: break
        case .check: out.append(at(x, y, OfficeSprites.icon("check", SessionMascot.check, OfficeArt.green)))
        case .tool(let kind): out.append(at(x, y, OfficeSprites.icon("tool\(kind)", SessionMascot.tools[kind] ?? [], 0xB4B9C0)))
        case .alert: out.append(at(x, y, OfficeSprites.icon("alert", SessionMascot.alert, OfficeArt.red)))
        case .question: out.append(at(x, y, OfficeSprites.icon("question", SessionMascot.question, 0x8A9098)))
        case .sleep(let depth):
            for i in 0..<depth { out.append(at(x + Double(i) * 2.5, y - Double(i) * 3, OfficeSprites.icon("zed", SessionMascot.zed, 0x8A9098))) }
        }
        if look.light == .unseen || look.light == .failed {
            let light = OfficeSprites.image("light|\(look.light == .failed)", (2, 2)) { c in c.fill(0, 0, 2, 2, look.light == .failed ? OfficeArt.red : OfficeArt.green) }
            out.append(OfficeDraw(image: light, rect: CGRect(x: CGFloat(point.x - 1) * s, y: CGFloat(top - 3) * s, width: 2 * s, height: 2 * s)))
        }
        return out
    }

    /// The name tag shown under the pointer: the title or folder, and the status.
    static func tag(_ session: Session, now: TimeInterval) -> String {
        let name = session.title ?? session.name
        let short = name.count > 28 ? String(name.prefix(27)) + "…" : name
        return short + "\n" + SessionStore.status(session, now: now)
    }
}

// MARK: - Views

/// The room behind everyone: floors, walls and things nobody walks behind. Redrawn only when the hour or the window changes.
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

/// The office at one moment, without buttons: for README pictures and checks of the drawing.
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

/// A person as a button: the name tag shows under the pointer, a white frame flashes on click.
private struct OfficeFigureButton: View {
    let figure: OfficeFigure
    let open: (Session) -> Void
    private let hovered = State(initialValue: false)
    private let flash = State(initialValue: false)
    var body: some View {
        let size = figure.helper ? CGSize(width: 18, height: 16) : CGSize(width: 28, height: 30)
        Button {
            flash.wrappedValue = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { flash.wrappedValue = false }
            open(figure.session)
        } label: {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(flash.wrappedValue ? Color(rgb: 0xE6E8EB) : .clear, lineWidth: 1.5)
                .contentShape(Rectangle())
                .frame(width: size.width, height: size.height)
        }
        .buttonStyle(.plain)
        .onHover { hovered.wrappedValue = $0 }
        .overlay(alignment: .bottom) {
            if hovered.wrappedValue && !figure.tag.isEmpty {
                Text(figure.tag)
                    .font(.system(size: 9, design: .monospaced)).foregroundColor(Color(rgb: 0xE6E8EB))
                    .multilineTextAlignment(.center).lineLimit(2).fixedSize()
                    .padding(.horizontal, 5).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(rgb: 0x15161A).opacity(0.92)))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color(rgb: 0x3A3D42), lineWidth: 1))
                    .offset(OfficeFigureButton.tagOffset(figure, size: size))
                    .allowsHitTesting(false)
            }
        }
        .help(figure.tooltip)
        .accessibilityLabel(figure.spoken)
        .accessibilityHidden(figure.helper)
    }
    /// Above the figure, kept inside the window: near an edge the tag moves in, near the top it goes below the figure.
    static func tagOffset(_ figure: OfficeFigure, size: CGSize) -> CGSize {
        let longest = CGFloat(figure.tag.split(separator: "\n").map(\.count).max() ?? 0)
        let half = longest * 2.8 + 8, height: CGFloat = 32
        let x = min(max(figure.center.x, half + 4), OfficeLayout.size.width - half - 4) - figure.center.x
        let above = figure.center.y - size.height / 2 - height > 4
        return CGSize(width: x, height: above ? -size.height - 2 : height + 4)
    }
}

/// The first click on a person opens the session even when Limitwick is not the active app.
final class OfficeHostingView: NSHostingView<OfficeView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct OfficeView: View {
    var scene = OfficeScene()
    /// False while other windows cover the whole window: nothing moves and the clock keeps its idle step.
    var visible = true
    var hour = 12
    var busyUntil: TimeInterval = 0
    var open: (Session) -> Void = { _ in }
    var markAllSeen: () -> Void = {}
    var hide: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let motion = !reduceMotion && visible
        let clock = OfficeView.clock(scene, busyUntil: busyUntil, motion: motion)
        ZStack(alignment: .topLeading) {
            OfficeRoomView(hour: hour)
            TimelineView(SessionClock(fastUntil: clock.fastUntil, step: clock.step, fast: 1.0 / 30)) { context in
                let frame = scene.frame(at: context.date.timeIntervalSince1970, motion: motion)
                ZStack(alignment: .topLeading) {
                    OfficeDrawingView(draws: frame.draws)
                    ForEach(frame.figures) { figure in
                        OfficeFigureButton(figure: figure, open: open).position(figure.center)
                    }
                }
            }
            if scene.sessions.isEmpty {
                Text("Sessions from the last 24 hours work here. They need the activity hooks from Settings.")
                    .font(.system(size: 11, design: .monospaced)).foregroundColor(Color(rgb: 0x9AA0A8))
                    .multilineTextAlignment(.center).frame(width: 300)
                    .padding(8).background(RoundedRectangle(cornerRadius: 4).fill(Color(rgb: 0x15161A).opacity(0.85)))
                    .position(x: OfficeLayout.size.width / 2, y: 152 * OfficeLayout.scale)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: OfficeLayout.size.width, height: OfficeLayout.size.height)
        .background(SessionWindowDrag())
        .background(Color(rgb: OfficeArt.void))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            Button("Mark All as Seen", action: markAllSeen).disabled(!scene.sessions.contains { $0.unseen != nil })
            Button("Hide Office", action: hide)
        }
    }
    /// Fast steps while someone walks or a moment plays; the steps of the Sessions window otherwise,
    /// and a little quicker while helpers talk or the coffee steams.
    static func clock(_ scene: OfficeScene, busyUntil: TimeInterval, motion: Bool) -> (fastUntil: TimeInterval, step: TimeInterval) {
        let now = Date().timeIntervalSince1970
        var clock = SessionLook.clock(scene.sessions, moments: scene.moments, running: scene.running, now: now, motion: motion)
        guard motion else { return clock }
        if busyUntil > now { clock.fastUntil = max(clock.fastUntil, busyUntil) }
        let talking = scene.walkers.contains { $0.isHelper || $0.place == .lounge(0) }
        if talking { clock.step = min(clock.step, SessionLook.tick) }
        return clock
    }
}
