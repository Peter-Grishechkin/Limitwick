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
        // Furniture always behind the people at it: desk and meeting chairs, the boss's chair, the sofa, bean bags.
        let chair = chairRows
        for d in 0..<OfficePlan.desks { let p = OfficePlan.seat(d); c.rows(chair, at: Int(p.x) - 5, Int(p.y) - 11, chairPalette) }
        for x in OfficePlan.meetingX { c.rows(chair, at: Int(x) - 5, 43, chairPalette) }
        drawBossChair(c, 22, 42)
        drawSofa(c, 194, 28)
        drawBeanBag(c, 199, 73, purple: false); drawBeanBag(c, 221, 73, purple: true)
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
    /// `glow` is 0 with the laptop off; 1 and 2 are its flicker while someone types.
    static func desk(_ index: Int, glow: Int) -> CGImage {
        let on = glow > 0
        return OfficeSprites.image("desk|\(index % 4)|\(glow)", (22, 12)) { c in
            c.fill(0, 2, 22, 6, 0x9A7350); c.fill(0, 2, 22, 1, 0xAE8660); c.fill(0, 7, 22, 1, 0x8A6646)
            c.fill(0, 8, 22, 4, 0x6D4F35); c.fill(0, 8, 22, 1, 0x5E432C); c.fill(0, 11, 22, 1, 0x4C3725)
            c.fill(1, 9, 1, 2, 0x5E432C); c.fill(20, 9, 1, 2, 0x5E432C)
            // The laptop lid, seen from behind; a lit screen spills light over its top edge and onto the desk.
            c.fill(8, 0, 6, 2, on ? 0x5B616B : 0x3E434B); c.fill(8, 0, 6, 1, glow == 2 ? 0xD6F4FF : on ? 0x9FE1FF : 0x50555E)
            if on { c.dot(10, 1, 0xDDE6EE); c.dot(11, 1, 0xDDE6EE); c.fill(glow == 2 ? 6 : 7, 2, glow == 2 ? 10 : 8, 1, 0xC09A70) }
            switch index % 4 {
            case 0: c.fill(2, 3, 2, 2, 0xE9E4DA); c.dot(4, 3, 0xE9E4DA); c.dot(2, 3, 0xB0503A)
            case 1: c.fill(17, 3, 3, 2, 0xB4693E); c.fill(17, 1, 3, 2, 0x5DAA5A); c.dot(16, 2, 0x4E9A4E)
            case 2: c.fill(2, 4, 4, 2, 0xEDEDE6); c.fill(3, 3, 4, 2, 0xF7F7F0)
            default: c.fill(18, 4, 2, 2, 0x3A3D42); c.fill(18, 1, 1, 3, 0x3A3D42); c.fill(18, 1, 3, 1, 0xD9B44A)
            }
        }
    }
    /// The back of an office chair: 10 × 7.
    static let chairRows = [".kkkkkkkk.", "cccccccccc", "cccccccccc", "cccccccccc", "cccccccccc", ".cccccccc.", "..dddddd.."]
    static let chairPalette: [Character: UInt32] = ["c": 0x30343C, "k": 0x464B55, "d": 0x23262C]
    static func chair() -> CGImage { OfficeSprites.image("chair", (10, 7)) { c in c.rows(chairRows, at: 0, 0, chairPalette) } }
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
    static func drawBossChair(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x + 2, y, 12, 9, 0x4A2E2E); c.fill(x + 1, y + 2, 14, 6, 0x4A2E2E); c.fill(x + 2, y, 12, 1, 0x6A4444); c.fill(x + 3, y + 9, 10, 1, 0x2E1C1C)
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
    static func drawSofa(_ c: PixelCanvas, _ x: Int, _ y: Int) {
        c.fill(x, y, 42, 7, 0x2F6B66); c.fill(x + 1, y, 40, 1, 0x3F857F)
        c.fill(x, y + 7, 42, 7, 0x3A7A74); c.fill(x + 14, y + 7, 1, 7, 0x2F6B66); c.fill(x + 27, y + 7, 1, 7, 0x2F6B66)
        c.fill(x, y + 14, 42, 4, 0x28524E)
        c.fill(x, y + 3, 4, 15, 0x285A55); c.fill(x + 38, y + 3, 4, 15, 0x285A55); c.fill(x, y + 3, 4, 1, 0x3F857F); c.fill(x + 38, y + 3, 4, 1, 0x3F857F)
    }
    static func drawBeanBag(_ c: PixelCanvas, _ x: Int, _ y: Int, purple: Bool) {
        let (base, light, dark): (UInt32, UInt32, UInt32) = purple ? (0x7A58A8, 0x9471C2, 0x5B4080) : (0xC9952F, 0xE0B04A, 0x9C7022)
        c.fill(x + 2, y, 10, 9, base); c.fill(x, y + 2, 14, 6, base); c.fill(x + 1, y + 1, 12, 7, base)
        c.fill(x + 3, y + 1, 6, 2, light); c.fill(x + 1, y + 7, 12, 1, dark); c.fill(x + 3, y + 8, 8, 1, dark)
    }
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
    static let question = OfficeSprites.image("question", (6, 7)) { c in c.rows([".####.", "##..##", "....##", "...##.", "..##..", "......", "..##.."], at: 0, 0, ["#": 0xB6BEC9]) }
    static func zed(big: Bool) -> CGImage {
        OfficeSprites.image("zed|\(big)", (big ? 5 : 3, big ? 5 : 3)) { c in c.rows(big ? ["#####", "...#.", "..#..", ".#...", "#####"] : ["###", ".#.", "###"], at: 0, 0, ["#": 0xB6BEC9]) }
    }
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
            c.fill(2, 0, 5, 9, 0x2A2630); c.fill(0, 2, 9, 5, 0x2A2630); c.fill(1, 1, 7, 7, 0x2A2630)
            c.fill(2, 1, 5, 7, 0xF2EEE4); c.fill(1, 2, 7, 5, 0xF2EEE4)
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
        OfficeSprites.image("paper|\(failed)", (4, 3)) { c in c.fill(0, 0, 4, 3, 0xF4F1EA); c.fill(1, 1, 2, 1, failed ? red : green) }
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
    private static let helperClip = MotionClip<HelperPose>(cuts: [MotionCut(pose: HelperPose(), hold: 10), MotionCut(pose: HelperPose(nod: true), hold: 3), MotionCut(pose: HelperPose(), hold: 3),
        MotionCut(pose: HelperPose(nod: true), hold: 3), MotionCut(pose: HelperPose(), hold: 9), MotionCut(pose: HelperPose(blink: true), hold: 2), MotionCut(pose: HelperPose(), hold: 18)])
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
                let lift = seated ? (facing == .down ? 2.0 : 4) : 0
                var draws: [OfficeDraw] = []
                if !seated { draws.append(OfficeDraw(id: "shadow:" + key, image: OfficeArt.shadow, rect: rect(point.x - 5, point.y - 1, OfficeArt.shadow), alpha: 0.7)) }
                draws.append(OfficeDraw(id: "w:" + key, image: image, rect: rect(point.x - 6, point.y - 13 - lift, image)))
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
            signs.append(OfficeDraw(id: "tray\(i)", image: sheet, rect: rect(39 + Double(i % 2), 53.0 - Double(i), sheet)))
        }
        let table = OfficeArt.meetingTable()
        add(64, 119, [OfficeDraw(id: "table", image: table, rect: rect(82, 50, table))])
        for (i, x) in OfficePlan.meetingX.enumerated() {
            let chair = OfficeArt.chair()
            add(76, x, [OfficeDraw(id: "meetingChair\(i)", image: chair, rect: rect(x - 5, 66, chair))])
        }
        // "+N" over a meeting with more helpers than are drawn.
        for (key, count) in agents where count > OfficeDirector.shownHelpers {
            guard let last = walkers.first(where: { $0.key == key + "#\(OfficeDirector.shownHelpers - 1)" }) else { continue }
            let p = last.position(at: t), badge = OfficeArt.label("+\(count - OfficeDirector.shownHelpers)", OfficeArt.orange)
            signs.append(OfficeDraw(id: "badge:" + key, image: badge, rect: rect(p.x + 4, p.y - 17, badge, pixel: 1)))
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
            for i in 0..<depth { out.append(at("zed\(i)", point.x + 7 + Double(i) * 2.5, top + 3 - Double(i) * 3, OfficeArt.zed(big: i == 1))) }
        case .lost: out.append(at("hint", point.x + 7, top, OfficeArt.question))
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
