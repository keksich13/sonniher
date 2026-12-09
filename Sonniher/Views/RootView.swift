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
            .fullScreenCover(isPresented: Binding(get: { recorder.isRecording }, set: { _ in }), onDismiss: showReport) {
                RecordingView()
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

    private func showReport() {
        guard let id = recorder.finishedSessionID else { return }
        recorder.finishedSessionID = nil
        report = ReportItem(id: id)
    }
}
