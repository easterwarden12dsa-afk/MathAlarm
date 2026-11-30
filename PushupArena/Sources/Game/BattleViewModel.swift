import QuartzCore
import SwiftUI
import UIKit

struct Flash: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let color: Color
}

struct BattleResult {
    enum Outcome { case win, loss, draw, done }
    let outcome: Outcome
    let playerReps: Int
    let rivalReps: Int?
    let rivalName: String?
    let detail: String
    let avgForm: Int
    let perfect: Int
    let stars: Int
    let record: RecordOutcome
}

final class BattleViewModel: ObservableObject {
    enum Phase: Equatable { case setup, countdown(Int), fighting, finished }

    @Published private(set) var phase: Phase = .setup
    @Published private(set) var playerReps = 0
    @Published private(set) var botReps = 0
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var botDepth: Double = 0
    @Published private(set) var playerDepth: Double = 0
    @Published private(set) var visible = false
    @Published private(set) var armsStraight = false
    @Published private(set) var plankOK: Bool?
    @Published private(set) var readiness: Double = 0
    @Published private(set) var flash: Flash?
    @Published private(set) var cue: String?
    @Published private(set) var lostTracking = false
    @Published private(set) var bossHP: Double = 1
    @Published private(set) var playerHP: Double = 1
    @Published private(set) var enraged = false
    @Published private(set) var result: BattleResult?
    @Published private(set) var noseMode: Bool

    let config: BattleConfig
    let camera = CameraManager()
    let poseStream = PoseStream()

    private let counter = RepCounter()
    private let announcer = Announcer.shared
    private var bot: BotRunner?
    private var timer: Timer?
    private var appeared = false
    private var fightStart: Double = 0
    private var countdownStart: Double = 0
    private var readySince: Double?
    private var scores: [Int] = []
    private var damageDealt: Double = 0
    private var damageTaken: Double = 0
    private var hpPool: Double = 1
    private var lastLeader = 0
    private var lastLeadCall: Double = -100
    private var lastCueCall: Double = -100
    private var spokenMarks = Set<Int>()
    private var lastTap: Double = 0
    private var flashWork: DispatchWorkItem?
    private var cueWork: DispatchWorkItem?

    init(config: BattleConfig) {
        self.config = config
        noseMode = SettingsKey.noseMode
        counter.strict = UserDefaults.standard.bool(forKey: SettingsKey.strict)
        if let o = config.opponent, let d = config.duration {
            hpPool = max(3, (Double(o.targetReps(duration: d)) * 0.95).rounded())
        }
    }

    var opponent: Opponent? { config.opponent }
    var isHPBattle: Bool { config.kind == .boss || config.kind == .miniBoss }
    var timeLeft: Double? { config.duration.map { max(0, $0 - elapsed) } }
    var hpTotal: Int { Int(hpPool) }
    /// Where the "rep counts" mark sits on the depth gauge (0…1).
    static var depthLine: Double { RepCounter.depthAtDownThreshold }

    // MARK: - Lifecycle

    func appear() {
        guard !appeared else { return }
        appeared = true
        UIApplication.shared.isIdleTimerDisabled = true
        announcer.activate()
        if !noseMode { startCamera() }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        announcer.say(noseMode
            ? "Put the phone under your chest and tap start."
            : "Get into a plank where the camera can see your whole body.")
    }

