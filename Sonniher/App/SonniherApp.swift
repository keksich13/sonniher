import SwiftUI

@main
struct SonniherApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var store: SessionStore
    @StateObject private var recorder: NightRecorder
    @StateObject private var player = ClipPlayer()

    init() {
        let settings = SettingsStore()
        #if DEBUG
        let store = DemoData.isEnabled ? DemoData.makeStore() : SessionStore()
        if DemoData.isEnabled { UserDefaults.standard.set(true, forKey: "sonniher.onboarded") }
        #else
        let store = SessionStore()
        #endif
        _settings = StateObject(wrappedValue: settings)
        _store = StateObject(wrappedValue: store)
        _recorder = StateObject(wrappedValue: NightRecorder(store: store, settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(recorder)
                .environmentObject(recorder.meter)
                .environmentObject(player)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
