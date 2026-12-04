import Foundation

// Office window model: a pixel office seen from above, where every session is an employee who walks to the place that fits
// what the session does. Built on SessionStore (sessions, moments, subagent counts); Sources/OfficeView.swift draws it.
// Foundation only, so Tests/OfficeTests.swift can compile it without AppKit or SwiftUI.
// Coordinates are pixels of the office drawing (2 pt each) from its top-left corner; a figure's point is where its feet are.

struct OfficePoint: Equatable, Hashable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

enum OfficeFacing: Equatable { case down, up, left, right }

/// Where an employee or a helper stands or sits.
enum OfficePlace: Hashable {
    /// The session's own desk, 0..<16: row A left to right, then row B.
    case desk(Int)
    /// In front of the boss's desk, 0..<3; then the bench by the boss's door, 0..<5; then standing in the corridor.
    case boss(Int), bench(Int), corridor(Int)
    /// Beside the boss's desk, dropping a report in the tray, 0..<2.
    case inbox(Int)
    /// A chair at the meeting table, 0..<10: five behind the table facing you, then five in front of it facing away.
    case meeting(Int)
    /// At the whiteboard in the corridor, 0..<4, when the meeting table is full.
    case huddle(Int)
    /// The lounge, 0..<6: the coffee machine, three places on the sofa, two bean bags.
    case lounge(Int)
    /// Behind a desk's chair, 0..<3: helpers of a session that found no room in the meeting.
    case deskHelper(Int, Int)
    /// Outside the entrance, where employees come in and leave; and the meeting room door, where helpers come in.
    case door, meetingDoor

    /// Waiting for you: going there or leaving it never waits for the pause after arriving.
    var isQueue: Bool {
        switch self { case .boss, .bench, .corridor: return true; default: return false }
    }
}

/// A place: where its figure's feet are, the point on a walkway it is reached from in a straight line,
/// which way the figure looks there and whether it sits.
struct OfficeSpot: Equatable {
    var point: OfficePoint
    var approach: OfficePoint
    var facing: OfficeFacing
    var seated: Bool
}

/// The floor plan: rooms, furniture that blocks the way, places and the walkways between them.
enum OfficePlan {
    static let width = 240.0
    static let height = 192.0
    static let desks = 16
    static let bossPlaces = 3, benchPlaces = 5, corridorPlaces = 6, inboxPlaces = 2
    static let meetingSeats = 10, meetingRow = 5, huddlePlaces = 4, loungePlaces = 6, deskHelpers = 3

    // Open space: two rows of eight desks, a centre aisle between the fourth and fifth desk.
    static let deskX: [Double] = [18, 42, 66, 90, 134, 158, 182, 206]
    /// Feet of a person sitting at row A and row B; each row is reached from the walkway above it.
    static let seatY: [Double] = [130, 166]
    static let laneY: [Double] = [110, 144]
    static let bottomLaneY = 182.0

    static let bossVisitorX: [Double] = [16, 30, 44]
    static let benchX: [Double] = [12, 26, 40, 72, 86]
    static let corridorX: [Double] = [16, 30, 44, 70, 84, 98]
    static let meetingX: [Double] = [91, 105, 119, 133, 147]
    static let huddleX: [Double] = [134, 146, 158, 170]
    static let entrance = OfficePoint(252, 182)
    static let meetingDoorPoint = OfficePoint(112, 96)

    /// A desk's centre across and the feet of the person at it.
    static func seat(_ desk: Int) -> OfficePoint {
        let i = (desk % desks + desks) % desks
        return OfficePoint(deskX[i % 8], seatY[i / 8])
    }

