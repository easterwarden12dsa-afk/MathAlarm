import SwiftUI

/// A side-view figure doing a push-up. `depth` 0 = arms straight, 1 = chest down.
struct PushupFigure: View {
    var depth: Double
    var color: Color
    var facingRight = false

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            if facingRight {
                ctx.translateBy(x: w, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            let unit = min(w / 2.9, h / 1.2)
            let floorY = h * 0.94
            let armLen = unit * 0.95
            let handX = w / 2 - unit * 1.1
            let d = CGFloat(min(max(depth, 0), 1))

            let hand = CGPoint(x: handX, y: floorY)
            let shoulder = CGPoint(x: handX + unit * (0.06 + 0.14 * d), y: floorY - armLen * (1 - 0.6 * d))
            let foot = CGPoint(x: handX + unit * 2.3, y: floorY - unit * 0.07)
            let hip = lerp(shoulder, foot, 0.47)
            let knee = lerp(shoulder, foot, 0.74)

            let bx = shoulder.x - foot.x, by = shoulder.y - foot.y
            let blen = max(1, hypot(bx, by))
            let headR = unit * 0.19
            let head = CGPoint(x: shoulder.x + bx / blen * headR * 1.45, y: shoulder.y + by / blen * headR * 1.45 - headR * 0.4)

            // Two-bone arm: elbows point back toward the feet.
            let a = armLen * 0.52, b = armLen * 0.5
            let dist = min(shoulder.distance(to: hand), a + b - 0.5)
            let baseAngle = atan2(hand.y - shoulder.y, hand.x - shoulder.x)
            let cosA = max(-1, min(1, (a * a + dist * dist - b * b) / (2 * a * dist)))
            let ang = baseAngle - acos(cosA)
            let elbow = CGPoint(x: shoulder.x + a * cos(ang), y: shoulder.y + a * sin(ang))

            // Floor shadow
            let shadow = CGRect(x: hand.x - unit * 0.2, y: floorY - unit * 0.03, width: foot.x - hand.x + unit * 0.4, height: unit * 0.08)
            ctx.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(0.35)))

            let limb = color.opacity(0.75)
            func seg(_ pts: [CGPoint], _ width: CGFloat, _ c: Color) {
                var p = Path()
                p.move(to: pts[0])
                for q in pts.dropFirst() { p.addLine(to: q) }
                ctx.stroke(p, with: .color(c), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            seg([hip, knee, foot], unit * 0.15, limb)
            seg([shoulder, hip], unit * 0.24, color)
            seg([shoulder, elbow, hand], unit * 0.13, limb)
            ctx.fill(Path(ellipseIn: CGRect(x: head.x - headR, y: head.y - headR, width: headR * 2, height: headR * 2)), with: .color(color))
        }
    }

    /// Depth of an idle "demo" push-up at time `t` for a rival with this pace.
    static func demoDepth(at t: Double, perMinute: Int) -> Double {
        let period = 60 / Double(max(perMinute, 1))
        let motion = min(1.0, period * 0.8)
        let phase = t.truncatingRemainder(dividingBy: period)
        return phase < motion ? sin(.pi * phase / motion) : 0
    }
}

/// A rival's figure doing push-ups at their own pace, forever.
struct DemoRival: View {
    let opponent: Opponent
    var body: some View {
        TimelineView(.animation) { tl in
            PushupFigure(depth: PushupFigure.demoDepth(at: tl.date.timeIntervalSinceReferenceDate, perMinute: opponent.perMinute),
                         color: opponent.color)
        }
    }
}

struct LevelHeader: View {
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        let p = Leveling.progress(forXP: store.profile.xp)
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.accent.gradient)
                VStack(spacing: -2) {
                    Text("LVL").font(.system(size: 10, weight: .heavy, design: .rounded))
                    Text("\(p.level)").font(.system(size: 26, weight: .black, design: .rounded))
                }
                .foregroundStyle(.black)
            }
            .frame(width: 60, height: 60)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Leveling.rank(for: p.level)).font(.title3.weight(.heavy))
                    Spacer()
                    Text("\(p.into) / \(p.needed) XP").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(p.into), total: Double(p.needed)).tint(Theme.accent)
                Text("\(store.profile.totalReps) push-ups · \(store.profile.streak)-day streak")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

struct Avatar: View {
    let opponent: Opponent
    var size: CGFloat = 48
    var body: some View {
        ZStack {
            Circle().fill(opponent.color.gradient)
            Text(initials).font(.system(size: size * 0.36, weight: .black, design: .rounded)).foregroundStyle(.black.opacity(0.8))
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            if opponent.kind != .duel {
                Image(systemName: opponent.kind.symbol)
                    .font(.system(size: size * 0.26, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .padding(size * 0.06)
                    .background(Circle().fill(Theme.bg))
                    .offset(x: size * 0.08, y: -size * 0.08)
            }
        }
    }

    private var initials: String {
        let words = opponent.name.split(separator: " ").filter { $0.first?.isLetter == true }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }
}

struct StarRow: View {
    let stars: Int
    var size: CGFloat = 12
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < stars ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < stars ? Theme.gold : .white.opacity(0.25))
            }
        }
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var color: Color = .white
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
    }
}
