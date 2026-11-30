import CoreGraphics
import Foundation

enum FormGrade: String {
    case perfect = "Perfect", good = "Good", sloppy = "Sloppy"

    init(score: Int) {
        if score >= 90 { self = .perfect } else if score >= 70 { self = .good } else { self = .sloppy }
    }
}

struct RepEvent {
    let score: Int          // 0…100 form score
    let grade: FormGrade
    let cue: String?        // what to fix, if anything
}

enum RepOutcome {
    case rep(RepEvent)
    case noRep(String)      // a movement that didn't count, with the reason
}

/// What one frame tells us about the push-up.
struct PoseMetrics {
    /// Shoulder→wrist distance in pixels (averaged over visible arms).
    var armReach: CGFloat
    /// armReach ÷ (upper arm + forearm): ~1 with straight arms. Only set when
    /// the upper arm isn't foreshortened (so it can be trusted).
    var straightness: CGFloat?
    /// Angle at the hips between shoulders and ankles (or knees): 180 = a straight plank.
    var bodyLine: CGFloat?
    /// true when the hips sit below the shoulder→feet line (sagging), false when piked.
    var hipsLow: Bool?
    /// Only known from a side view: is the torso roughly horizontal?
    var torsoHorizontal: Bool?

    static func from(_ pose: PoseFrame, armTop: CGFloat) -> PoseMetrics? {
        var reaches: [CGFloat] = []
        var straights: [CGFloat] = []
        for side in BodySide.allCases {
            guard let s = pose[side.shoulder], let w = pose[side.wrist] else { continue }
            let reach = s.distance(to: w)
            reaches.append(reach)
            if let e = pose[side.elbow] {
                let upper = s.distance(to: e), fore = e.distance(to: w)
                if upper + fore > 1, upper >= 0.6 * fore {
                    straights.append(reach / (upper + fore))
                }
            }
        }
        guard !reaches.isEmpty else { return nil }
        var m = PoseMetrics(armReach: reaches.reduce(0, +) / CGFloat(reaches.count))
        if !straights.isEmpty { m.straightness = straights.max() }

        let shoulders = BodySide.allCases.compactMap { pose[$0.shoulder] }
        let hips = BodySide.allCases.compactMap { pose[$0.hip] }
        var feet = BodySide.allCases.compactMap { pose[$0.ankle] }
        if feet.isEmpty { feet = BodySide.allCases.compactMap { pose[$0.knee] } }

        if let sh = midpoint(shoulders), let hp = midpoint(hips) {
            let torso = sh.distance(to: hp)
            // A side view shows the torso at nearly full length; from the front it's foreshortened.
            let sideView = armTop > 0 && torso >= 0.6 * armTop
            if sideView {
                m.torsoHorizontal = abs(hp.y - sh.y) < abs(hp.x - sh.x) * 1.2
                if let ft = midpoint(feet), ft.distance(to: hp) > torso * 0.5 {
                    m.bodyLine = jointAngle(sh, hp, ft)
                    if abs(ft.x - sh.x) > 1 {
                        let t = (hp.x - sh.x) / (ft.x - sh.x)
                        let lineY = sh.y + t * (ft.y - sh.y)
                        m.hipsLow = hp.y > lineY
                    }
                }
            }
        }
        return m
    }
}

/// Turns a stream of poses into counted push-ups with a form score.
///
/// The main signal is how far the shoulders are from the wrists, relative to
/// the same distance with straight arms ("top"). It works from the side and
/// from the front, and doesn't care how the phone is rotated.
final class RepCounter {
    // Thresholds on reach ratio (reach ÷ top). In a side view, 0.72 ≈ 90° elbows.
    static let downRatio: CGFloat = 0.72      // must get below this for a rep
    static let deepRatio: CGFloat = 0.64      // ≈ 80° elbows: full marks for depth
    static let dipRatio: CGFloat = 0.86       // a dip below this that doesn't reach `downRatio` is a half rep
    static let upRatio: CGFloat = 0.92        // arms (nearly) locked out again
    static let leaveTopRatio: CGFloat = 0.90