    static func spot(_ place: OfficePlace) -> OfficeSpot {
        func at(_ x: Double, _ y: Double, from approach: OfficePoint, _ facing: OfficeFacing, seated: Bool) -> OfficeSpot {
            OfficeSpot(point: OfficePoint(x, y), approach: approach, facing: facing, seated: seated)
        }
        switch place {
        case .desk(let i):
            let p = seat(i), row = ((i % desks + desks) % desks) / 8
            return at(p.x, p.y, from: OfficePoint(p.x, laneY[row]), .down, seated: true)
        case .deskHelper(let desk, let i):
            let p = seat(desk), lane = laneY[((desk % desks + desks) % desks) / 8]
            let x = p.x + [-7, 7, 0][min(max(i, 0), 2)], y = lane
            return at(x, y, from: OfficePoint(x, lane), .down, seated: false)
        case .boss(let i):
            let x = bossVisitorX[min(max(i, 0), bossPlaces - 1)]
            return at(x, 74, from: OfficePoint(x, 80), .up, seated: false)
        case .bench(let i):
            let x = benchX[min(max(i, 0), benchPlaces - 1)]
            return at(x, 100, from: OfficePoint(x, 110), .down, seated: true)
        case .corridor(let i):
            // Beyond the last place the queue stands closer, a pixel at a time.
            let x = corridorX[min(max(i, 0), corridorPlaces - 1)] + Double(max(0, i - corridorPlaces + 1) * 2)
            return at(x, 110, from: OfficePoint(x, 110), .up, seated: false)
        case .inbox(let i):
            let y = i == 0 ? 60.0 : 70
            return at(58, y, from: OfficePoint(58, 80), .left, seated: false)
        case .meeting(let i):
            let seatIndex = min(max(i, 0), meetingSeats - 1), x = meetingX[seatIndex % meetingRow]
            return seatIndex < meetingRow ? at(x, 54, from: OfficePoint(x, 34), .down, seated: true)
                                          : at(x, 72, from: OfficePoint(x, 80), .up, seated: true)
        case .huddle(let i):
            let x = huddleX[min(max(i, 0), huddlePlaces - 1)]
            return at(x, 112, from: OfficePoint(x, 110), .up, seated: false)
        case .lounge(let i):
            switch min(max(i, 0), loungePlaces - 1) {
            case 0: return at(186, 38, from: OfficePoint(186, 66), .left, seated: false)
            case 1: return at(202, 44, from: OfficePoint(202, 66), .down, seated: true)
            case 2: return at(215, 44, from: OfficePoint(215, 66), .down, seated: true)
            case 3: return at(228, 44, from: OfficePoint(228, 66), .down, seated: true)
            case 4: return at(206, 80, from: OfficePoint(206, 66), .down, seated: true)
            default: return at(228, 80, from: OfficePoint(228, 66), .down, seated: true)
            }
        case .door: return OfficeSpot(point: entrance, approach: entrance, facing: .left, seated: false)
        case .meetingDoor: return OfficeSpot(point: meetingDoorPoint, approach: meetingDoorPoint, facing: .up, seated: false)
        }
    }

    /// Every place, for tests and for drawing empty furniture.
    static var places: [OfficePlace] {
        // Built in steps: one long sum is too much for the type checker.
        var list: [OfficePlace] = (0..<desks).map(OfficePlace.desk)
        list += (0..<bossPlaces).map(OfficePlace.boss)
        list += (0..<benchPlaces).map(OfficePlace.bench)
        list += (0..<corridorPlaces).map(OfficePlace.corridor)
        list += (0..<inboxPlaces).map(OfficePlace.inbox)
        list += (0..<meetingSeats).map(OfficePlace.meeting)
        list += (0..<huddlePlaces).map(OfficePlace.huddle)
        list += (0..<loungePlaces).map(OfficePlace.lounge)
        for desk in 0..<desks { list += (0..<deskHelpers).map { OfficePlace.deskHelper(desk, $0) } }
        return list + [.door, .meetingDoor]
    }

    /// A straight walkway, across or down.
    struct Walkway { var a: OfficePoint; var b: OfficePoint }
    private static func across(_ y: Double, _ x1: Double, _ x2: Double) -> Walkway { Walkway(a: OfficePoint(x1, y), b: OfficePoint(x2, y)) }
    private static func down(_ x: Double, _ y1: Double, _ y2: Double) -> Walkway { Walkway(a: OfficePoint(x, y1), b: OfficePoint(x, y2)) }
    static let walkways: [Walkway] = [
        // Corridor, the aisle between the rows and the bottom aisle, which runs out through the entrance.
        across(110, 11, 228), across(144, 11, 228), across(182, 11, 252),
        // The centre aisle (under the meeting room door) and the right aisle.
        down(112, 110, 182), down(228, 110, 182),
        // Boss's office: through the door, then along the front of the room.
        down(54, 80, 110), across(80, 14, 58),
        // Meeting room: through the door, round the table.
        down(112, 80, 110), across(80, 77, 161), down(77, 34, 80), down(161, 34, 80), across(34, 77, 161),
        // Lounge: through the door, then along the room.
        down(186, 66, 110), across(66, 186, 228),
    ]
    /// Walls and furniture, as rectangles (x, y, width, height). Walkways and the last steps to a place never cross them.
    static let obstacles: [(Double, Double, Double, Double)] = {
        var list: [(Double, Double, Double, Double)] = [
            (0, 0, 240, 22),                                         // north wall
            (66, 22, 3, 64), (169, 22, 3, 64),                       // walls between the rooms
            (0, 86, 46, 6), (62, 86, 42, 6), (120, 86, 58, 6), (194, 86, 46, 6), // wall above the corridor, with three doors
            (0, 0, 3, 192), (237, 0, 3, 172), (237, 190, 3, 2), (0, 190, 240, 2), // outer walls, the entrance on the right
            (12, 57, 36, 5),                                         // boss's desk
            (82, 55, 74, 9),                                         // meeting table
            (194, 28, 42, 8), (172, 24, 8, 24),                      // back of the sofa, coffee counter (bean bags are soft)
            (128, 92, 48, 14),                                       // whiteboard
            (5, 94, 42, 4), (65, 94, 28, 4),                         // benches
        ]
        for i in 0..<desks { let p = seat(i); list.append((p.x - 11, p.y + 1, 22, 5)) }
        return list
    }()

