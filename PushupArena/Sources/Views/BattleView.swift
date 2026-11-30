import SwiftUI
import UIKit

struct BattleView: View {
    @StateObject private var vm: BattleViewModel
    let onNext: (BattleConfig) -> Void
    let onClose: () -> Void

    init(config: BattleConfig, onNext: @escaping (BattleConfig) -> Void, onClose: @escaping () -> Void) {
        _vm = StateObject(wrappedValue: BattleViewModel(config: config))
        self.onNext = onNext
        self.onClose = onClose
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if vm.noseMode {
                NosePad(vm: vm)
            } else {
                CameraLayer(vm: vm, camera: vm.camera)
            }

            HUD(vm: vm, onClose: onClose)

            switch vm.phase {
            case .setup:
                SetupCard(vm: vm)
            case .countdown(let n):
                Text("\(n)")
                    .font(.system(size: 170, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 12)
                    .id(n)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
                    .allowsHitTesting(false)
            case .fighting:
                EmptyView()
            case .finished:
                if let r = vm.result {
                    ResultOverlay(vm: vm, result: r, onNext: onNext, onClose: onClose)
                }
            }
        }
        .animation(.spring(duration: 0.3), value: vm.phase)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { vm.appear() }
        .onDisappear { vm.disappear() }
    }
}

// MARK: - Camera / nose-tap backgrounds

private struct CameraLayer: View {
    @ObservedObject var vm: BattleViewModel
    @ObservedObject var camera: CameraManager

    var body: some View {
        ZStack {
            CameraPreview(camera: camera).ignoresSafeArea()
            SkeletonOverlay(stream: vm.poseStream).ignoresSafeArea()

            switch camera.status {
            case .denied:
                CameraProblem(text: "Push-Up Arena needs the camera to see your push-ups. Allow it in Settings, or count with nose taps instead.",
                              showSettings: true, vm: vm)
            case .failed(let msg):
                CameraProblem(text: msg, showSettings: false, vm: vm)
            default:
                EmptyView()
            }
        }
    }
}

private struct CameraProblem: View {
    let text: String
    let showSettings: Bool
    let vm: BattleViewModel

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "video.slash.fill").font(.system(size: 40)).foregroundStyle(Theme.accent)
            Text(text).multilineTextAlignment(.center)
            if showSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent)
            }
            Button("Use nose tap") { vm.useNoseMode() }.buttonStyle(.bordered)
        }
        .padding(24)
        .frame(maxWidth: 380)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .padding()
    }
}

private struct NosePad: View {
    @ObservedObject var vm: BattleViewModel

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bg, Color(red: 0.12, green: 0.05, blue: 0.05)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                PushupFigure(depth: vm.playerDepth, color: Theme.you, facingRight: true)
                    .frame(width: 240, height: 120)
                Image(systemName: "hand.tap.fill").font(.system(size: 44)).foregroundStyle(Theme.you.opacity(0.7))
                Text("TOUCH WITH YOUR NOSE").font(.headline.weight(.heavy)).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { vm.noseTap() }
    }
}

// MARK: - HUD