    func disappear() {
        timer?.invalidate()
        timer = nil
        camera.onPose = nil
        camera.stop()
        announcer.deactivate()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func startCamera() {
        camera.onPose = { [weak self] pose in self?.handlePose(pose) }
        camera.start()
    }

    func useNoseMode() {
        UserDefaults.standard.set("nose", forKey: SettingsKey.countingMode)
        camera.onPose = nil
        camera.stop()
        noseMode = true
    }

    func restart() {
        phase = .setup
        playerReps = 0
        botReps = 0
        elapsed = 0
        botDepth = 0
        readiness = 0
        readySince = nil
        scores = []
        damageDealt = 0
        damageTaken = 0
        bossHP = 1
        playerHP = 1
        enraged = false
        result = nil
        cue = nil
        lastLeader = 0
        spokenMarks = []
        bot = nil
        counter.startCounting()
        announcer.say("Rematch. Get in position.")
    }

    // MARK: - Flow

    func beginCountdown() {
        guard phase == .setup else { return }
        countdownStart = CACurrentMediaTime()
        phase = .countdown(3)
        announcer.say("3", interrupt: true)
    }

    private func startFight(at now: Double) {
        phase = .fighting
        fightStart = now
        elapsed = 0
        counter.startCounting()
        if let o = opponent, let d = config.duration {
            bot = BotRunner(opponent: o, duration: d)
        }
        announcer.say("Go!", interrupt: true)
        announcer.bigMoment()
    }

    func finishTraining() {
        guard phase == .fighting else { return }
        finish()
    }

    private func tick() {
        let now = CACurrentMediaTime()
        switch phase {
        case .setup:
            guard !noseMode else { return }
            let ready = counter.visible && counter.calibrated && counter.ratio > 0.88 && counter.plank != false
            if ready {
                let since = readySince ?? now
                readySince = since
                readiness = min(1, (now - since) / 1.2)
                if readiness >= 1 { beginCountdown() }
            } else if readySince != nil || readiness != 0 {
                readySince = nil
                readiness = 0
            }

        case .countdown(let shown):
            let left = 3 - Int(now - countdownStart)
            if left <= 0 {
                startFight(at: now)
            } else if left != shown {
                phase = .countdown(left)
                announcer.say("\(left)", interrupt: true)
            }

        case .fighting:
            elapsed = now - fightStart
            if let bot {
                let done = bot.advance(to: elapsed)
                if done > 0 { rivalScored(done) }
                botDepth = bot.depth(at: elapsed)
            }
            if noseMode, playerDepth > 0 {
                playerDepth = max(0, playerDepth - 1.0 / 12)
            }
            let lost = !noseMode && !counter.visible
            if lost != lostTracking { lostTracking = lost }
            announceTime()
            if let d = config.duration, elapsed >= d { finish() }

        case .finished:
            if botDepth != 0 { botDepth = 0 }
        }
    }

    private func announceTime() {
        guard let left = timeLeft, let d = config.duration else { return }
        let marks = (d > 40 ? [30] : []) + [10, 5, 4, 3, 2, 1]
        for m in marks where left <= Double(m) && !spokenMarks.contains(m) {
            spokenMarks.insert(m)
            if left < Double(m) - 0.8 { continue }   // skipped (e.g. on a slow frame), don't say it late
            switch m {
            case 30: announcer.say("30 seconds left")
            case 10: announcer.say("10 seconds! Push!")
            default: announcer.say("\(m)")
            }
        }
    }

    // MARK: - Input

    private func handlePose(_ pose: PoseFrame?) {
        poseStream.pose = pose
        let outcome = counter.process(pose, time: CACurrentMediaTime())
        if visible != counter.visible { visible = counter.visible }
        let straight = counter.calibrated && counter.ratio > 0.88
        if armsStraight != straight { armsStraight = straight }
        if plankOK != counter.plank { plankOK = counter.plank }
        playerDepth = counter.depth

        guard phase == .fighting, let outcome else { return }
        switch outcome {
        case .rep(let e):
            playerScored(score: e.score, grade: e.grade, cue: e.cue)
        case .noRep(let why):
            showFlash(why.uppercased(), color: .orange)
            speakCue(why)
        }
    }

    /// Nose-tap mode: the phone lies under your chest and you touch it with your nose.
    func noseTap() {
        let now = CACurrentMediaTime()
        switch phase {
        case .setup:
            beginCountdown()
        case .fighting:
            guard now - lastTap > 0.3 else { return }
            lastTap = now
            playerDepth = 1
            playerScored(score: 85, grade: .good, cue: nil)
        default:
            break
        }
    }

    // MARK: - Scoring

    private func playerScored(score: Int, grade: FormGrade, cue: String?) {
        playerReps += 1
        scores.append(score)
        announcer.playerTick()
        announcer.say("\(playerReps)", interrupt: true)

        if isHPBattle {
            let dmg: Double = noseMode ? 1 : (grade == .perfect ? 1.25 : (grade == .good ? 1.0 : 0.6))
            damageDealt += dmg
            bossHP = max(0, 1 - damageDealt / hpPool)
            showFlash(grade == .perfect && !noseMode ? "CRIT! −1.25" : "−\(formatDamage(dmg))",
                      color: grade == .perfect ? Theme.gold : Theme.you)
            if config.kind == .boss, !enraged, bossHP <= 0.5, bossHP > 0 {
                enraged = true
                bot?.speed = 1.25
                announcer.say("\(opponent?.name ?? "The boss") is enraged!")
            }
        } else {
            showFlash(noseMode ? "REP!" : grade.rawValue.uppercased(), color: Theme.gradeColor(grade))
        }

        if let cue, grade != .perfect { speakCue(cue) }
        checkLead()
        if isHPBattle, bossHP <= 0 { finish() }
    }

    private func rivalScored(_ n: Int) {
        botReps += n
        announcer.rivalTick()
        if isHPBattle {
            damageTaken += Double(n)
            playerHP = max(0, 1 - damageTaken / hpPool)
            if playerHP <= 0 { finish(); return }
        }
        checkLead()
    }

    private func checkLead() {
        guard opponent != nil, phase == .fighting else { return }
        let diff = isHPBattle ? (damageDealt - damageTaken) : Double(playerReps - botReps)
        let leader = diff > 0 ? 1 : (diff < 0 ? -1 : 0)
        let now = CACurrentMediaTime()
        guard leader != 0, leader != lastLeader else { return }
        lastLeader = leader
        guard elapsed > 4, now - lastLeadCall > 4 else { return }
        lastLeadCall = now
        announcer.say(leader > 0 ? "You're in the lead!" : "\(opponent?.name ?? "Your rival") is ahead!")
    }

    private func speakCue(_ text: String) {
        let now = CACurrentMediaTime()
        cue = text
        cueWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.cue = nil }
        cueWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
        guard now - lastCueCall > 3 else { return }
        lastCueCall = now
        announcer.say(text)
    }

