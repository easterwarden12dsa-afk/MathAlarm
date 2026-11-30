import CoreGraphics
import Vision

/// The body joints the app uses (a subset of what Vision finds).
enum Joint: CaseIterable, Hashable {
    case nose, neck
    case leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist
    case leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle

    var visionName: VNHumanBodyPoseObservation.JointName {
        switch self {
        case .nose: return .nose
        case .neck: return .neck
        case .leftShoulder: return .leftShoulder
        case .rightShoulder: return .rightShoulder
        case .leftElbow: return .leftElbow
        case .rightElbow: return .rightElbow
        case .leftWrist: return .leftWrist
        case .rightWrist: return .rightWrist
        case .leftHip: return .leftHip
        case .rightHip: return .rightHip
        case .leftKnee: return .leftKnee
        case .rightKnee: return .rightKnee
        case .leftAnkle: return .leftAnkle
        case .rightAnkle: return .rightAnkle
        }
    }
}

enum BodySide: CaseIterable {
    case left, right
    var shoulder: Joint { self == .left ? .leftShoulder : .rightShoulder }
    var elbow: Joint { self == .left ? .leftElbow : .rightElbow }
    var wrist: Joint { self == .left ? .leftWrist : .rightWrist }
    var hip: Joint { self == .left ? .leftHip : .rightHip }
    var knee: Joint { self == .left ? .leftKnee : .rightKnee }
    var ankle: Joint { self == .left ? .leftAnkle : .rightAnkle }
}

/// One detected body in one camera frame. Points are in image pixels,
/// origin top-left, y pointing down (the same frame the preview shows).
struct PoseFrame {
    var points: [Joint: CGPoint]
    var imageSize: CGSize

    subscript(_ j: Joint) -> CGPoint? { points[j] }

    static let bones: [(Joint, Joint)] = [
        (.leftShoulder, .rightShoulder),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftHip, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
        (.neck, .nose),
    ]

    /// Picks the most confidently detected person from Vision's results.
    static func best(from observations: [VNHumanBodyPoseObservation], imageSize size: CGSize) -> PoseFrame? {
        var best: PoseFrame?
        var bestScore: Float = 0
        for obs in observations {
            guard let all = try? obs.recognizedPoints(.all) else { continue }
            var pts: [Joint: CGPoint] = [:]
            var score: Float = 0
            for j in Joint.allCases {
                if let p = all[j.visionName], p.confidence > 0.25 {
                    pts[j] = CGPoint(x: p.location.x * size.width, y: (1 - p.location.y) * size.height)
                    score += p.confidence
                }
            }
            if score > bestScore, pts.count >= 3 {
                bestScore = score
                best = PoseFrame(points: pts, imageSize: size)
            }
        }
        return best
    }
}

// MARK: - Geometry helpers

extension CGPoint {
    func distance(to p: CGPoint) -> CGFloat { hypot(x - p.x, y - p.y) }
}

func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}

func midpoint(_ pts: [CGPoint]) -> CGPoint? {
    guard !pts.isEmpty else { return nil }
    let n = CGFloat(pts.count)
    return CGPoint(x: pts.map(\.x).reduce(0, +) / n, y: pts.map(\.y).reduce(0, +) / n)
}

/// Angle at `vertex` between the rays to `a` and `c`, in degrees (0…180).
func jointAngle(_ a: CGPoint, _ vertex: CGPoint, _ c: CGPoint) -> CGFloat {
    let v1x = a.x - vertex.x, v1y = a.y - vertex.y
    let v2x = c.x - vertex.x, v2y = c.y - vertex.y
    let m = hypot(v1x, v1y) * hypot(v2x, v2y)
    guard m > 0 else { return 180 }
    let cosv = max(-1, min(1, (v1x * v2x + v1y * v2y) / m))
    return acos(cosv) * 180 / .pi
}