    /// What VoiceOver says about where an employee is.
    static func spokenPlace(_ place: OfficePlace, walking: Bool) -> String {
        if walking { return "walking" }
        switch place {
        case .desk: return "at the desk"
        case .boss, .bench, .corridor: return "waiting at the boss's office"
        case .inbox: return "bringing a report to the boss"
        case .meeting, .huddle, .deskHelper: return "in a meeting"
        case .lounge: return "in the lounge"
        case .door, .meetingDoor: return "at the door"
        }
    }
}

/// Paths along the walkways: the shortest way between their crossings, ends and the points places are reached from.
enum OfficeRoute {
    private struct Graph {
        var nodes: [OfficePoint] = []
        var edges: [[(to: Int, length: Double)]] = []
        var index: [OfficePoint: Int] = [:]
    }
    private static let graph: Graph = {
        var points = Set<OfficePoint>()
        for walkway in OfficePlan.walkways { points.insert(walkway.a); points.insert(walkway.b) }
        for (i, a) in OfficePlan.walkways.enumerated() {
            for b in OfficePlan.walkways[(i + 1)...] { if let cross = crossing(a, b) { points.insert(cross) } }
        }
        for place in OfficePlan.places {
            let approach = OfficePlan.spot(place).approach
            if OfficePlan.walkways.contains(where: { on(approach, $0) }) { points.insert(approach) }
        }
        var graph = Graph()
        graph.nodes = points.sorted { $0.y != $1.y ? $0.y < $1.y : $0.x < $1.x }
        for (i, point) in graph.nodes.enumerated() { graph.index[point] = i }
        graph.edges = Array(repeating: [], count: graph.nodes.count)
        for walkway in OfficePlan.walkways {
            let along = graph.nodes.indices.filter { on(graph.nodes[$0], walkway) }
                .sorted { distance(walkway.a, graph.nodes[$0]) < distance(walkway.a, graph.nodes[$1]) }
            for (a, b) in zip(along, along.dropFirst()) {
                let length = distance(graph.nodes[a], graph.nodes[b])
                graph.edges[a].append((b, length)); graph.edges[b].append((a, length))
            }
        }
        return graph
    }()

