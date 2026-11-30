import Foundation

struct SessionRecord: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var title: String
    var reps: Int
    var rivalReps: Int?
    var won: Bool?
    var avgForm: Int
    var xp: Int
}

struct Profile: Codable {
    var xp = 0
    var totalReps = 0
    var wins = 0
    var losses = 0
    var bossesBeaten = 0
    var perfectReps = 0
    var bestPace = 0          // best push-ups per minute in a timed round
    var bestSet = 0           // most push-ups in one session
    var streak = 0
    var lastDay: String?
    var stars: [String: Int] = [:]
    var history: [SessionRecord] = []
}

enum Leveling {
    /// XP needed to go from `level` to `level + 1`.
    static func xpToAdvance(from level: Int) -> Int { 100 + 40 * (level - 1) }

    static func progress(forXP xp: Int) -> (level: Int, into: Int, needed: Int) {
        var level = 1
        var rest = xp
        while rest >= xpToAdvance(from: level) {
            rest -= xpToAdvance(from: level)
            level += 1
        }
        return (level, rest, xpToAdvance(from: level))
    }

    static func level(forXP xp: Int) -> Int { progress(forXP: xp).level }

    static func rank(for level: Int) -> String {
        switch level {
        case ..<3: return "Recruit"
        case ..<6: return "Grinder"
        case ..<10: return "Brawler"
        case ..<15: return "Gladiator"
        case ..<20: return "Champion"
        case ..<30: return "Legend"
        default: return "Titan"
        }
    }
}

struct RecordOutcome {
    let xpGained: Int
    let oldLevel: Int
    let newLevel: Int
    let firstClear: Bool
    let newBestPace: Bool
}

final class ProfileStore: ObservableObject {
    static let shared = ProfileStore()

    @Published private(set) var profile: Profile
    private let key = "arena.profile.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let p = try? JSONDecoder().decode(Profile.self, from: data) {
            profile = p
        } else {
            profile = Profile()
        }
    }

    var level: Int { Leveling.level(forXP: profile.xp) }

    func stars(for stage: CampaignStage) -> Int { profile.stars[stage.id] ?? 0 }

    func record(config: BattleConfig, reps: Int, rivalReps: Int?, won: Bool?, avgForm: Int,
                perfect: Int, seconds: Double, stars: Int) -> RecordOutcome {
        var p = profile
        let oldLevel = Leveling.level(forXP: p.xp)

        let perRep = 6 + Int((6 * Double(avgForm) / 100).rounded())
        var xp = reps * perRep
        var firstClear = false
        if won == true, let kind = config.kind {
            var bonus = kind.winBonusXP
            if let stage = config.stage, (p.stars[stage.id] ?? 0) == 0 {
                firstClear = true
                bonus *= 2
            }
            if config.stage == nil { bonus = 30 }
            xp += bonus
        }

        p.xp += xp
        p.totalReps += reps
        p.perfectReps += perfect
        p.bestSet = max(p.bestSet, reps)
        if won == true { p.wins += 1 }
        if won == false { p.losses += 1 }
        if won == true, config.kind == .boss, firstClear { p.bossesBeaten += 1 }
        if let stage = config.stage, stars > (p.stars[stage.id] ?? 0) { p.stars[stage.id] = stars }

        var newBest = false
        if let d = config.duration, seconds >= 30 {
            let pace = Int((Double(reps) * 60 / d).rounded())
            if pace > p.bestPace { p.bestPace = pace; newBest = true }
        }

        let today = Self.dayString(Date())
        if p.lastDay != today, reps > 0 {
            let yesterday = Self.dayString(Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
            p.streak = p.lastDay == yesterday ? p.streak + 1 : 1
            p.lastDay = today
        }

        p.history.insert(SessionRecord(date: Date(), title: config.title, reps: reps, rivalReps: rivalReps,
                                       won: won, avgForm: avgForm, xp: xp), at: 0)
        if p.history.count > 100 { p.history.removeLast(p.history.count - 100) }

        profile = p
        save()
        return RecordOutcome(xpGained: xp, oldLevel: oldLevel, newLevel: Leveling.level(forXP: p.xp),
                             firstClear: firstClear, newBestPace: newBest)
    }

    func reset() {
        profile = Profile()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func dayString(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
