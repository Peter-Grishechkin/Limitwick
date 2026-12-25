import Foundation
import CoreGraphics

// The Office drawing: faces stay visible at a desk, a figure turned away has none, walks have four drawings, and with everyone
// asleep nothing in the room moves.

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    if !condition() { fatalError("FAILED (line \(line)): \(message)") }
}

@main struct OfficeArtTests {
    /// The rows a face takes in the picture of a person: those that change with its expression.
    static func faceRows(_ wearer: MascotWearer, _ pose: OfficePose) -> [Int] {
        var other = pose; other.eyes = pose.eyes == .crossed ? .wide : .crossed
        let a = OfficePeople.draw(wearer, pose), b = OfficePeople.draw(wearer, other)
        return (0..<a.height).filter { y in (0..<a.width).contains { a[$0, y] != b[$0, y] } }
    }
    @MainActor static func main() {
        let now: TimeInterval = 1_800_000_000
        for provider in [SessionProvider.claude, .codex] {
            let wearer = MascotWearer(provider)
            for facing in [OfficeFacing.down, .left, .right, .up] {
                let steps = (0..<4).map { OfficePeople.walk($0, facing, provider) }
                let pictures = steps.map { OfficePeople.draw(wearer, $0).pixels }
                check(pictures[0] != pictures[2] && (0..<4).allSatisfy { pictures[$0] != pictures[($0 + 1) % 4] }, "\(provider) walks \(facing): every step is a change")
                check(steps.allSatisfy { faceRows(wearer, $0).isEmpty == (facing == .up) }, "\(provider) turned \(facing): a face unless it is turned away")
            }
            for act in MascotMotion.all {
                for seated in [false, true] {
                    let clip = OfficePeople.clip(act, seated: seated, provider)
                    check(clip.once == act.once || clip.cuts.count == 1, "\(provider) \(act): plays like its tile")
                    check(clip.once || 48 % clip.ticks == 0, "\(provider) \(act): \(clip.ticks) ticks fit the README loop")
                    check(clip.once || clip.cuts.count == 1 || clip.cuts.allSatisfy { $0.hold % 2 == 0 }, "\(provider) \(act): a loop changes on even ticks")
                    check(clip.changesPerSecond <= (clip.once ? 7.5 : 6.25) + 0.001, "\(provider) \(act): \(clip.changesPerSecond) pictures a second")
                }
            }
        }
        check(48 % OfficePeople.bossListens.ticks == 0 && OfficePeople.bossListens.changesPerSecond < 3, "the boss")
        check(OfficeArt.label("+12", OfficeArt.orange).width == 13, "three characters of four pixels and a margin")
        for kind in [ToolKind.edit, .shell, .read, .search, .web, .agent, .plan, .mcp, .other] {
            let (rows, palette) = OfficeArt.icon(.tool(kind))
            check(rows.count <= 8 && rows.allSatisfy { $0.count == 9 && $0.allSatisfy { $0 == "." || palette[$0] != nil } }, "\(kind): an icon of its colours that fits its bubble")
        }

        // At a desk, the eyes and the Codex prompt are above the desk and clear of the laptop lid, whatever the person does there.
        for provider in [SessionProvider.claude, .codex] {
            let session = Session(provider: provider, id: "face-\(provider.rawValue)", name: "x", state: .working, started: now - 60, turnStarted: now - 60, changed: now - 60)
            let office = OfficeDirector()
            office.update([session], now: now, animate: false)
            let desk = office.desks[session.key]!, s = OfficeLayout.scale
            for (tool, step) in [(nil, 0), (SessionTool(id: "a", kind: .shell), 0), (SessionTool(id: "a", kind: .shell), 12), (SessionTool(id: "a", kind: .read), 6)] as [(SessionTool?, Int)] {
                let time = now + Double(step) * MotionClock.tick + 0.01
                let scene = OfficeScene(sessions: [session], walkers: Array(office.walkers.values), desks: office.desks, running: tool.map { [session.key: $0] } ?? [:])
                let draws = scene.frame(at: time, motion: true).draws
                guard let person = draws.first(where: { $0.id == "w:" + session.key }), let front = draws.first(where: { $0.id == "desk\(desk)" }) else {
                    check(false, "\(provider): person and desk are drawn"); continue
                }
                let look = SessionLook.of(session, moment: nil, tool: tool, now: time, motion: true)
                let rows = faceRows(MascotWearer(session), OfficePeople.clip(look.act, seated: true, provider).pose(at: look.tick!))
                // The lid starts at the top of the desk's picture; the last row of the Codex screen may dip behind it.
                let covered = rows.filter { person.rect.minY + CGFloat($0 + 1) * s > front.rect.minY }.count
                check(rows.count - covered >= 2 && covered <= (provider == .codex ? 1 : 0), "\(provider) \(look.act): \(covered) of \(rows.count) face rows behind the laptop")
                // The person is drawn before the desk, so the desk hides the legs.
                check(draws.firstIndex { $0.id == person.id }! < draws.firstIndex { $0.id == front.id }!, "\(provider): behind the desk")
            }
        }
        // Rest costs nothing: with everyone asleep the room asks for no next picture and draws the same one; work and walks do.
        do {
            func session(_ id: String, _ state: SessionState) -> Session { Session(provider: .claude, id: id, name: id, state: state, started: now - 60, turnStarted: now - 60, changed: now - 60) }
            func room(_ sessions: [Session], agents: [String: Int] = [:]) -> OfficeScene {
                let office = OfficeDirector()
                office.update(sessions, agents: agents, now: now, animate: false)
                return OfficeScene(sessions: sessions, walkers: Array(office.walkers.values), desks: office.desks, agents: agents)
            }
            let asleep = room([session("a", .idle), session("b", .idle)])
            check(asleep.next(at: now) == nil, "a sleeping office stands still")
            check(zip(asleep.frame(at: now, motion: true).draws, asleep.frame(at: now + 1.3, motion: true).draws).allSatisfy { $0.image === $1.image && $0.rect == $1.rect }, "and looks the same")
            check(room([]).next(at: now) == nil, "so does an empty one")
            for scene in [room([session("a", .working)]), room([session("a", .waiting)]), room([session("a", .working)], agents: ["claude:a": 2])] {
                check((1...4).contains(scene.next(at: now) ?? 0), "work moves at the pace of the steam or faster")
            }
            let office = OfficeDirector()
            office.update([session("a", .working)], now: now, animate: true)
            office.update([session("a", .waiting)], now: now + 6, animate: true)
            let walking = OfficeScene(sessions: [session("a", .waiting)], walkers: Array(office.walkers.values), desks: office.desks)
            check(walking.next(at: now + 6.5) == 1, "a walk steps with every tick")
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