    static func distance(_ a: OfficePoint, _ b: OfficePoint) -> Double { abs(a.x - b.x) + abs(a.y - b.y) }
    static func on(_ p: OfficePoint, _ w: OfficePlan.Walkway) -> Bool {
        let eps = 0.001
        if abs(w.a.y - w.b.y) < eps { return abs(p.y - w.a.y) < eps && p.x >= min(w.a.x, w.b.x) - eps && p.x <= max(w.a.x, w.b.x) + eps }
        return abs(p.x - w.a.x) < eps && p.y >= min(w.a.y, w.b.y) - eps && p.y <= max(w.a.y, w.b.y) + eps
    }
    private static func crossing(_ a: OfficePlan.Walkway, _ b: OfficePlan.Walkway) -> OfficePoint? {
        let aAcross = a.a.y == a.b.y, bAcross = b.a.y == b.b.y
        guard aAcross != bAcross else { return nil }
        let point = aAcross ? OfficePoint(b.a.x, a.a.y) : OfficePoint(a.a.x, b.a.y)
        return on(point, a) && on(point, b) ? point : nil
    }
    /// Graph nodes a point on a walkway can start from, with the distance to each.
    private static func entries(_ p: OfficePoint) -> [(Int, Double)] {
        if let i = graph.index[p] { return [(i, 0)] }
        var found: [(Int, Double)] = []
        for walkway in OfficePlan.walkways where on(p, walkway) {
            let along = graph.nodes.indices.filter { on(graph.nodes[$0], walkway) }
            // The nearest node on each side of the point along this walkway.
            let before = along.filter { distance(walkway.a, graph.nodes[$0]) <= distance(walkway.a, p) }
                .min { distance(p, graph.nodes[$0]) < distance(p, graph.nodes[$1]) }
            let after = along.filter { distance(walkway.a, graph.nodes[$0]) >= distance(walkway.a, p) }
                .min { distance(p, graph.nodes[$0]) < distance(p, graph.nodes[$1]) }
            for node in [before, after].compactMap({ $0 }) { found.append((node, distance(p, graph.nodes[node]))) }
        }
        return found
    }
    static func onWalkway(_ p: OfficePoint) -> Bool { OfficePlan.walkways.contains { on(p, $0) } }

    /// The way from `start` to a place: first to `via` when the start is off the walkways (a place, or the last steps to it),
    /// then along the walkways to the point the place is reached from, then to the place. Every step goes across or down.
    static func path(from start: OfficePoint, via: [OfficePoint] = [], to place: OfficePlace) -> [OfficePoint] {
        let goal = OfficePlan.spot(place)
        let firsts = onWalkway(start) ? [start] : via.filter(onWalkway)
        var best: (length: Double, points: [OfficePoint])? = nil
        for first in firsts {
            guard let way = shortest(from: first, to: goal.approach) else { continue }
            let points = simplify([start, first] + way.points + [goal.point])
            let length = distance(start, first) + way.length + distance(goal.approach, goal.point)
            if best == nil || length < best!.length { best = (length, points) }
        }
        return best?.points ?? simplify([start, goal.point])
    }
    private static func shortest(from a: OfficePoint, to b: OfficePoint) -> (length: Double, points: [OfficePoint])? {
        let starts = entries(a), goals = Dictionary(entries(b).map { ($0.0, $0.1) }, uniquingKeysWith: min)
        guard !starts.isEmpty, !goals.isEmpty else { return nil }
        if a == b { return (0, [a]) }
        // On one walkway with nothing between them: straight there.
        if let shared = OfficePlan.walkways.first(where: { on(a, $0) && on(b, $0) }),
           !graph.nodes.contains(where: { on($0, shared) && $0 != a && $0 != b && between($0, a, b) }) {
            return (distance(a, b), [a, b])
        }
        var dist = Array(repeating: Double.infinity, count: graph.nodes.count), previous = Array(repeating: -1, count: graph.nodes.count)
        var done = Array(repeating: false, count: graph.nodes.count)
        for (node, d) in starts where d < dist[node] { dist[node] = d }
        while let current = dist.indices.filter({ !done[$0] && dist[$0].isFinite }).min(by: { dist[$0] < dist[$1] }) {
            done[current] = true
            for edge in graph.edges[current] where dist[current] + edge.length < dist[edge.to] {
                dist[edge.to] = dist[current] + edge.length; previous[edge.to] = current
            }
        }
        guard let end = goals.keys.filter({ dist[$0].isFinite }).min(by: { dist[$0] + goals[$0]! < dist[$1] + goals[$1]! }) else { return nil }
        var chain = [end]
        while previous[chain[0]] >= 0 { chain.insert(previous[chain[0]], at: 0) }
        return (dist[end] + goals[end]!, [a] + chain.map { graph.nodes[$0] } + [b])
    }
    private static func between(_ p: OfficePoint, _ a: OfficePoint, _ b: OfficePoint) -> Bool {
        p.x >= min(a.x, b.x) && p.x <= max(a.x, b.x) && p.y >= min(a.y, b.y) && p.y <= max(a.y, b.y)
    }
    /// Drops repeated points and the middle of three points on one line.
    static func simplify(_ points: [OfficePoint]) -> [OfficePoint] {
        var out: [OfficePoint] = []
        for p in points where out.last != p {
            if out.count >= 2 {
                let a = out[out.count - 2], b = out[out.count - 1]
                if (a.x == b.x && b.x == p.x) || (a.y == b.y && b.y == p.y) { out[out.count - 1] = p; continue }
            }
            out.append(p)
        }
        return out
    }
}

