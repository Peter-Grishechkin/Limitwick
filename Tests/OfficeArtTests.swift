import Foundation
import CoreGraphics

// The Office drawing: faces stay visible at a desk, a figure turned away has none, a turned one keeps its face,
// and the little sprites have the sizes the layout counts on.

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    if !condition() { fatalError("FAILED (line \(line)): \(message)") }
}

@main struct OfficeArtTests {
    @MainActor static func main() {
        let face: Set<Character> = ["E", "L", "g", "G", "R"]
        func count(_ rows: [[Character]]) -> Int { rows.joined().filter { face.contains($0) }.count }
        for provider in [SessionProvider.claude, .codex] {
            for outfit in [SessionOutfit(), SessionOutfit(headwear: .crown, eyewear: .sunglasses), SessionOutfit(headwear: .headphones, eyewear: .monocle)] {
                let rows = SessionMascot.pose(provider, look: SessionLook(lift: 1), lookUp: false, outfit: outfit)
                check(count(OfficeArt.turn(rows, .up)) == 0, "\(provider) turned away shows no face")
                check(OfficeArt.turn(rows, .down) == rows, "facing you is the pose itself")
                for side in [OfficeFacing.left, .right] {
                    let turned = OfficeArt.turn(rows, side)
                    check(count(turned) == count(rows), "\(provider) turned \(side) keeps its face")
                    check(turned.map(\.count) == rows.map(\.count) && turned.count == rows.count, "same size")
                }
            }
        }
        check(OfficeArt.helperRows.allSatisfy { $0.count == 8 } && OfficeArt.helperRows.count == 7, "helpers are 8 × 7")
        check(OfficeArt.bubbleRows.allSatisfy { $0.count == 11 }, "the bubble rows are even")
        check(OfficeArt.boss(lookingDown: false).width == 16 && OfficeArt.boss(lookingDown: false).height == 12, "the boss is a mascot's size")
        check(OfficeArt.label("+12", OfficeArt.orange).width == 13, "three characters of four pixels and a margin")

        // At a desk, the eyes and the Codex prompt are above the desk and clear of the laptop lid.
        let now: TimeInterval = 1_800_000_000
        for provider in [SessionProvider.claude, .codex] {
            let session = Session(provider: provider, id: "face-\(provider.rawValue)", name: "x", state: .working, started: now - 60, turnStarted: now - 60, changed: now - 60)
            let office = OfficeDirector()
            office.update([session], now: now, animate: false)
            let desk = office.desks[session.key]!
            let scene = OfficeScene(sessions: [session], walkers: Array(office.walkers.values), desks: office.desks)
            let draws = scene.frame(at: now, motion: false).draws
            let s = OfficeLayout.scale
            let seat = OfficePlan.seat(desk)
            guard let person = draws.first(where: { $0.rect.width == 16 * s && $0.rect.height == 12 * s }),
                  let deskDraw = draws.first(where: { $0.rect.width == 22 * s && abs($0.rect.midX - CGFloat(seat.x) * s) < 1 }) else {
                check(false, "\(provider): person and desk are drawn"); continue
            }
            let lid = CGRect(x: deskDraw.rect.minX + 8 * s, y: deskDraw.rect.minY, width: 6 * s, height: 2 * s)
            let surface = deskDraw.rect.minY + 2 * s
            let rows = SessionMascot.pose(provider, look: SessionLook.of(session, moment: nil, now: now, motion: false), lookUp: false)
            for (y, row) in rows.enumerated() {
                for (x, mark) in row.enumerated() where mark == "E" {
                    let pixel = CGRect(x: person.rect.minX + CGFloat(x) * s, y: person.rect.minY + CGFloat(y) * s, width: s, height: s)
                    check(!pixel.intersects(lid), "\(provider): face pixel (\(x), \(y)) is not behind the laptop")
                    check(pixel.maxY <= surface, "\(provider): face pixel (\(x), \(y)) is above the desk")
                }
            }
            // The person is drawn before the desk, so the desk hides the legs.
            let order = draws.firstIndex { $0.rect == person.rect }!, deskOrder = draws.firstIndex { $0.rect == deskDraw.rect }!
            check(order < deskOrder, "\(provider): behind the desk")
        }
        // Someone walking out is no longer among the sessions shown, but is still drawn until the door.
        do {
            let leaver = Session(provider: .claude, id: "leaver", name: "x", state: .idle, started: now - 60, turnStarted: now - 60, changed: now - 60)
            let office = OfficeDirector()
            office.update([leaver], now: now, animate: true)
            office.update([], now: now + 1, animate: true)
            let scene = OfficeScene(sessions: [], departing: office.departing, walkers: Array(office.walkers.values))
            check(scene.frame(at: now + 2, motion: true).draws.contains { $0.id == "w:" + leaver.key }, "a leaver is drawn")
        }
        // Layers follow draws by id: no two draws share one.
        do {
            let a = Session(provider: .claude, id: "a", name: "a", state: .working, started: now, turnStarted: now, changed: now)
            let b = Session(provider: .codex, id: "b", name: "b", state: .waiting, started: now, turnStarted: now, changed: now)
            let office = OfficeDirector()
            office.update([a, b], agents: [a.key: 5], now: now, animate: false)
            let scene = OfficeScene(sessions: [a, b], walkers: Array(office.walkers.values), desks: office.desks, tray: [true, false], agents: [a.key: 5])
            let ids = scene.frame(at: now, motion: true).draws.map(\.id)
            check(Set(ids).count == ids.count, "unique draw ids")
        }
        print("Office art tests passed")
    }
}
