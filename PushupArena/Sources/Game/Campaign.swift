import SwiftUI

enum StageKind: String, Codable {
    case duel, miniBoss, boss

    var label: String {
        switch self {
        case .duel: return "Duel"
        case .miniBoss: return "Mini-boss"
        case .boss: return "Boss"
        }
    }

    var symbol: String {
        switch self {
        case .duel: return "figure.strengthtraining.traditional"
        case .miniBoss: return "bolt.fill"
        case .boss: return "crown.fill"
        }
    }

    var winBonusXP: Int {
        switch self {
        case .duel: return 40
        case .miniBoss: return 90
        case .boss: return 180
        }
    }
}

struct Opponent: Identifiable, Hashable {
    let id: String
    let name: String
    let title: String
    let kind: StageKind
    /// Push-ups this rival does in a 60-second round.
    let perMinute: Int
    let fatigue: Double       // how much they slow down by the end (0.3 = 30 % slower)
    let pauseChance: Double   // chance of a short rest after a rep
    let hue: Double
    let taunt: String

    var color: Color { Color(hue: hue, saturation: 0.72, brightness: 0.98) }

    /// How many push-ups they aim for in a round of this length.
    func targetReps(duration: Double) -> Int {
        let minutes = duration / 60
        let scaled = minutes <= 1 ? Double(perMinute) * minutes : Double(perMinute) * pow(minutes, 0.85)
        return max(3, Int(scaled.rounded()))
    }
}

struct CampaignStage: Identifiable, Hashable {
    let id: String
    let zone: Int
    let index: Int
    let opponent: Opponent
    let duration: Double
}

struct Zone: Identifiable {
    let id: Int
    let name: String
    let blurb: String
    let hue: Double
    let stages: [CampaignStage]
    var color: Color { Color(hue: hue, saturation: 0.7, brightness: 0.95) }
}

enum Campaign {
    static let zones: [Zone] = build()
    static let allStages: [CampaignStage] = zones.flatMap(\.stages)

    static func stage(after stage: CampaignStage) -> CampaignStage? {
        guard let i = allStages.firstIndex(of: stage), i + 1 < allStages.count else { return nil }
        return allStages[i + 1]
    }

    static func isUnlocked(_ stage: CampaignStage, stars: [String: Int]) -> Bool {
        guard let i = allStages.firstIndex(of: stage) else { return false }
        return i == 0 || (stars[allStages[i - 1].id] ?? 0) > 0
    }

    private typealias Row = (name: String, title: String, pace: Int, taunt: String)

    private static func build() -> [Zone] {
        let table: [(String, String, Double, [Row])] = [
            ("Rookie Yard", "Dusty mats and loud whistles. Everyone starts here.", 0.07, [
                ("Pip", "The intern", 8, "I mostly carry coffee. How hard can this be?"),
                ("Lenny Noodlearms", "Gym regular", 10, "My arms are noodles but my heart is steel."),
                ("Gus Gravel", "Groundskeeper", 12, "I rake gravel all day. You're just more gravel."),
                ("Coach Brick", "Whistle of doom", 14, "Drop and give me fourteen. Then we'll talk."),
                ("Sergeant Slab", "Ruler of the Yard", 15, "Nobody leaves my yard without earning it."),
            ]),
            ("Iron Docks", "Salt air, chains and people who lift anchors for fun.", 0.55, [
                ("Rusty Rhee", "Crane operator", 16, "I've seen cargo move faster than you."),
                ("Marla Anchor", "Harbor pilot", 18, "Steady and strong. Can you keep up?"),
                ("Big Teo", "Rope hauler", 20, "Every rep I pull a ship in. What do you pull?"),
                ("The Deckhand", "Never misses a shift", 22, "I do push-ups between every crate."),
                ("Captain Hullcrusher", "Lord of the Docks", 23, "Abandon hope. Or abandon your plank."),
            ]),
            ("Neon Gym", "Bass drops, laser lights, zero rest.", 0.83, [
                ("Vex", "Night-shift lifter", 24, "I train at 3 a.m. You train when?"),
                ("Juno Pulse", "Cardio queen", 26, "My heart rate is my hype man."),
                ("DJ Rep", "Drops reps on the beat", 28, "Every beat is a push-up. Try to keep tempo."),
                ("Glitch", "Moves between frames", 30, "Blink and I've done three more."),
                ("Overclock", "The machine of Neon Gym", 31, "Running at 120 %. No cooldown."),
            ]),
            ("Frost Peak", "Thin air, frozen ground, warm hearts (not really).", 0.52, [
                ("Yeti Jr.", "Still growing", 32, "My dad is bigger. I'm faster."),
                ("Sora Ice", "Mountain guide", 34, "Cold muscles are slow muscles. Not mine."),
                ("Brakk", "Ice wall climber", 36, "I climb walls with no rope. This is easy."),
                ("Avalanche Annie", "Comes down hard", 38, "Once I start, I don't stop."),
                ("The Glacier King", "Throne of the Peak", 39, "Ice is patient. Ice always wins."),
            ]),
            ("Titan's Arena", "The final arena. Only legends get this far.", 0.0, [
                ("Nova", "Rising star", 40, "I was you, once. Then I got stronger."),
                ("Kaiju Kid", "Smashes records", 42, "Records are just numbers I already broke."),
                ("Atlas Prime", "Carries the world", 44, "The world is heavy. You are not."),
                ("The Warden", "Gatekeeper of Titan", 46, "No one sees Titan without beating me."),
                ("Titan", "Final boss", 48, "Ninety seconds. Everything you've got."),
            ]),
        ]

        return table.enumerated().map { (zi, z) -> Zone in
            let (name, blurb, hue, rows) = z
            let stages: [CampaignStage] = rows.enumerated().map { (si, r) -> CampaignStage in
                let kind: StageKind = si == 4 ? .boss : (si == 3 ? .miniBoss : .duel)
                let duration: Double = kind == .boss ? (zi == 4 ? 90 : 75) : 60
                let opp = Opponent(
                    id: "z\(zi + 1)s\(si + 1)",
                    name: r.name,
                    title: r.title,
                    kind: kind,
                    perMinute: r.pace,
                    fatigue: kind == .boss ? 0.18 : 0.35,
                    pauseChance: max(0.01, 0.08 - Double(zi) * 0.016),
                    hue: (hue + Double(si) * 0.045).truncatingRemainder(dividingBy: 1),
                    taunt: r.taunt
                )
                return CampaignStage(id: opp.id, zone: zi, index: si, opponent: opp, duration: duration)
            }
            return Zone(id: zi, name: name, blurb: blurb, hue: hue, stages: stages)
        }
    }
}