/// A walk along a path at a steady pace; where the walker is at any time is worked out from the start, so it needs no ticking.
struct OfficeTrip: Equatable {
    static let speed = 24.0
    var points: [OfficePoint]
    var start: TimeInterval
    var length: Double { zip(points, points.dropFirst()).reduce(0) { $0 + OfficeRoute.distance($1.0, $1.1) } }
    var end: TimeInterval { start + length / Self.speed }
    /// Distance walked, for the step cycle.
    func walked(at t: TimeInterval) -> Double { min(max(0, (t - start) * Self.speed), length) }
    func position(at t: TimeInterval) -> OfficePoint { locate(t).point }
    /// The way the walker looks: along the part of the path it is on.
    func facing(at t: TimeInterval) -> OfficeFacing { locate(t).facing }
    /// The part of the path the walker is on: its start and end points.
    func segment(at t: TimeInterval) -> (OfficePoint, OfficePoint)? { locate(t).segment }

    private func locate(_ t: TimeInterval) -> (point: OfficePoint, facing: OfficeFacing, segment: (OfficePoint, OfficePoint)?) {
        guard let first = points.first else { return (OfficePoint(0, 0), .down, nil) }
        var left = walked(at: t)
        var facing = OfficeFacing.down
        for (a, b) in zip(points, points.dropFirst()) {
            let piece = OfficeRoute.distance(a, b)
            facing = b.x > a.x ? .right : b.x < a.x ? .left : b.y < a.y ? .up : .down
            if left <= piece && piece > 0 {
                let k = left / piece
                return (OfficePoint(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k), facing, (a, b))
            }
            left -= piece
        }
        let last = points.last ?? first
        let segment = points.count >= 2 ? (points[points.count - 2], last) : nil
        return (last, facing, segment)
    }
}

/// Decides where every employee and helper goes and keeps their walks. Desks and places in a room stay with their person:
/// a session never changes desks because it moved up in the Sessions order.
final class OfficeDirector {
    struct Walker: Equatable {
        /// The session key; a helper adds "#" and its number.
        var key: String
        var place: OfficePlace
        var trip: OfficeTrip? = nil
        /// When the walker reached its place, or will.
        var arrived: TimeInterval
        /// Walking out of the office; gone when the walk ends.
        var leaving = false
        /// A helper whose subagent finished dissolves from this time.
        var vanishing: TimeInterval? = nil
        var isHelper: Bool { key.contains("#") }
        var session: String { isHelper ? String(key[..<key.firstIndex(of: "#")!]) : key }
        func position(at t: TimeInterval) -> OfficePoint { trip.map { $0.position(at: t) } ?? OfficePlan.spot(place).point }
        func walking(at t: TimeInterval) -> Bool { trip.map { t < $0.end } ?? false }
    }
    /// Where a session's meeting sits: a run of chairs at the table, the whiteboard, or around the session's desk.
    enum Meeting: Equatable { case table(row: Int, start: Int, size: Int), huddle(size: Int), desk(size: Int) }

    /// A walker stays this long where it arrived before it goes on to an ordinary place.
    static let pause: TimeInterval = 5
    /// How long a report takes to put in the tray.
    static let dropping: TimeInterval = 1
    static let vanishTime: TimeInterval = 0.5
    /// Helpers drawn per session; more show as "+N".
    static let shownHelpers = 3

    private(set) var walkers: [String: Walker] = [:]
    private(set) var desks: [String: Int] = [:]
    private(set) var meetings: [String: Meeting] = [:]
    /// The finish time of the report each session has put in the boss's tray.
    private(set) var delivered: [String: TimeInterval] = [:]
    /// Reports on their way: the turn's finish time and when the walker may set off (after the jump and the check).
    private var carrying: [String: (finished: TimeInterval, leaves: TimeInterval)] = [:]
    private var meetingSince: [String: TimeInterval] = [:]
    private var started = false
    /// The last known state of each employee's session, so someone walking out can still be drawn.
    private var known: [String: Session] = [:]

    /// Sessions no longer shown whose employee is still on the way out.
    var departing: [Session] { walkers.values.filter(\.leaving).compactMap { known[$0.key] } }

    /// Forgets where everyone is, so the next update seats them without walking: the window was just opened.
    /// Reports on their way count as delivered.
    func reset() {
        for (key, report) in carrying { delivered[key] = report.finished }
        carrying = [:]; walkers = [:]; meetings = [:]; meetingSince = [:]; started = false
    }