    private func showFlash(_ text: String, color: Color) {
        flash = Flash(text: text, color: color)
        flashWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flash = nil }
        flashWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private func formatDamage(_ d: Double) -> String {
        d == d.rounded() ? String(Int(d)) : String(format: "%.2g", d)
    }

    // MARK: - End

    private func finish() {
        guard phase == .fighting else { return }
        phase = .finished
        lostTracking = false
        cue = nil

        let avg = scores.isEmpty ? 0 : scores.reduce(0, +) / scores.count
        let perfect = noseMode ? 0 : scores.filter { $0 >= 90 }.count
        let rivalName = opponent?.name

        var outcome: BattleResult.Outcome = .done
        var detail = ""
        if let name = rivalName {
            if isHPBattle {
                if bossHP <= 0 {
                    outcome = .win
                    detail = "\(name) is down! You kept \(Int((playerHP * 100).rounded())) % of your HP."
                } else if playerHP <= 0 {
                    outcome = .loss
                    detail = "\(name) knocked you out with \(Int((bossHP * 100).rounded())) % HP left."
                } else if bossHP < playerHP {
                    outcome = .win
                    detail = "Time! \(name) has less HP left than you."
                } else if bossHP > playerHP {
                    outcome = .loss
                    detail = "Time! \(name) still has more HP than you."
                } else {
                    outcome = .draw
                    detail = "Time! Dead even."
                }
            } else {
                if playerReps > botReps {
                    outcome = .win
                    detail = "You beat \(name) by \(playerReps - botReps)."
                } else if playerReps < botReps {
                    outcome = .loss
                    detail = "\(name) won by \(botReps - playerReps). Run it back!"
                } else {
                    outcome = .draw
                    detail = "A tie! Rematch to settle it."
                }
            }
        } else {
            let mins = Int(elapsed) / 60, secs = Int(elapsed) % 60
            detail = "\(playerReps) push-ups in \(mins):\(String(format: "%02d", secs))."
        }

        var stars = 0
        if outcome == .win {
            stars = 1
            let margin = isHPBattle ? (playerHP >= 0.5) : (playerReps - botReps >= 3)
            if margin { stars += 1 }
            let clean = noseMode ? (playerReps - botReps >= 6) : (avg >= 85)
            if clean { stars += 1 }
        }

        let won: Bool? = (rivalName == nil || outcome == .draw) ? nil : (outcome == .win)
        let record = ProfileStore.shared.record(config: config, reps: playerReps, rivalReps: rivalName == nil ? nil : botReps,
                                                won: won, avgForm: noseMode ? 80 : avg, perfect: perfect,
                                                seconds: elapsed, stars: stars)
        result = BattleResult(outcome: outcome, playerReps: playerReps, rivalReps: rivalName == nil ? nil : botReps,
                              rivalName: rivalName, detail: detail, avgForm: avg, perfect: perfect,
                              stars: stars, record: record)

        announcer.bigMoment()
        switch outcome {
        case .win: announcer.say(config.kind == .boss ? "Boss defeated! Victory!" : "Victory!", interrupt: true)
        case .loss: announcer.say("Defeated. \(rivalName ?? "They") got you this time.", interrupt: true)
        case .draw: announcer.say("It's a draw!", interrupt: true)
        case .done: announcer.say("Nice work. \(playerReps) push-ups.", interrupt: true)
        }
        if record.newLevel > record.oldLevel {
            announcer.say("Level up! You're level \(record.newLevel).")
        }
    }
}
