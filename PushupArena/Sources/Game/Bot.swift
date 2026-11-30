import Foundation

/// Small deterministic random generator (SplitMix64).
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A rival that "does" push-ups on a human-looking schedule: a quick start,
/// slowing down as they tire, the odd short rest. Nobody is actually there,
/// but its counter and figure move like a real opponent's.
final class BotRunner {
    let duration: Double
    private(set) var count = 0
    /// > 1 makes the remaining reps faster (bosses use it when enraged).
    var speed: Double = 1

    private var rng: SeededRandom
    private let base: Double
    private let fatigue: Double
    private let pauseChance: Double
    private var nextRepEnd: Double
    private var motion: Double

    init(opponent: Opponent, duration: Double, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        self.duration = duration
        var r = SeededRandom(state: seed)
        fatigue = opponent.fatigue
        pauseChance = opponent.pauseChance

        // Good days and bad days: ±1 rep around the target.
        let target = max(1, opponent.targetReps(duration: duration) + Int.random(in: -1...1, using: &r))
        rng = r
        let startDelay = 0.7
        let expectedRest = Double(target) * opponent.pauseChance * 1.8
        let budget = max(duration * 0.96 - startDelay - expectedRest, duration * 0.5)
        base = budget / (Double(target) * (1 + opponent.fatigue / 2))

        nextRepEnd = 0
        motion = 0.8
        let first = nextInterval(progress: 0)
        nextRepEnd = startDelay + first.interval
        motion = first.motion
    }

    private func nextInterval(progress p: Double) -> (interval: Double, motion: Double) {
        let jitter = Double.random(in: 0.85...1.15, using: &rng)
        let work = max(0.6, base * (1 + fatigue * p) * jitter / speed)
        var rest = 0.0
        if p > 0.15, Double.random(in: 0...1, using: &rng) < pauseChance {
            rest = Double.random(in: 1.2...2.4, using: &rng)
        }
        return (work + rest, min(1.0, max(0.45, work * 0.8)))
    }

    /// Moves the rival's clock to `t` seconds into the round.
    /// Returns how many push-ups they finished since the last call.
    @discardableResult
    func advance(to t: Double) -> Int {
        var done = 0
        while t >= nextRepEnd, nextRepEnd <= duration {
            count += 1
            done += 1
            let next = nextInterval(progress: nextRepEnd / duration)
            nextRepEnd += next.interval
            motion = next.motion
        }
        return done
    }

    /// 0 = arms straight, 1 = chest at the floor. Drives the animated figure.
    func depth(at t: Double) -> Double {
        let start = nextRepEnd - motion
        guard t >= start, t < nextRepEnd, nextRepEnd <= duration else { return 0 }
        let f = (t - start) / motion
        return sin(.pi * f)
    }
}
