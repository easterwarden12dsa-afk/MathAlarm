import SwiftUI

struct DuelSetupView: View {
    @EnvironmentObject var store: ProfileStore
    let startBattle: (BattleConfig) -> Void

    @State private var rivalIndex = 1
    @State private var duration: Double = 60

    private var rivals: [Opponent] {
        QuickRivals.presets + (store.profile.bestPace > 0 ? [QuickRivals.shadow(bestPace: store.profile.bestPace)] : [])
    }

    var body: some View {
        let list = rivals
        let rival = list[min(rivalIndex, list.count - 1)]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Versus card
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("YOU").font(.caption.weight(.heavy)).foregroundStyle(Theme.you)
                                Text("Level \(store.level)").font(.headline)
                            }
                            Spacer()
                            Text("VS").font(.system(size: 30, weight: .black, design: .rounded)).foregroundStyle(Theme.accent)
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text(rival.title.uppercased()).font(.caption.weight(.heavy)).foregroundStyle(rival.color)
                                Text(rival.name).font(.headline).lineLimit(1)
                            }
                        }
                        HStack(spacing: 0) {
                            TimelineView(.animation) { tl in
                                PushupFigure(depth: PushupFigure.demoDepth(at: tl.date.timeIntervalSinceReferenceDate + 0.4, perMinute: 24),
                                             color: Theme.you, facingRight: true)
                            }
                            DemoRival(opponent: rival)
                        }
                        .frame(height: 100)
                        Text("“\(rival.taunt)”").font(.subheadline.italic()).foregroundStyle(.secondary)
                    }
                    .card(padding: 16)

                    Text("Rival").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, o in
                            Button {
                                rivalIndex = i
                            } label: {
                                VStack(spacing: 4) {
                                    Avatar(opponent: o, size: 36)
                                    Text(o.title).font(.caption.weight(.bold)).lineLimit(1)
                                    Text("\(o.perMinute)/min").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(i == rivalIndex ? o.color.opacity(0.22) : Theme.card, in: RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(i == rivalIndex ? o.color : Theme.cardStroke, lineWidth: i == rivalIndex ? 2 : 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Time limit").font(.headline)
                    Picker("Time limit", selection: $duration) {
                        Text("30 s").tag(30.0)
                        Text("1 min").tag(60.0)
                        Text("90 s").tag(90.0)
                        Text("2 min").tag(120.0)
                    }
                    .pickerStyle(.segmented)

                    Text("\(rival.name) will do about \(rival.targetReps(duration: duration)) push-ups. Do more to win.")
                        .font(.subheadline).foregroundStyle(.secondary)

                    Button("START 1v1") {
                        startBattle(BattleConfig(mode: .quick(rival, duration: duration)))
                    }
                    .buttonStyle(BigButtonStyle())
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("1v1")
        }
    }
}

struct TrainView: View {
    let startBattle: (BattleConfig) -> Void
    @AppStorage(SettingsKey.countingMode) private var countingMode = "camera"
    @AppStorage(SettingsKey.voice) private var voice = true
    @AppStorage(SettingsKey.sfx) private var sfx = true
    @AppStorage(SettingsKey.strict) private var strict = false
    @AppStorage(SettingsKey.frontCamera) private var front = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Free training").font(.title2.weight(.black))
                        Text("No timer and no rival. The coach counts your reps, grades every one and tells you what to fix.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button("START TRAINING") { startBattle(BattleConfig(mode: .training)) }
                            .buttonStyle(BigButtonStyle())
                    }
                    .padding(.vertical, 6)
                }

                Section("Counting") {
                    Picker("Count with", selection: $countingMode) {
                        Text("Camera").tag("camera")
                        Text("Nose tap").tag("nose")
                    }
                    .pickerStyle(.segmented)
                    if countingMode == "camera" {
                        Toggle("Use front camera", isOn: $front)
                        Toggle("Strict form (bad reps don't count)", isOn: $strict)
                    } else {
                        Text("Lay the phone flat under your chest and touch the screen with your nose at the bottom of each push-up. Form isn't checked in this mode.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section("Coach") {
                    Toggle("Voice coach (counts and form tips)", isOn: $voice)
                    Toggle("Sound effects", isOn: $sfx)
                }

                Section("Camera setup") {
                    Tip(icon: "iphone.landscape", text: "Stand the phone up on the floor, sideways (landscape), 1.5–2 m away, at your side.")
                    Tip(icon: "figure.strengthtraining.traditional", text: "Your whole body should be in the picture, head to feet. A side view lets the coach check your hips.")
                    Tip(icon: "lightbulb.fill", text: "Good light and plain clothes against the background help the tracking.")
                    Tip(icon: "checkmark.seal.fill", text: "A rep counts when your elbows bend to about 90° and you push back up to straight arms. Half reps get a “Go lower!”.")
                }

                Section("How form is scored") {
                    Tip(icon: "star.fill", text: "Perfect (90+): deep, controlled, straight body. Good (70+). Sloppy: sagging or piked hips, too shallow or too fast.")
                    Tip(icon: "bolt.fill", text: "In boss fights, Perfect reps are critical hits (1.25 damage); sloppy reps only do 0.6.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Train")
        }
    }
}

private struct Tip: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 24)
            Text(text).font(.subheadline)
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var confirmReset = false

    var body: some View {
        let p = store.profile
        let cleared = Campaign.allStages.filter { (p.stars[$0.id] ?? 0) > 0 }.count
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LevelHeader()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                        StatTile(value: "\(p.totalReps)", label: "Push-ups all time", color: Theme.accent)
                        StatTile(value: "\(p.wins)–\(p.losses)", label: "Wins–losses")
                        StatTile(value: "\(p.bestPace)", label: "Best pace (per min)", color: Theme.you)
                        StatTile(value: "\(p.bestSet)", label: "Most in one go")
                        StatTile(value: "\(p.perfectReps)", label: "Perfect reps", color: Theme.gold)
                        StatTile(value: "\(cleared)/\(Campaign.allStages.count)", label: "Stages cleared")
                        StatTile(value: "\(p.bossesBeaten)", label: "Bosses beaten", color: Theme.rival)
                        StatTile(value: "\(p.streak)", label: "Day streak")
                    }

                    Text("History").font(.title3.weight(.heavy)).padding(.top, 4)
                    if p.history.isEmpty {
                        Text("Your battles and training sessions will show up here.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(p.history.prefix(40)) { s in
                                HistoryRow(session: s)
                                Divider().opacity(0.3)
                            }
                        }
                        .card(padding: 12)
                    }

                    Button("Reset all progress", role: .destructive) { confirmReset = true }
                        .font(.footnote)
                        .padding(.top, 8)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Profile")
            .confirmationDialog("Reset all progress? Your level, stars and history will be erased.",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset everything", role: .destructive) { store.reset() }
            }
        }
    }
}

private struct HistoryRow: View {
    let session: SessionRecord
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(session.won == true ? Theme.you : (session.won == false ? Theme.rival : Color.gray))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(session.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(session.rivalReps.map { "\(session.reps)–\($0)" } ?? "\(session.reps) reps")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                Text("+\(session.xp) XP").font(.caption.monospacedDigit()).foregroundStyle(Theme.accent)
            }
        }
        .padding(.vertical, 8)
    }
}