    /// 0 at the top, 1 at full depth; where the "rep counts" line sits on the gauge.
    static var depthAtDownThreshold: Double { Double((1 - downRatio) / (1 - deepRatio)) }

    var strict = false

    private(set) var count = 0
    private(set) var ratio: CGFloat = 1
    private(set) var depth: Double = 0
    private(set) var visible = false
    private(set) var calibrated = false
    private(set) var plank: Bool?

    private enum Phase { case top, descending, bottom }
    private var phase: Phase = .top
    private var top: CGFloat = 0
    private var smooth: CGFloat?
    private var outlierFrames = 0
    private var lastSeen: Double = -100
    private var lastTime: Double?
    private var repStart: Double = 0
    private var minRatio: CGFloat = 1
    private var worstLine: CGFloat = 180
    private var worstLineHipsLow = true

    /// Starts a fresh count but keeps the calibration from the warm-up.
    func startCounting() {
        count = 0
        phase = .top
        minRatio = 1
        worstLine = 180
    }

    func process(_ pose: PoseFrame?, time: Double) -> RepOutcome? {
        let dt = lastTime.map { max(0, min(0.5, time - $0)) } ?? 1.0 / 30
        lastTime = time

        guard let pose, let m = PoseMetrics.from(pose, armTop: top) else {
            if time - lastSeen > 0.8 { visible = false }
            return nil
        }

        // Ignore single-frame glitches (a real body can't change this fast).
        if let s = smooth, s > 0, m.armReach > s * 1.5 || m.armReach < s * 0.5 {
            outlierFrames += 1
            if outlierFrames < 6 { return nil }
        }
        outlierFrames = 0
        lastSeen = time
        visible = true

        let s = smooth.map { $0 + (m.armReach - $0) * 0.55 } ?? m.armReach
        smooth = s

        // Calibrate "top" (straight arms).
        if let st = m.straightness, st > 0.97 {
            top = top == 0 ? s : top + (s - top) * 0.3
        } else if s > top {
            top = top == 0 ? s : top + (s - top) * 0.5
        } else {
            top += (s - top) * CGFloat(1 - exp(-dt / 15))
        }
        guard top > 1 else { return nil }
        calibrated = true

        ratio = s / top
        depth = Double(max(0, min(1, (1 - ratio) / (1 - Self.deepRatio))))
        plank = m.torsoHorizontal

        if phase != .top, let line = m.bodyLine, line < worstLine {
            worstLine = line
            worstLineHipsLow = m.hipsLow ?? true
        }

        switch phase {
        case .top:
            if ratio < Self.leaveTopRatio {
                phase = .descending
                repStart = time
                minRatio = ratio
                worstLine = m.bodyLine ?? 180
                worstLineHipsLow = m.hipsLow ?? true
            }
        case .descending:
            minRatio = min(minRatio, ratio)
            if ratio < Self.downRatio {
                phase = .bottom
            } else if ratio > Self.upRatio {
                phase = .top
                if minRatio < Self.dipRatio { return .noRep("Go lower!") }
            }
        case .bottom:
            minRatio = min(minRatio, ratio)
            if ratio > Self.upRatio {
                phase = .top
                return finishRep(duration: time - repStart)
            }
        }
        return nil
    }

    private func finishRep(duration: Double) -> RepOutcome {
        var score = 100
        var cue: String?
        if worstLine < 145 {
            if strict { return .noRep(worstLineHipsLow ? "No rep. Hips sagging" : "No rep. Hips too high") }
            score -= 35
            cue = worstLineHipsLow ? "Hips are sagging. Squeeze your core" : "Hips too high. Flatten your back"
        } else if worstLine < 160 {
            score -= 15
            cue = worstLineHipsLow ? "Keep your hips up" : "Drop your hips a little"
        }
        if minRatio > Self.deepRatio {
            score -= 10
            cue = cue ?? "A little deeper"
        }
        if duration < 0.5 {
            score -= 10
            cue = cue ?? "Control the movement"
        }
        count += 1
        score = max(0, score)
        return .rep(RepEvent(score: score, grade: FormGrade(score: score), cue: cue))
    }
}
