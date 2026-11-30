import SwiftUI

@main
struct PushupArenaApp: App {
    @StateObject private var store = ProfileStore.shared

    init() {
        SettingsKey.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// UserDefaults keys shared by @AppStorage views and non-view code.
enum SettingsKey {
    static let countingMode = "countingMode"     // "camera" or "nose"
    static let voice = "voiceCoach"
    static let sfx = "soundEffects"
    static let strict = "strictForm"
    static let frontCamera = "frontCamera"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            countingMode: "camera",
            voice: true,
            sfx: true,
            strict: false,
            frontCamera: true,
        ])
    }

    static var noseMode: Bool {
        UserDefaults.standard.string(forKey: countingMode) == "nose"
    }
}
