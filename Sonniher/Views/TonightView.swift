import SwiftUI
import UIKit

struct TonightView: View {
    @EnvironmentObject private var recorder: NightRecorder
    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var player: ClipPlayer

    @State private var factors: Set<String> = []
    @State private var startDelay = 0
    @State private var starting = false
    @State private var errorMessage: String?
    @State private var showPermissionAlert = false

    static let delayOptions = [0, 10, 20, 30, 45, 60]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    startCard
                    factorsCard
                    if let last = store.sessions.first(where: { !$0.isActive }) {
                        lastNightCard(last)
                    }
                    tipsCard
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle(greeting)
            .navigationDestination(for: UUID.self) { id in
                NightDetailView(sessionID: id)
            }
            .onAppear {
                startDelay = settingsStore.settings.startDelayMinutes
            }
            .alert("Microphone access needed", isPresented: $showPermissionAlert) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Sonniher needs the microphone to hear snoring and sleep talking. Audio stays on your iPhone.")
            }
            .alert("Couldn't start", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return String(localized: "Good morning")
        case 12..<18: return String(localized: "Good afternoon")
        default: return String(localized: "Good night")
        }
    }

    private var startCard: some View {
        VStack(spacing: 18) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.moon)
                .padding(.top, 8)
            Text("Ready for bed?")
                .font(.title2.weight(.semibold))
            Text("Plug in your phone, put it near your pillow and tap start. Sonniher saves a clip whenever it hears snoring, talking or other sounds.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack {
                Label("Start detecting", systemImage: "timer")
                    .font(.subheadline)
                Spacer()
                Picker("Start detecting", selection: $startDelay) {
                    ForEach(Self.delayOptions, id: \.self) { minutes in
                        StartDelayLabel.text(minutes).tag(minutes)
                    }
                }
                .pickerStyle(.menu)
            }
            .padding(.horizontal, 4)

            Button(action: start) {
                HStack {
                    if starting {
                        ProgressView()
                    } else {
                        Image(systemName: "play.fill")
                    }
                    Text("Start tracking")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .disabled(starting)
            .accessibilityIdentifier("start-button")
        }
        .card()
    }

    private var factorsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Anything different tonight?")
                .font(.headline)
            Text("Tag factors and remedies to see in Trends how they change your snoring.")
                .font(.caption)
                .foregroundStyle(.secondary)
            FactorPicker(selection: $factors)
        }
        .card()
    }

    private func lastNightCard(_ night: SleepSession) -> some View {
        NavigationLink(value: night.id) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Last night")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                HStack {
                    NightSummaryRow(session: night)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                }
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("For the best results")
                .font(.headline)
            tip("bolt.fill", "Keep the phone charging. A night uses roughly 10 to 20 percent of the battery.")
            tip("iphone", "Place it within an arm's length of your head, bottom edge (microphone) facing you.")
            tip("speaker.slash.fill", "Turn off white noise or move it away from the phone.")
            tip("moon.fill", "Turn on a Sleep Focus so notifications don't interrupt listening.")
        }
        .card()
    }

    private func tip(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .frame(width: 20)
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func start() {
        guard !starting else { return }
        starting = true
        player.stop()
        settingsStore.settings.startDelayMinutes = startDelay
        let chosenFactors = factors.sorted()
        Task {
            defer { starting = false }
            do {
                try await recorder.start(factors: chosenFactors, startDelayMinutes: startDelay)
                factors = []
            } catch NightRecorder.RecorderError.permissionDenied {
                showPermissionAlert = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// "Right away" or "After 20 min", used by the start-delay pickers.
enum StartDelayLabel {
    static func text(_ minutes: Int) -> Text {
        minutes == 0 ? Text("Right away") : Text("After \(minutes) min")
    }
}
