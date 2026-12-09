import SwiftUI

@main
struct SonniherApp: App {
    @StateObject private var settings: SettingsStore
    @StateObject private var store: SessionStore
    @StateObject private var recorder: NightRecorder
    @StateObject private var player = ClipPlayer()

    init() {
        #if DEBUG
        DemoData.prepareDefaults()
        let settings = SettingsStore()
        let store = DemoData.isEnabled ? DemoData.makeStore() : SessionStore()
        #else
        let settings = SettingsStore()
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