/// Ready-made rivals for quick 1v1s.
enum QuickRivals {
    static let presets: [Opponent] = [
        make("Pip", "Easy", 12, 0.07, "First time? Me too."),
        make("Marla Anchor", "Medium", 20, 0.55, "Steady and strong. Can you keep up?"),
        make("Juno Pulse", "Hard", 28, 0.83, "My heart rate is my hype man."),
        make("Atlas Prime", "Beast", 40, 0.0, "The world is heavy. You are not."),
    ]

    static func make(_ name: String, _ title: String, _ pace: Int, _ hue: Double, _ taunt: String) -> Opponent {
        Opponent(id: "quick-\(name)-\(pace)", name: name, title: title, kind: .duel, perMinute: pace,
                 fatigue: 0.3, pauseChance: 0.03, hue: hue, taunt: taunt)
    }

    static func shadow(bestPace: Int) -> Opponent {
        let pace = max(10, Int((Double(bestPace) * 1.05).rounded()))
        return Opponent(id: "quick-shadow-\(pace)", name: "Your Shadow", title: "Your best, plus 5 %", kind: .duel,
                        perMinute: pace, fatigue: 0.3, pauseChance: 0.02, hue: 0.72,
                        taunt: "I'm you on your best day. Beat yourself.")
    }
}

/// What a battle screen is asked to run.
struct BattleConfig: Identifiable {
    enum Mode {
        case campaign(CampaignStage)
        case quick(Opponent, duration: Double)
        case training
    }

    let id = UUID()
    let mode: Mode

    var opponent: Opponent? {
        switch mode {
        case .campaign(let s): return s.opponent
        case .quick(let o, _): return o
        case .training: return nil
        }
    }

    var duration: Double? {
        switch mode {
        case .campaign(let s): return s.duration
        case .quick(_, let d): return d
        case .training: return nil
        }
    }

    var kind: StageKind? { opponent?.kind }

    var stage: CampaignStage? {
        if case .campaign(let s) = mode { return s }
        return nil
    }

    var title: String {
        switch mode {
        case .campaign(let s): return "\(s.opponent.kind.label): \(s.opponent.name)"
        case .quick(let o, _): return "1v1 vs \(o.name)"
        case .training: return "Training"
        }
    }

    /// One line explaining how to win.
    var rules: String {
        guard let o = opponent, let d = duration else {
            return "No timer, no rival. Every push-up earns XP. Tap Finish when you're done."
        }
        switch o.kind {
        case .duel:
            return "\(Int(d)) seconds. Do more push-ups than \(o.name) before the time runs out."
        case .miniBoss, .boss:
            return "Your push-ups hit \(o.name) (Perfect form is a critical hit). Their push-ups hit you. Drain their HP first, within \(Int(d)) s."
        }
    }
}