    /// Reports in the tray, oldest first: true for a failed turn.
    func tray(_ sessions: [Session]) -> [Bool] {
        sessions.filter { $0.unseen == true && $0.finished != nil && delivered[$0.key] == $0.finished }
            .sorted { ($0.finished ?? 0) < ($1.finished ?? 0) }.map { $0.outcome == .failed }
    }
    /// The end of the last walk or dissolve, for the window's clock.
    func busyUntil() -> TimeInterval {
        walkers.values.map { max($0.trip?.end ?? 0, ($0.vanishing ?? -1) + Self.vanishTime) }.max() ?? 0
    }

    /// Places everyone for the sessions shown, at `now`; returns true when anything about the walkers changed.
    /// Without `animate` (Reduce Motion, a covered window) everyone is simply at their place.
    @discardableResult
    func update(_ sessions: [Session], moments: [String: SessionMoment] = [:], agents: [String: Int] = [:],
                now: TimeInterval, animate: Bool) -> Bool {
        let before = walkers, beforeTray = delivered, beforeMeetings = meetings
        let live = animate && started
        let shown = Dictionary(sessions.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        for session in sessions { known[session.key] = session }
        /// A moment still playing; `within` widens the window for events that may reach the app a little late.
        func moment(_ key: String, _ kinds: [SessionMoment.Kind], within: TimeInterval? = nil) -> SessionMoment? {
            guard let m = moments[key], kinds.contains(m.kind), now >= m.at, now < m.at + (within ?? SessionLook.duration(m.kind)) else { return nil }
            return m
        }

        // Reports: a turn that ends by itself or fails, while you watch, is carried to the tray; any other is already there.
        for session in sessions {
            let key = session.key
            guard session.unseen == true, let finished = session.finished else { carrying[key] = nil; continue }
            if delivered[key] == finished || carrying[key]?.finished == finished { continue }
            if live, walkers[key] != nil, let m = moment(key, [.finished, .failed], within: SessionStore.fresh) {
                carrying[key] = (finished, m.at + SessionLook.duration(m.kind))
            } else {
                delivered[key] = finished; carrying[key] = nil
            }
        }
        // Dropped in the tray after a moment beside the boss's desk.
        for (key, report) in carrying {
            guard let walker = walkers[key], case .inbox = walker.place, !walker.walking(at: now), now >= walker.arrived + Self.dropping else { continue }
            delivered[key] = report.finished; carrying[key] = nil
        }
        carrying = carrying.filter { shown[$0.key] != nil }
        delivered = delivered.filter { shown[$0.key] != nil }

        // Desks first: a new session takes a free desk, its hash picks which.
        for session in sessions where desks[session.key] == nil {
            let taken = Set(desks.values)
            let preferred = SessionStore.hat(for: session.id, count: OfficePlan.desks)
            if let desk = (0..<OfficePlan.desks).map({ (preferred + $0) % OfficePlan.desks }).first(where: { !taken.contains($0) }) {
                desks[session.key] = desk
            }
        }

        let meetingPlaces = arrangeMeetings(sessions, agents: agents, now: now)
        let queue = arrangeQueue(sessions.filter { $0.state == .waiting })
        let lounge = arrangeLounge(sessions.filter { $0.state == .idle && (agents[$0.key] ?? 0) == 0 })

        func desired(_ session: Session) -> OfficePlace {
            let key = session.key, current = walkers[key]?.place
            if let place = queue[key] { return place }
            if let report = carrying[key] {
                if now < report.leaves, let current = current { return current }
                if case .inbox? = current { return current! }
                let used = Set(walkers.values.compactMap { w -> Int? in if case .inbox(let i) = w.place, w.key != key { return i }; return nil })
                return .inbox((0..<OfficePlan.inboxPlaces).first { !used.contains($0) } ?? 0)
            }
            // The jump and the check of a finished turn play where the employee is.
            if moment(key, [.finished, .failed, .interrupted]) != nil, let current = current { return current }
            if let place = meetingPlaces[key]?.first { return place }
            if let place = lounge[key] { return place }
            return .desk(desks[key] ?? 0)
        }

        // Employees.
        for session in sessions {
            let key = session.key, target = desired(session)
            guard var walker = walkers[key] else {
                // A session that just appeared comes in through the door; one from history or a saved file is already in.
                if live, moment(key, [.appeared], within: SessionStore.fresh) != nil {
                    walkers[key] = startWalk(key: key, from: OfficePlan.entrance, to: target, now: now)
                } else {
                    walkers[key] = Walker(key: key, place: target, arrived: now)
                }
                continue
            }
            // A session back in view turns round at once, like one called to the boss.
            let returning = walker.leaving
            walker.leaving = false
            walkers[key] = move(walker, to: target, now: now, animate: animate,
                                urgent: returning || target.isQueue || walker.place.isQueue || isInbox(walker.place))
        }
        // Helpers sit with their session's meeting.
        var wanted: [String: OfficePlace] = [:]
        for session in sessions {
            guard let places = meetingPlaces[session.key] else { continue }
            for (i, place) in places.dropFirst().enumerated() { wanted[session.key + "#\(i)"] = place }
        }
        for (key, place) in wanted {
            if var walker = walkers[key] {
                walker.vanishing = nil
                walkers[key] = move(walker, to: place, now: now, animate: animate, urgent: true)
            } else if live {
                walkers[key] = startWalk(key: key, from: OfficePlan.meetingDoorPoint, to: place, now: now)
            } else {
                walkers[key] = Walker(key: key, place: place, arrived: now)
            }
        }
        // Gone: employees walk out, helpers dissolve.
        for (key, var walker) in walkers {
            if walker.isHelper {
                guard wanted[key] == nil else { continue }
                if !live { walkers[key] = nil; continue }
                if let start = walker.vanishing {
                    if now >= start + Self.vanishTime { walkers[key] = nil }
                } else {
                    walker.vanishing = now; walkers[key] = walker
                }
                continue
            }
            guard shown[key] == nil else { continue }
            desks[key] = nil
            if !live { walkers[key] = nil; continue }
            if walker.leaving {
                if !walker.walking(at: now) { walkers[key] = nil }
            } else {
                walker = startWalk(key: key, from: walker.position(at: now), via: exits(walker, now), to: .door, now: now)
                walker.leaving = true
                walkers[key] = walker
            }
        }
        // Desks of sessions that left long ago.
        desks = desks.filter { shown[$0.key] != nil }
        known = known.filter { walkers[$0.key] != nil }
        started = true
        return walkers != before || delivered != beforeTray || meetings != beforeMeetings
    }

    private func isInbox(_ place: OfficePlace) -> Bool { if case .inbox = place { return true }; return false }

    /// Sends a walker to a place now, or later: an ordinary move waits until the walker has been where it is for `pause`
    /// and finishes the walk it is on. Waiting for you, leaving the boss's office and dropping a report go at once.
    private func move(_ walker: Walker, to target: OfficePlace, now: TimeInterval, animate: Bool, urgent: Bool) -> Walker {
        var walker = walker
        guard target != walker.place else { return walker }
        guard animate else { return Walker(key: walker.key, place: target, arrived: now) }
        let walking = walker.walking(at: now)
        if !urgent && (walking || now < walker.arrived + Self.pause) { return walker }
        walker = startWalk(key: walker.key, from: walker.position(at: now), via: exits(walker, now), to: target, now: now)
        return walker
    }
    /// Where a walker can join the walkways: the ends of the part of its path it is on, or the point its place is reached from.
    private func exits(_ walker: Walker, _ now: TimeInterval) -> [OfficePoint] {
        if walker.walking(at: now), let segment = walker.trip?.segment(at: now) { return [segment.1, segment.0] }
        return [OfficePlan.spot(walker.place).approach]
    }
    private func startWalk(key: String, from start: OfficePoint, via: [OfficePoint] = [], to place: OfficePlace, now: TimeInterval) -> Walker {
        let path = OfficeRoute.path(from: start, via: via.isEmpty ? [start] : via, to: place)
        let trip = OfficeTrip(points: path, start: now)
        return Walker(key: key, place: place, trip: path.count > 1 ? trip : nil, arrived: path.count > 1 ? trip.end : now)
    }

    /// Waiting sessions: someone already at the boss's desk keeps the place, free places go in the order they started waiting,
    /// the rest sit on the bench in that order and then stand in the corridor.
    private func arrangeQueue(_ waiting: [Session]) -> [String: OfficePlace] {
        var result: [String: OfficePlace] = [:]
        var taken = Set<Int>()
        let order = waiting.sorted { $0.changed != $1.changed ? $0.changed < $1.changed : $0.key < $1.key }
        for session in order {
            if case .boss(let i)? = walkers[session.key]?.place, !taken.contains(i) { result[session.key] = .boss(i); taken.insert(i) }
        }
        var line = 0
        for session in order where result[session.key] == nil {
            if let free = (0..<OfficePlan.bossPlaces).first(where: { !taken.contains($0) }) {
                result[session.key] = .boss(free); taken.insert(free)
            } else {
                result[session.key] = line < OfficePlan.benchPlaces ? .bench(line) : .corridor(line - OfficePlan.benchPlaces)
                line += 1
            }
        }
        return result
    }

    /// Finished sessions: the most recent six rest in the lounge, keeping their place there; the others doze at their desks.
    private func arrangeLounge(_ idle: [Session]) -> [String: OfficePlace] {
        let recent = idle.sorted { a, b in
            let ta = a.finished ?? a.changed, tb = b.finished ?? b.changed
            return ta != tb ? ta > tb : a.key < b.key
        }.prefix(OfficePlan.loungePlaces)
        var result: [String: OfficePlace] = [:]
        var taken = Set<Int>()
        for session in recent {
            if case .lounge(let i)? = walkers[session.key]?.place, !taken.contains(i) { result[session.key] = .lounge(i); taken.insert(i) }
        }
        for session in recent where result[session.key] == nil {
            let free = (0..<OfficePlan.loungePlaces).first { !taken.contains($0) } ?? 0
            result[session.key] = .lounge(free); taken.insert(free)
        }
        return result
    }

    /// Sessions with subagents meet: each group is the session and up to three helpers on a run of chairs in one row.
    /// Earlier meetings keep their chairs; a later group takes the first run that fits, then the whiteboard, then its own desk.
    /// The first place of each list is the session's own, the rest are its helpers'.
    private func arrangeMeetings(_ sessions: [Session], agents: [String: Int], now: TimeInterval) -> [String: [OfficePlace]] {
        let groups = sessions.filter { (agents[$0.key] ?? 0) > 0 }
        for session in groups where meetingSince[session.key] == nil { meetingSince[session.key] = now }
        meetingSince = meetingSince.filter { key, _ in groups.contains { $0.key == key } }
        let order = groups.sorted { a, b in
            let ta = meetingSince[a.key] ?? now, tb = meetingSince[b.key] ?? now
            return ta != tb ? ta < tb : a.key < b.key
        }
        var seats = Array(repeating: false, count: OfficePlan.meetingSeats)
        var placed: [String: Meeting] = [:]
        func size(_ key: String) -> Int { 1 + min(agents[key] ?? 0, Self.shownHelpers) }
        func free(_ row: Int, _ start: Int, _ size: Int) -> Bool {
            start >= 0 && start + size <= OfficePlan.meetingRow && (start..<start + size).allSatisfy { !seats[row * OfficePlan.meetingRow + $0] }
        }
        func take(_ key: String, _ row: Int, _ start: Int, _ size: Int) {
            for i in start..<start + size { seats[row * OfficePlan.meetingRow + i] = true }
            placed[key] = .table(row: row, start: start, size: size)
        }
        for session in order {
            if case .table(let row, let start, _)? = meetings[session.key], free(row, start, size(session.key)) {
                take(session.key, row, start, size(session.key))
            }
        }
        var huddleFree = true
        for session in order where placed[session.key] == nil {
            let n = size(session.key)
            if let fit = (0..<2).lazy.flatMap({ row in (0..<OfficePlan.meetingRow).lazy.map { (row, $0) } }).first(where: { free($0.0, $0.1, n) }) {
                take(session.key, fit.0, fit.1, n)
            } else if huddleFree {
                placed[session.key] = .huddle(size: n); huddleFree = false
            } else {
                placed[session.key] = .desk(size: n)
            }
        }
        meetings = placed
        var result: [String: [OfficePlace]] = [:]
        for (key, meeting) in placed {
            switch meeting {
            case .table(let row, let start, let size):
                result[key] = (0..<size).map { .meeting(row * OfficePlan.meetingRow + start + $0) }
            case .huddle(let size):
                result[key] = (0..<size).map { .huddle($0) }
            case .desk(let size):
                let desk = desks[key] ?? 0
                result[key] = [.desk(desk)] + (0..<(size - 1)).map { .deskHelper(desk, $0) }
            }
        }
        return result
    }
}