private struct HUD: View {
    @ObservedObject var vm: BattleViewModel
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                RoundIcon(system: "xmark", action: onClose)
                Spacer()
                if !vm.noseMode {
                    RoundIcon(system: "camera.rotate") { vm.camera.switchCamera() }
                }
            }
            Scoreboard(vm: vm)
            if vm.phase == .fighting || vm.phase == .finished {
                if vm.isHPBattle { HPBars(vm: vm) } else if vm.opponent != nil { TugBar(vm: vm) }
            }
            if vm.lostTracking {
                Label("I can't see you. Get your whole body in the picture.", systemImage: "eye.slash.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.orange.opacity(0.9), in: Capsule())
                    .foregroundStyle(.black)
            }
            Spacer(minLength: 0)
            ZStack {
                if let f = vm.flash {
                    Text(f.text)
                        .font(.system(size: 44, weight: .black, design: .rounded))
                        .foregroundStyle(f.color)
                        .shadow(color: .black.opacity(0.7), radius: 8)
                        .id(f.id)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.25), value: vm.flash)
            Spacer(minLength: 0)
            if let cue = vm.cue, vm.phase == .fighting {
                Text(cue)
                    .font(.headline)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            if vm.phase == .fighting || vm.phase == .countdown(1) || vm.phase == .countdown(2) || vm.phase == .countdown(3) {
                HStack(alignment: .bottom) {
                    if !vm.noseMode { DepthGauge(depth: vm.playerDepth) }
                    Spacer()
                    if let o = vm.opponent { RivalCard(opponent: o, reps: vm.botReps, depth: vm.botDepth, enraged: vm.enraged) }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct RoundIcon: View {
    let system: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 17, weight: .bold))
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .foregroundStyle(.white)
    }
}

private struct Scoreboard: View {
    @ObservedObject var vm: BattleViewModel

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            ScoreColumn(label: "YOU", value: vm.playerReps, color: Theme.you, alignment: .leading)
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text(timeText)
                    .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(isCritical ? Theme.rival : .white)
                Text(vm.config.duration == nil ? "TRAINING" : "LEFT")
                    .font(.caption2.weight(.heavy)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let o = vm.opponent {
                ScoreColumn(label: o.name.uppercased(), value: vm.botReps, color: Theme.rival, alignment: .trailing)
            } else if vm.phase == .fighting {
                Button("Finish") { vm.finishTraining() }
                    .font(.headline.weight(.heavy))
                    .buttonStyle(.borderedProminent)
            } else {
                Color.clear.frame(width: 80, height: 1)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: 560)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var timeText: String {
        let t: Double
        if let left = vm.timeLeft {
            t = vm.phase == .setup || vm.phase == .countdown(1) || vm.phase == .countdown(2) || vm.phase == .countdown(3)
                ? (vm.config.duration ?? 0) : left
        } else {
            t = vm.elapsed
        }
        let s = Int(t.rounded(vm.config.duration == nil ? .down : .up))
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    private var isCritical: Bool {
        guard let left = vm.timeLeft, vm.phase == .fighting else { return false }
        return left <= 10
    }
}

private struct ScoreColumn: View {
    let label: String
    let value: Int
    let color: Color
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: -4) {
            Text(label).font(.caption.weight(.heavy)).foregroundStyle(color).lineLimit(1)
            Text("\(value)")
                .font(.system(size: 52, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
        }
        .frame(minWidth: 90, alignment: alignment == .leading ? .leading : .trailing)
    }
}

private struct TugBar: View {
    @ObservedObject var vm: BattleViewModel
    var body: some View {
        let diff = Double(vm.playerReps - vm.botReps)
        let split = 0.5 + max(-0.45, min(0.45, diff / 12))
        GeometryReader { geo in
            HStack(spacing: 0) {
                Rectangle().fill(Theme.you).frame(width: geo.size.width * split)
                Rectangle().fill(Theme.rival)
            }
            .clipShape(Capsule())
            .overlay(Rectangle().fill(.white).frame(width: 2).position(x: geo.size.width / 2, y: geo.size.height / 2))
            .animation(.spring(duration: 0.4), value: split)
        }
        .frame(height: 10)
        .frame(maxWidth: 560)
    }
}

private struct HPBars: View {
    @ObservedObject var vm: BattleViewModel
    var body: some View {
        VStack(spacing: 6) {
            HPRow(label: "YOU", value: vm.playerHP, color: Theme.you, tag: nil)
            HPRow(label: (vm.opponent?.name ?? "BOSS").uppercased(), value: vm.bossHP, color: Theme.rival,
                  tag: vm.enraged ? "ENRAGED" : nil)
        }
        .padding(10)
        .frame(maxWidth: 560)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct HPRow: View {
    let label: String
    let value: Double
    let color: Color
    let tag: String?
    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.caption2.weight(.heavy)).frame(width: 96, alignment: .leading).lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(color.gradient).frame(width: max(0, geo.size.width * value))
                        .animation(.spring(duration: 0.35), value: value)
                }
            }
            .frame(height: 12)
            if let tag {
                Text(tag).font(.caption2.weight(.black)).foregroundStyle(Theme.gold)
            } else {
                Text("\(Int((value * 100).rounded()))%").font(.caption2.weight(.bold).monospacedDigit()).frame(width: 36, alignment: .trailing)
            }
        }
    }
}

private struct DepthGauge: View {
    let depth: Double
    var body: some View {
        let line = BattleViewModel.depthLine
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .top) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule().fill(depth >= line ? Theme.you : .white.opacity(0.8))
                        .frame(height: max(10, geo.size.height * depth))
                    Rectangle().fill(Theme.gold).frame(height: 3).offset(y: geo.size.height * line)
                }
            }
            .frame(width: 22, height: 140)
            Text("DEPTH").font(.system(size: 9, weight: .heavy)).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct RivalCard: View {
    let opponent: Opponent
    let reps: Int
    let depth: Double
    let enraged: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PushupFigure(depth: depth, color: enraged ? Theme.rival : opponent.color)
                .frame(width: 160, height: 76)
            HStack(spacing: 8) {
                Avatar(opponent: opponent, size: 26)
                Text(opponent.name).font(.caption.weight(.bold)).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(reps)").font(.headline.weight(.black).monospacedDigit()).foregroundStyle(Theme.rival)
            }
        }
        .padding(10)
        .frame(width: 180)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Setup and results

