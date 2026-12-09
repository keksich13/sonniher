import SwiftUI

struct RootView: View {
    @EnvironmentObject private var recorder: NightRecorder
    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @AppStorage("sonniher.onboarded") private var onboarded = false
    @State private var tab = Tab.tonight
    @State private var report: ReportItem?

    enum Tab: Hashable {
        case tonight, nights, trends, settings
    }

    struct ReportItem: Identifiable {
        let id: UUID
    }

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                TonightView()
                    .tabItem { Label("Tonight", systemImage: "moon.stars.fill") }
                    .tag(Tab.tonight)
                HistoryView()
                    .tabItem { Label("Nights", systemImage: "list.bullet.rectangle.fill") }
                    .tag(Tab.nights)
                TrendsView()
                    .tabItem { Label("Trends", systemImage: "chart.xyaxis.line") }
                    .tag(Tab.trends)
                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                    .tag(Tab.settings)
            }
            .fullScreenCover(isPresented: Binding(get: { recorder.isRecording }, set: { _ in })) {
                RecordingView()
            }
            .onChange(of: recorder.finishedSessionID) { _, id in
                guard let id else { return }
                // Let the recording screen finish sliding away before the report slides up.
                Task {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    recorder.finishedSessionID = nil
                    report = ReportItem(id: id)
                }
            }
            .sheet(item: $report) { item in
                NavigationStack {
                    NightDetailView(sessionID: item.id)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { report = nil }
                            }
                        }
                }
            }
        }
        .sheet(isPresented: Binding(get: { !onboarded }, set: { if !$0 { onboarded = true } })) {
            OnboardingView { onboarded = true }
                .interactiveDismissDisabled()
        }
        .task {
            store.applyAutoDelete(olderThanDays: settingsStore.settings.autoDeleteDays)
            #if DEBUG
            if DemoData.showsRecording { recorder.showDemoRecording() }
            #endif
        }
    }

}
