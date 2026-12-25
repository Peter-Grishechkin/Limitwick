import Foundation
import CoreGraphics

// The mascots and their animations: every state reads without motion, faces and hats are never hidden, loops fit the README loop
// and nothing redraws more often than its budget. What an animation costs is how many pictures a second it shows.

func check(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    if !condition() { fatalError("FAILED (line \(line)): \(message)") }
}

/// How many pixels differ between two pictures.
func difference(_ a: PixelGrid, _ b: PixelGrid) -> Int { zip(a.pixels, b.pixels).filter { $0 != $1 }.count }

@main struct SessionMascotTests {
    static func main() {
        let providers = [SessionProvider.claude, .codex]
        for provider in providers {
            var stills: [MascotAct: MascotPose] = [:]
            for act in MascotMotion.all {
                let clip = MascotMotion.clip(act, provider), what = "\(provider) \(act)"
                check(clip.once == act.once && clip.cuts.allSatisfy { $0.hold > 0 } && clip.cuts.indices.contains(clip.still), "\(what): a sound clip")
                check(clip.once || 48 % clip.ticks == 0, "\(what): \(clip.ticks) ticks fit the README loop")
                check(clip.once || clip.cuts.count == 1 || clip.cuts.allSatisfy { $0.hold % 2 == 0 }, "\(what): a loop changes on even ticks")
                // The budget: loops up to 6.25 pictures a second, a starving mascot under 2, short scenes up to 7.5, sleep none.
                let limit: Double
                switch act { case .sleep, .lost, .down: limit = 0; case .ask(2): limit = 2; default: limit = clip.once ? 7.5 : 6.25 }
                check(clip.changesPerSecond <= limit + 0.001, "\(what): \(clip.changesPerSecond) pictures a second")
                let still = clip.cuts[clip.still].pose
                check(!stills.values.contains(still), "\(what): its still drawing is its own")
                stills[act] = still
                // Whatever it holds, the face shows: another expression changes the picture.
                for cut in clip.cuts {
                    var other = cut.pose
                    other.eyes = other.eyes == .crossed ? .wide : .crossed; other.screen = other.screen == .crossed ? .wide : .crossed
                    let wearer = MascotWearer(provider, outfit: SessionOutfit(headwear: .cap, eyewear: .none))
                    let picture = Mascot.draw(wearer, cut.pose)
                    // Hidden for a moment is fine while something passes: a page being turned, the flat first frame of a new tile.
                    if cut.hold > 2 { check(difference(picture, Mascot.draw(wearer, other)) >= 6, "\(what): the face shows") }
                    // The light in the tile's corner stays clear, 87...94 × 6...13 pt.
                    guard !clip.once else { continue }
                    for y in 3...6 { for x in 44...46 { check(picture[x, y] == 0, "\(what): \(x),\(y) is under the corner light") } }
                    // So does the count of agents in the other corner, 6...24 × 6...16 pt with one digit.
                    for y in 3...7 { for x in 3...12 { check(picture[x, y] == 0, "\(what): \(x),\(y) is under the count of agents") } }
                }
            }
            // The hat carries the session's colour, so it shows in every state with every outfit; so does the picture's own shape.
            for headwear in SessionOutfit.Headwear.allCases {
                for (act, pose) in stills {
                    let picture = Mascot.draw(MascotWearer(provider, hat: 5, outfit: SessionOutfit(headwear: headwear, eyewear: .none)), pose)
                    check(picture.pixels.filter { $0 & 0xFFFFFF == Mascot.hats[5] }.count >= 6, "\(provider) \(act): the \(headwear) shows its colour")
                }
            }
            // Glasses change a face but leave an expression readable.
            for eyewear in [SessionOutfit.Eyewear.sunglasses, .monocle] {
                let wearer = MascotWearer(provider, outfit: SessionOutfit(headwear: .cap, eyewear: eyewear)), plain = MascotWearer(provider)
                check(difference(Mascot.draw(wearer, MascotPose()), Mascot.draw(plain, MascotPose())) > 0, "\(provider): \(eyewear) show")
                var wide = MascotPose(); wide.eyes = .wide; wide.screen = .wide
                check(difference(Mascot.draw(wearer, MascotPose()), Mascot.draw(wearer, wide)) >= 6, "\(provider): wide eyes behind \(eyewear)")
            }
            // Under the pointer a sleeper opens its eyes.
            let asleep = stills[.sleep(1)]!
            check(asleep.lookingUp != asleep && asleep.lookingUp.eyes == .open && asleep.lookingUp.awake == 0, "\(provider) wakes under the pointer")
        }
        // A window full of work is redrawn as often as one tile: whatever the phases, all loops change on the same ticks.
        do {
            let now: TimeInterval = 1_800_000_000
            let loads: [(MascotAct, SessionProvider)] = [(.tool(.shell), .claude), (.tool(.read), .codex), (.think, .codex), (.ask(0), .claude), (.tool(.edit), .claude), (.tool(.web), .codex)]
            let start = MotionClock.tick(at: now)
            let changes = Set((0..<48).filter { step in
                loads.enumerated().contains { i, load in
                    let clip = MascotMotion.clip(load.0, load.1), tick = start + step + SessionStore.hat(for: "s\(i)", count: 24) * 2
                    return clip.pose(at: tick) != clip.pose(at: tick - 1)
                }
            })
            check(Double(changes.count) / (48 * MotionClock.tick) <= 6.25 + 0.001, "\(changes.count) redraws in 3.84 s")
        }
        // A clip: positions wrap in a loop, stay at the end of a scene.
        let loop = MascotMotion.clip(.think, .claude), scene = MascotMotion.clip(.cheer, .claude)
        check(loop.pose(at: 5) == loop.pose(at: 5 + loop.ticks) && loop.pose(at: -1) == loop.pose(at: loop.ticks - 1), "a loop wraps")
        check(scene.pose(at: 10_000) == scene.cuts.last!.pose && scene.next(after: 10_000) == nil && scene.next(after: 0) == scene.cuts[0].hold, "a scene ends")
        // Kept pictures: the same pose is the same image.
        check(MascotCache.image(MascotWearer(.claude), MascotPose()) === MascotCache.image(MascotWearer(.claude), MascotPose()), "drawn once")

        // The context frame: 5 segments per side, clockwise from the top-left corner, clear of the rounded corners, 2 pt apart.
        let tile = CGSize(width: 100, height: 112)
        func ends(_ index: Int) -> (CGPoint, CGPoint) { SessionFrame.segment(index, in: tile, inset: 1) }
        check(ends(0).0 == CGPoint(x: 5, y: 1) && abs(ends(4).1.x - 95) < 0.001 && ends(4).1.y == 1, "top side runs left to right")
        check(ends(5).0 == CGPoint(x: 99, y: 5) && abs(ends(9).1.y - 107) < 0.001 && ends(9).1.x == 99, "right side runs down")
        check(ends(10).0 == CGPoint(x: 95, y: 111) && abs(ends(14).1.x - 5) < 0.001 && ends(14).1.y == 111, "bottom side runs right to left")
        check(ends(15).0 == CGPoint(x: 1, y: 107) && abs(ends(19).1.y - 5) < 0.001 && ends(19).1.x == 1, "left side runs up")
        for index in 0..<SessionContext.segmentCount where index % 5 != 4 {
            let gap = hypot(ends(index + 1).0.x - ends(index).1.x, ends(index + 1).0.y - ends(index).1.y)
            check(abs(gap - SessionFrame.gap) < 0.001, "segment \(index) keeps the gap")
        }
        check(SessionFrame.segment(0, in: tile, inset: 0.5).0 == CGPoint(x: 5, y: 0.5), "the track runs half a point further out")
        print("Session mascot tests passed")
    }
}