private struct SetupCard: View {
    @ObservedObject var vm: BattleViewModel
    @Environment(\.verticalSizeClass) private var vClass

    var body: some View {
        VStack {
            Spacer()
            HStack {
                VStack(alignment: .leading, spacing: 10) {
                    Text(vm.config.title).font(.title2.weight(.black)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(vm.config.rules).font(.subheadline).foregroundStyle(.secondary).lineLimit(vClass == .compact ? 2 : 4)
                    if vm.noseMode {
                        Text("Lay the phone flat under your chest. Get into a plank, tap Start, then touch the screen with your nose at the bottom of every push-up.")
                            .font(.footnote)
                    } else {
                        CheckRow(ok: vm.visible, text: "I can see you")
                        CheckRow(ok: vm.visible && vm.armsStraight && vm.plankOK != false, text: "Plank position, arms straight")
                        ProgressView(value: vm.readiness).tint(Theme.you)
                        if vClass != .compact {
                            Text("Phone on the floor 1.5–2 m away, at your side. Head to feet in the picture. Hold the plank and the fight starts by itself.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Button(vm.noseMode ? "START" : "START NOW") { vm.beginCountdown() }
                        .buttonStyle(BigButtonStyle())
                }
                .frame(maxWidth: 420)
                .padding(16)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                if vClass == .compact { Spacer() }
            }
        }
        .padding(14)
    }
}

private struct CheckRow: View {
    let ok: Bool
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? Theme.you : .secondary)
            Text(text).font(.subheadline.weight(.semibold))
        }
    }
}

private struct ResultOverlay: View {
    @ObservedObject var vm: BattleViewModel
    let result: BattleResult
    let onNext: (BattleConfig) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Text(headline)
                        .font(.system(size: 46, weight: .black, design: .rounded))
                        .foregroundStyle(color)
                    if result.outcome == .win { StarRow(stars: result.stars, size: 30) }
                    Text(result.detail).font(.headline).multilineTextAlignment(.center)

                    HStack(spacing: 10) {
                        StatTile(value: "\(result.playerReps)", label: "Your push-ups", color: Theme.you)
                        if let rr = result.rivalReps {
                            StatTile(value: "\(rr)", label: result.rivalName ?? "Rival", color: Theme.rival)
                        }
                    }
                    HStack(spacing: 10) {
                        StatTile(value: vm.noseMode ? "n/a" : "\(result.avgForm)%", label: "Avg form")
                        StatTile(value: "\(result.perfect)", label: "Perfect reps", color: Theme.gold)
                        StatTile(value: "+\(result.record.xpGained)", label: result.record.firstClear ? "XP (first clear ×2)" : "XP", color: Theme.accent)
                    }
                    if result.record.newLevel > result.record.oldLevel {
                        Text("LEVEL UP! Level \(result.record.newLevel), \(Leveling.rank(for: result.record.newLevel))")
                            .font(.title3.weight(.black))
                            .foregroundStyle(Theme.gold)
                    }
                    if result.record.newBestPace {
                        Label("New best pace!", systemImage: "flame.fill").foregroundStyle(Theme.accent).font(.headline)
                    }

                    if let next = nextStage {
                        Button("NEXT: \(next.opponent.name.uppercased())") { onNext(BattleConfig(mode: .campaign(next))) }
                            .buttonStyle(BigButtonStyle())
                    }
                    HStack(spacing: 10) {
                        Button(vm.opponent == nil ? "AGAIN" : "REMATCH") { vm.restart() }
                            .buttonStyle(BigButtonStyle(color: nextStage == nil ? Theme.accent : .white))
                        Button("DONE", action: onClose)
                            .buttonStyle(BigButtonStyle(color: .white.opacity(0.85)))
                    }
                }
                .padding(22)
                .frame(maxWidth: 480)
                .background(Theme.bg.opacity(0.96), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(16)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var nextStage: CampaignStage? {
        guard result.outcome == .win, let stage = vm.config.stage else { return nil }
        return Campaign.stage(after: stage)
    }

    private var headline: String {
        switch result.outcome {
        case .win: return vm.config.kind == .boss ? "BOSS DOWN!" : "VICTORY!"
        case .loss: return "DEFEATED"
        case .draw: return "DRAW"
        case .done: return "SET DONE"
        }
    }

    private var color: Color {
        switch result.outcome {
        case .win: return Theme.gold
        case .loss: return Theme.rival
        case .draw: return .white
        case .done: return Theme.you
        }
    }
}
