import SwiftUI

struct RootView: View {
    @State private var battle: BattleConfig?
    @State private var queued: BattleConfig?

    var body: some View {
        TabView {
            CampaignView(startBattle: start)
                .tabItem { Label("Campaign", systemImage: "map.fill") }
            DuelSetupView(startBattle: start)
                .tabItem { Label("1v1", systemImage: "figure.boxing") }
            TrainView(startBattle: start)
                .tabItem { Label("Train", systemImage: "figure.strengthtraining.traditional") }
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle.fill") }
        }
        .fullScreenCover(item: $battle, onDismiss: {
            if let next = queued {
                queued = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { battle = next }
            }
        }) { config in
            BattleView(config: config,
                       onNext: { next in queued = next; battle = nil },
                       onClose: { battle = nil })
        }
    }

    private func start(_ config: BattleConfig) { battle = config }
}

struct CampaignView: View {
    @EnvironmentObject var store: ProfileStore
    let startBattle: (BattleConfig) -> Void
    @State private var selected: CampaignStage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    LevelHeader()
                    ForEach(Campaign.zones) { zone in
                        ZoneCard(zone: zone, selected: $selected)
                    }
                    Text("Beat every duel to reach the mini-boss, then the boss. Clearing a boss opens the next zone.")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Campaign")
            .sheet(item: $selected) { stage in
                StageSheet(stage: stage) {
                    selected = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        startBattle(BattleConfig(mode: .campaign(stage)))
                    }
                }
                .presentationDetents([.large])
            }
        }
    }
}

struct ZoneCard: View {
    @EnvironmentObject var store: ProfileStore
    let zone: Zone
    @Binding var selected: CampaignStage?

    var body: some View {
        let stars = store.profile.stars
        let unlocked = Campaign.isUnlocked(zone.stages[0], stars: stars)
        let earned = zone.stages.reduce(0) { $0 + (stars[$1.id] ?? 0) }

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Zone \(zone.id + 1)").font(.caption.weight(.bold)).foregroundStyle(zone.color)
                    Text(zone.name).font(.title2.weight(.black))
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: unlocked ? "star.fill" : "lock.fill")
                    Text(unlocked ? "\(earned)/15" : "Locked")
                }
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(unlocked ? Theme.gold : .secondary)
            }
            Text(zone.blurb).font(.subheadline).foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 0) {
                ForEach(zone.stages) { stage in
                    StageNode(stage: stage,
                              unlocked: Campaign.isUnlocked(stage, stars: stars),
                              stars: stars[stage.id] ?? 0) {
                        selected = stage
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .background(alignment: .top) {
                Rectangle().fill(zone.color.opacity(0.35)).frame(height: 3).padding(.horizontal, 30).padding(.top, 26)
            }
        }
        .card(padding: 16)
        .opacity(unlocked ? 1 : 0.55)
    }
}

struct StageNode: View {
    let stage: CampaignStage
    let unlocked: Bool
    let stars: Int
    let action: () -> Void

    var body: some View {
        let o = stage.opponent
        let size: CGFloat = o.kind == .boss ? 56 : (o.kind == .miniBoss ? 50 : 44)
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    if unlocked {
                        Avatar(opponent: o, size: size)
                    } else {
                        Circle().fill(Color.white.opacity(0.08)).frame(width: size, height: size)
                        Image(systemName: "lock.fill").foregroundStyle(.secondary)
                    }
                }
                .frame(height: 56)
                Text(o.kind == .duel ? o.name.components(separatedBy: " ").first ?? o.name : o.kind.label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(o.kind == .duel ? Color.primary : Theme.gold)
                    .lineLimit(1).minimumScaleFactor(0.7)
                StarRow(stars: stars, size: 9)
            }
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
    }
}

struct StageSheet: View {
    @EnvironmentObject var store: ProfileStore
    let stage: CampaignStage
    let fight: () -> Void

    var body: some View {
        let o = stage.opponent
        let config = BattleConfig(mode: .campaign(stage))
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Avatar(opponent: o, size: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(o.kind.label.uppercased() + " · ZONE \(stage.zone + 1)")
                            .font(.caption.weight(.heavy)).foregroundStyle(o.kind == .duel ? o.color : Theme.gold)
                        Text(o.name).font(.largeTitle.weight(.black)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(o.title).font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                DemoRival(opponent: o)
                    .frame(height: 130)
                    .frame(maxWidth: .infinity)
                    .background(o.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))

                Text("“\(o.taunt)”").font(.title3.italic()).foregroundStyle(.primary.opacity(0.9))

                HStack(spacing: 10) {
                    StatTile(value: "\(Int(stage.duration)) s", label: "Time limit")
                    StatTile(value: "≈\(o.targetReps(duration: stage.duration))", label: "Their push-ups", color: o.color)
                    VStack(alignment: .leading, spacing: 6) {
                        StarRow(stars: store.stars(for: stage), size: 16)
                        Text("Best").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .card(padding: 12)
                }

                Text(config.rules).font(.body)
                VStack(alignment: .leading, spacing: 4) {
                    Label("1 star: win", systemImage: "star.fill")
                    Label(o.kind == .duel ? "2 stars: win by 3 or more" : "2 stars: win with half your HP left", systemImage: "star.fill")
                    Label("3 stars: average form 85 % or better", systemImage: "star.fill")
                }
                .font(.footnote).foregroundStyle(.secondary)

                Button("FIGHT", action: fight).buttonStyle(BigButtonStyle())
            }
            .padding(20)
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}
