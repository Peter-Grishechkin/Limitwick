import Foundation

// The Office window model: the floor plan, where each session goes, desks that stay put, walks, reports and meetings.

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    if !condition() { fatalError("FAILED (line \(line)): \(message)") }
}

@main struct OfficeTests {
    static func main() {
        let t0: TimeInterval = 1_800_000_000
        func session(_ id: String, _ state: SessionState, changed: TimeInterval = t0, unseen: Bool? = nil,
                     finished: TimeInterval? = nil, outcome: SessionOutcome? = nil) -> Session {
            Session(provider: .claude, id: id, name: id, state: state, started: t0 - 600, turnStarted: changed, changed: changed,
                    unseen: unseen, finished: finished, outcome: outcome)
        }
        func key(_ id: String) -> String { "claude:" + id }

        // MARK: Floor plan
        func crosses(_ a: OfficePoint, _ b: OfficePoint, _ r: (Double, Double, Double, Double)) -> Bool {
            let (x, y, w, h) = r
            if a.y == b.y { return a.y > y && a.y < y + h && max(a.x, b.x) > x && min(a.x, b.x) < x + w }
            return a.x > x && a.x < x + w && max(a.y, b.y) > y && min(a.y, b.y) < y + h
        }
        func straight(_ path: [OfficePoint]) -> Bool { zip(path, path.dropFirst()).allSatisfy { $0.x == $1.x || $0.y == $1.y } }
        for walkway in OfficePlan.walkways {
            check(walkway.a.x == walkway.b.x || walkway.a.y == walkway.b.y, "walkways go across or down")
            for obstacle in OfficePlan.obstacles { check(!crosses(walkway.a, walkway.b, obstacle), "walkway \(walkway) crosses \(obstacle)") }
        }
        for place in OfficePlan.places {
            let spot = OfficePlan.spot(place)
            check(OfficeRoute.onWalkway(spot.approach), "\(place) is reached from a walkway")
            check(spot.approach.x == spot.point.x || spot.approach.y == spot.point.y, "the last steps to \(place) go straight")
            for obstacle in OfficePlan.obstacles { check(!crosses(spot.approach, spot.point, obstacle), "the way into \(place) crosses \(obstacle)") }
            if place != .door {
                // A figure is 16 pixels wide: it stays inside the outer walls.
                check(spot.point.x - 8 >= 3 && spot.point.x + 8 <= 237 && spot.point.y - 12 >= 22 && spot.point.y <= 190, "\(place) is inside the office")
            }
            let path = OfficeRoute.path(from: OfficePlan.entrance, to: place)
            check(path.first == OfficePlan.entrance && path.last == spot.point, "\(place) can be reached from the entrance")
            check(straight(path), "the way to \(place) goes across and down")
            for (a, b) in zip(path, path.dropFirst()) {
                for obstacle in OfficePlan.obstacles { check(!crosses(a, b, obstacle), "the way to \(place) crosses \(obstacle)") }
            }
        }
        // From one place to another: out by the way in, along the walkways, in by the way in.
        let across = OfficeRoute.path(from: OfficePlan.spot(.desk(0)).point, via: [OfficePlan.spot(.desk(0)).approach], to: .lounge(1))
        check(across.first == OfficePlan.seat(0) && across[1] == OfficePlan.spot(.desk(0)).approach && across.last == OfficePlan.spot(.lounge(1)).point, "desk to sofa")
        check(straight(across), "desk to sofa goes across and down")
        // Desks differ and sit in two rows.
        check(Set((0..<16).map(OfficePlan.seat)).count == 16, "16 desks")
        check(OfficePlan.seat(3).y == OfficePlan.seat(0).y && OfficePlan.seat(8).y > OfficePlan.seat(0).y, "rows of eight")

        // MARK: Walks
        let trip = OfficeTrip(points: [OfficePoint(0, 0), OfficePoint(12, 0), OfficePoint(12, 12)], start: t0)
        check(trip.length == 24 && abs(trip.end - (t0 + 1)) < 1e-9, "24 pixels take a second")
        check(trip.position(at: t0 - 1) == OfficePoint(0, 0) && trip.position(at: t0) == OfficePoint(0, 0), "at the start")
        check(trip.position(at: t0 + 0.25) == OfficePoint(6, 0) && trip.facing(at: t0 + 0.25) == .right, "halfway across, looking right")
        check(trip.position(at: t0 + 0.75) == OfficePoint(12, 6) && trip.facing(at: t0 + 0.75) == .down, "on the way down, looking at you")
        check(trip.position(at: t0 + 5) == OfficePoint(12, 12) && trip.walked(at: t0 + 5) == 24, "arrived")
        check(OfficeTrip(points: [OfficePoint(5, 5), OfficePoint(5, 1)], start: t0).facing(at: t0) == .up, "walking up shows the back")

        // MARK: Places by state (no walking)
        do {
            let office = OfficeDirector()
            let sessions = [session("work", .working), session("wait", .waiting), session("done", .idle, finished: t0), session("meet", .working)]
            office.update(sessions, agents: [key("meet"): 2], now: t0, animate: false)
            let w = office.walkers
            check(w.values.allSatisfy { $0.trip == nil }, "without animation nobody walks")
            check(w[key("work")]?.place == .desk(office.desks[key("work")]!), "working at the desk")
            check(w[key("wait")]?.place == .boss(0), "waiting at the boss's desk")
            check(w[key("done")]?.place == .lounge(0), "resting in the lounge")
            check(w[key("meet")]?.place == .meeting(0) && w[key("meet") + "#0"]?.place == .meeting(1) && w[key("meet") + "#1"]?.place == .meeting(2),
                  "a meeting with two helpers")
            check(Set(office.desks.values).count == 4, "four desks, one each")
            check(OfficePlan.spokenPlace(.boss(0), walking: false) == "waiting at the boss's office", "VoiceOver place")
        }

        // MARK: Full rooms
        do {
            let office = OfficeDirector()
            let idle = (0..<7).map { session("idle\($0)", .idle, changed: t0 + Double($0), finished: t0 + Double($0)) }
            office.update(idle, now: t0 + 10, animate: false)
            check(office.walkers[key("idle0")]?.place == .desk(office.desks[key("idle0")]!), "the seventh, oldest, dozes at the desk")
            check((1..<7).allSatisfy { if case .lounge = office.walkers[key("idle\($0)")]!.place { return true }; return false }, "six in the lounge")
            check(office.walkers[key("idle6")]?.place == .lounge(0), "the latest is at the coffee machine")

            let queue = OfficeDirector()
            let waiting = (0..<10).map { session("wait\($0)", .waiting, changed: t0 + Double($0)) }
            queue.update(waiting, now: t0 + 20, animate: false)
            check((0..<3).allSatisfy { queue.walkers[key("wait\($0)")]?.place == .boss($0) }, "the first three at the boss's desk")
            check((3..<8).allSatisfy { queue.walkers[key("wait\($0)")]?.place == .bench($0 - 3) }, "then the bench")
            check(queue.walkers[key("wait8")]?.place == .corridor(0) && queue.walkers[key("wait9")]?.place == .corridor(1), "then the corridor")
            // The second leaves: the first on the bench moves up to the boss, the bench moves along.
            queue.update(waiting.filter { $0.id != "wait1" }, now: t0 + 30, animate: false)
            check(queue.walkers[key("wait0")]?.place == .boss(0) && queue.walkers[key("wait2")]?.place == .boss(2), "the others keep their place")
            check(queue.walkers[key("wait3")]?.place == .boss(1) && queue.walkers[key("wait4")]?.place == .bench(0), "the queue moves up")
        }

        // MARK: Meetings of several sessions
        do {
            let office = OfficeDirector()
            let groups = (0..<4).map { session("g\($0)", .working) }
            var agents = [key("g0"): 2, key("g1"): 2, key("g2"): 2, key("g3"): 5]
            // Groups arrive one after another, so the order is known.
            for i in 0..<4 { office.update(Array(groups.prefix(i + 1)), agents: agents, now: t0 + Double(i), animate: false) }
            check(office.meetings[key("g0")] == .table(row: 0, start: 0, size: 3), "first group, behind the table")
            check(office.meetings[key("g1")] == .table(row: 1, start: 0, size: 3), "three and three do not fit in a row of five: the second row")
            check(office.meetings[key("g2")] == .huddle(size: 3), "the table is full: the whiteboard")
            check(office.meetings[key("g3")] == .desk(size: 4), "and then around the session's desk, with three of five helpers")
            let desk3 = office.desks[key("g3")]!
            check(office.walkers[key("g3")]?.place == .desk(desk3) && office.walkers[key("g3") + "#2"]?.place == .deskHelper(desk3, 2), "helpers behind the chair")
            check(office.walkers[key("g3") + "#3"] == nil, "no fourth helper is drawn")
            // The first meeting ends: the second keeps its chairs, the group at the whiteboard sits down, the one at the desk moves up.
            agents[key("g0")] = nil
            office.update(groups, agents: agents, now: t0 + 10, animate: false)
            check(office.meetings[key("g1")] == .table(row: 1, start: 0, size: 3), "chairs stay")
            check(office.meetings[key("g2")] == .table(row: 0, start: 0, size: 3) && office.meetings[key("g3")] == .huddle(size: 4), "everyone moves up")
            check(office.walkers[key("g0") + "#0"] == nil && office.walkers[key("g0")]?.place == .desk(office.desks[key("g0")]!), "back to the desk")
            // Small groups share a row.
            let pairs = OfficeDirector()
            let two = (0..<5).map { session("p\($0)", .working) }
            for i in 0..<5 { pairs.update(Array(two.prefix(i + 1)), agents: Dictionary(uniqueKeysWithValues: two.map { (key($0.id), 1) }), now: t0 + Double(i), animate: false) }
            check(pairs.meetings[key("p0")] == .table(row: 0, start: 0, size: 2) && pairs.meetings[key("p1")] == .table(row: 0, start: 2, size: 2), "two pairs in a row")
            check(pairs.meetings[key("p2")] == .table(row: 1, start: 0, size: 2) && pairs.meetings[key("p4")] == .huddle(size: 2), "then the next row, then the whiteboard")
            // Called to the boss in the middle of a meeting: the chair waits, the helpers stay.
            var called = two; called[1].state = .waiting
            pairs.update(called, agents: Dictionary(uniqueKeysWithValues: two.map { (key($0.id), 1) }), now: t0 + 20, animate: false)
            check(pairs.walkers[key("p1")]?.place == .boss(0) && pairs.walkers[key("p1") + "#0"]?.place == .meeting(3), "the helper keeps working")
            check(pairs.meetings[key("p1")] == .table(row: 0, start: 2, size: 2), "the chair is kept")
        }

        // MARK: Desks stay
        do {
            let office = OfficeDirector()
            var sessions = (0..<6).map { session("s\($0)", .working) }
            office.update(sessions, now: t0, animate: false)
            let desks = office.desks
            sessions[3].state = .waiting
            office.update(sessions, now: t0 + 1, animate: false)
            check(office.desks == desks, "a session moving up the Sessions order keeps everyone's desk")
            sessions.append(session("new", .working))
            office.update(sessions, now: t0 + 2, animate: false)
            check(office.desks.filter { $0.key != key("new") } == desks && !desks.values.contains(office.desks[key("new")]!), "a newcomer takes a free desk")
            office.update(sessions.filter { $0.id != "s0" }, now: t0 + 3, animate: false)
            check(office.desks[key("s0")] == nil && office.walkers[key("s0")] == nil, "a session that left frees its desk")
            // Sixteen sessions fill sixteen desks.
            let full = OfficeDirector()
            full.update((0..<16).map { session("f\($0)", .working) }, now: t0, animate: false)
            check(Set(full.desks.values).count == 16, "everyone has a desk")
        }

        // MARK: Walking, pausing, coming and going
        do {
            let office = OfficeDirector()
            let worker = session("w", .working)
            // The first update after opening the window seats everyone without walking, even with animation on.
            office.update([worker], now: t0, animate: true)
            check(office.walkers[key("w")]?.trip == nil, "no parade when the window opens")
            // Subagents start: off to the meeting room once the pause after arriving is over.
            office.update([worker], agents: [key("w"): 1], now: t0 + 1, animate: true)
            check(office.walkers[key("w")]?.place == .desk(office.desks[key("w")]!), "stays a moment after sitting down")
            office.update([worker], agents: [key("w"): 1], now: t0 + 6, animate: true)
            let walk = office.walkers[key("w")]!
            check(walk.place == .meeting(0) && walk.trip != nil && walk.trip!.points.first == OfficePlan.seat(office.desks[key("w")]!), "walks to the meeting from the desk")
            check(office.busyUntil() == walk.trip!.end, "the clock knows when the walk ends")
            let helper = office.walkers[key("w") + "#0"]!
            check(helper.trip?.points.first == OfficePlan.meetingDoorPoint && helper.place == .meeting(1), "the helper comes in through the meeting room door")
            // The subagent finishes right after the walker sat down: it stays the pause before going back.
            let seated = walk.arrived
            office.update([worker], now: seated + 1, animate: true)
            check(office.walkers[key("w")]?.place == .meeting(0), "a short subagent does not send it running back at once")
            check(office.walkers[key("w") + "#0"]?.vanishing == seated + 1, "the helper dissolves")
            office.update([worker], now: seated + 2, animate: true)
            check(office.walkers[key("w") + "#0"] == nil, "and is gone")
            office.update([worker], now: seated + 6, animate: true)
            check(office.walkers[key("w")]?.place == .desk(office.desks[key("w")]!), "back to the desk after the pause")
            // Waiting for you does not wait: it turns round in the middle of the walk.
            let back = office.walkers[key("w")]!.trip!
            let halfway = back.start + (back.end - back.start) / 2
            var asking = worker; asking.state = .waiting; asking.changed = halfway
            office.update([asking], now: halfway, animate: true)
            let toBoss = office.walkers[key("w")]!
            check(toBoss.place == .boss(0) && toBoss.trip!.points.first == back.position(at: halfway), "to the boss from where it was")
            check(zip(toBoss.trip!.points, toBoss.trip!.points.dropFirst()).allSatisfy { $0.x == $1.x || $0.y == $1.y }, "still across and down")

            // A new session comes in through the door; one that is no longer shown walks out and then disappears.
            let newcomer = session("n", .working)
            office.update([asking, newcomer], moments: [key("n"): SessionMoment(kind: .appeared, at: halfway)], now: halfway, animate: true)
            check(office.walkers[key("n")]?.trip?.points.first == OfficePlan.entrance, "comes in through the door")
            // The event may reach the app a second or two late: the newcomer still comes in through the door.
            let late = session("late", .working)
            office.update([asking, newcomer, late], moments: [key("late"): SessionMoment(kind: .appeared, at: halfway - 2)], now: halfway, animate: true)
            check(office.walkers[key("late")]?.trip?.points.first == OfficePlan.entrance, "late event, still through the door")
            office.update([newcomer], now: halfway + 1, animate: true)
            let leaving = office.walkers[key("w")]!
            check(leaving.leaving && leaving.place == .door && office.desks[key("w")] == nil, "walks out")
            check(Set(office.departing.map(\.key)) == [key("w"), key("late")], "both leavers can still be drawn on the way")
            office.update([newcomer], now: leaving.trip!.end + 0.1, animate: true)
            check(office.walkers[key("w")] == nil && !office.departing.contains { $0.key == key("w") }, "gone after the door")
        }

        // MARK: Reports
        do {
            let office = OfficeDirector()
            var s = session("r", .working)
            office.update([s], now: t0, animate: true)
            let desk = OfficePlace.desk(office.desks[key("r")]!)
            // The turn ends while you watch: the jump and the check at the desk, then to the tray.
            let end = t0 + 60
            s.state = .idle; s.changed = end; s.unseen = true; s.finished = end
            let moments = [key("r"): SessionMoment(kind: .finished, at: end)]
            office.update([s], moments: moments, now: end, animate: true)
            check(office.walkers[key("r")]?.place == desk && office.tray([s]).isEmpty, "first the jump at the desk")
            office.update([s], moments: moments, now: end + SessionLook.finishing + 0.1, animate: true)
            let carry = office.walkers[key("r")]!
            check(carry.place == .inbox(0) && carry.trip != nil, "then the report goes to the boss")
            office.update([s], now: carry.arrived + 0.5, animate: true)
            check(office.tray([s]).isEmpty && office.walkers[key("r")]?.place == .inbox(0), "a moment to drop it")
            office.update([s], now: carry.arrived + 1.1, animate: true)
            check(office.tray([s]) == [false], "in the tray")
            check(office.walkers[key("r")]?.place == .lounge(0) && office.walkers[key("r")]?.trip != nil, "and off to the lounge at once")
            // You look at the result: the report leaves the tray.
            s.unseen = nil
            office.update([s], now: carry.arrived + 2, animate: true)
            check(office.tray([s]).isEmpty, "read")

            // A failed turn brings a red sheet; one from history is already in the tray; an interrupt brings none.
            let failed = session("f", .idle, changed: t0, unseen: true, finished: t0, outcome: .failed)
            let other = OfficeDirector()
            other.update([failed], now: t0 + 5, animate: true)
            check(other.tray([failed]) == [true] && other.walkers[key("f")]?.place == .lounge(0), "history: red sheet in the tray, already resting")
            // A failed turn reported two seconds late (its moment lasts under a second) is still carried.
            var slow = session("slow", .working)
            other.update([failed, slow], now: t0 + 5, animate: true)
            slow.state = .idle; slow.unseen = true; slow.finished = t0 + 10; slow.changed = t0 + 10; slow.outcome = .failed
            other.update([failed, slow], moments: [key("slow"): SessionMoment(kind: .failed, at: t0 + 10)], now: t0 + 12, animate: true)
            check(other.tray([failed, slow]) == [true], "the late report is on its way, not in the tray yet")
            other.update([failed, slow], now: t0 + 13, animate: true)
            if case .inbox? = other.walkers[key("slow")]?.place {} else { check(false, "carried to the tray") }
            var cut = session("i", .working)
            other.update([failed, cut], now: t0 + 6, animate: true)
            cut.state = .idle; cut.changed = t0 + 7
            other.update([failed, cut], moments: [key("i"): SessionMoment(kind: .interrupted, at: t0 + 7)], now: t0 + 7, animate: true)
            check(other.walkers[key("i")]?.place == .desk(other.desks[key("i")]!), "an interrupt stays a moment at the desk")
            // It sat down at t0 + 6, so the pause after arriving also has to pass.
            other.update([failed, cut], now: t0 + 6 + OfficeDirector.pause + 0.1, animate: true)
            if case .lounge? = other.walkers[key("i")]?.place {} else { check(false, "then rests without a report") }
            check(other.tray([failed, cut]) == [true], "no report for an interrupt")
            // Opening the window again: a report on its way counts as delivered.
            let again = OfficeDirector()
            var r2 = session("r2", .working)
            again.update([r2], now: t0, animate: true)
            r2.state = .idle; r2.unseen = true; r2.finished = t0 + 1; r2.changed = t0 + 1
            again.update([r2], moments: [key("r2"): SessionMoment(kind: .finished, at: t0 + 1)], now: t0 + 1, animate: true)
            again.reset()
            again.update([r2], now: t0 + 2, animate: true)
            check(again.tray([r2]) == [false] && again.walkers[key("r2")]?.trip == nil, "reopened: in the tray, nobody walking")
        }
        print("OfficeTests passed")
    }
}
