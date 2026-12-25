import Foundation

/// The one clock behind everything that moves: the menu bar icon, the Sessions tiles and the Office. Pictures change only on
/// its ticks, so things that move at the same time reach the screen in one update, and between changes the app sleeps.
/// Main thread only, like the views.
final class MotionClock {
    static let shared = MotionClock()
    /// The shortest time a picture stays.
    static let tick: TimeInterval = 0.08
    static func tick(at time: TimeInterval) -> Int { Int((time / tick).rounded(.down)) }

    private struct Client { weak var owner: AnyObject?; var due: Int; var step: () -> Int? }
    private var clients: [ObjectIdentifier: Client] = [:]
    private var timer: Timer?
    private let now: () -> TimeInterval
    init(now: @escaping () -> TimeInterval = { Date().timeIntervalSince1970 }) { self.now = now }
    /// Nothing moves: no timer is set.
    var idle: Bool { clients.isEmpty }

    /// Calls `step` after `ticks`; it shows the next picture and returns how long that one stays, or nil when nothing moves any more.
    /// `even` waits for the next even tick, on which all loops change.
    func start(_ owner: AnyObject, after ticks: Int, even: Bool = false, _ step: @escaping () -> Int?) {
        let due = Self.tick(at: now()) + max(1, ticks)
        clients[ObjectIdentifier(owner)] = Client(owner: owner, due: even ? due + due % 2 : due, step: step)
        schedule()
    }
    func stop(_ owner: AnyObject) {
        guard clients.removeValue(forKey: ObjectIdentifier(owner)) != nil else { return }
        schedule()
    }
    /// Steps everything that is due; the timer calls it, tests call it directly.
    func fire() {
        let current = Self.tick(at: now())
        for (id, client) in clients where client.due <= current || client.due > current + Self.longest {
            guard client.owner != nil, let hold = client.step() else {
                // A step may have started its owner afresh; then the new entry stays.
                if clients[id]?.due == client.due { clients[id] = nil }
                continue
            }
            // Counted from when the step was due, so a late timer does not shift the loop.
            let next = client.due + max(1, hold)
            if clients[id]?.due == client.due { clients[id]?.due = next > current && next <= current + Self.longest ? next : current + max(1, hold) }
        }
        schedule()
    }
    /// The clock of the Mac may be set back; no wait is longer than this, so nothing freezes until the old time comes again.
    static let longest = 250
    private func schedule() {
        timer?.invalidate(); timer = nil
        guard let due = clients.values.map(\.due).min() else { return }
        let time = now(), wait = min(Double(due) * Self.tick - time, Double(Self.longest) * Self.tick)
        let next = Timer(timeInterval: max(0.001, wait + 0.002), repeats: false) { [weak self] _ in self?.fire() }
        // Common modes: things keep moving while a menu is open or a window is dragged.
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }
}
