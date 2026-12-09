import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var recorder: NightRecorder
    @EnvironmentObject private var player: ClipPlayer
    @AppStorage("sonniher.onboarded") private var onboarded = true
    @State private var storageBytes: Int64 = 0
    @State private var confirmDeleteAll = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Sensitivity", selection: $settingsStore.settings.sensitivity) {
                        ForEach(Sensitivity.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("sensitivity-picker")
                } header: {
                    Text("Detection sensitivity")
                } footer: {
                    Text(settingsStore.settings.sensitivity.explanation)
                }

                Section {
                    ForEach(SoundCategory.allCases) { category in
                        Toggle(isOn: clipBinding(for: category)) {
                            Label {
                                Text(category.title)
                            } icon: {
                                Image(systemName: category.systemImage).foregroundStyle(category.color)
                            }
                        }
                        .accessibilityIdentifier("clips-\(category.rawValue)")
                    }
                    Stepper(value: $settingsStore.settings.maxClipSeconds, in: 10...120, step: 5) {
                        LabeledContent("Longest clip", value: Format.shortDuration(TimeInterval(settingsStore.settings.maxClipSeconds)))
                    }
                } header: {
                    Text("Save clips for")
                } footer: {
                    Text("Sounds with clips turned off are still counted and shown, just without audio. Long snoring episodes keep being counted after the clip ends.")
                }

                Section {
                    Picker("Start detecting", selection: $settingsStore.settings.startDelayMinutes) {
                        ForEach(TonightView.delayOptions, id: \.self) { minutes in
                            StartDelayLabel.text(minutes).tag(minutes)
                        }
                    }
                    Picker("Stop automatically", selection: $settingsStore.settings.autoStopHours) {
                        Text("Never").tag(0)
                        ForEach([6, 7, 8, 9, 10, 12], id: \.self) { hours in
                            Text("After \(hours) h").tag(hours)
                        }
                    }
                    Toggle("Keep screen on", isOn: $settingsStore.settings.keepScreenOn)
                        .accessibilityIdentifier("keep-screen-on")
                } header: {
                    Text("Night")
                } footer: {
                    Text("A start delay skips the time you're still awake, reading or talking. Settings apply from the next night.")
                }

                Section {
                    LabeledContent("Space used", value: ByteCountFormatter.string(fromByteCount: storageBytes, countStyle: .file))
                    Picker("Delete clips older than", selection: $settingsStore.settings.autoDeleteDays) {
                        Text("Never").tag(0)
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                    }
                    Button("Delete all nights", role: .destructive) {
                        confirmDeleteAll = true
                    }
                    .accessibilityIdentifier("delete-all")
                    .disabled(store.sessions.allSatisfy(\.isActive))
                } header: {
                    Text("Storage")
                } footer: {
                    Text("Favorite clips are never deleted automatically. Counts and charts stay when clips are removed.")
                }

                Section("Export") {
                    ShareLink(
                        item: EventsCSV(sessions: store.sessions, fileName: "sonniher-all-events.csv"),
                        preview: SharePreview("Sonniher events", image: Image(systemName: "tablecells"))
                    ) {
                        Label("Export all events (CSV)", systemImage: "square.and.arrow.up")
                    }
                    .disabled(store.sessions.isEmpty)
                }

                Section {
                    Button("Show welcome tips again") {
                        onboarded = false
                    }
                    .accessibilityIdentifier("show-onboarding")
                    LabeledContent("Version", value: Self.versionString)
                } header: {
                    Text("About")
                } footer: {
                    Text("Sonniher recognizes sounds on your iPhone with Apple's built-in sound analysis. Recordings never leave your phone unless you share them. Sonniher is not a medical device and can't diagnose sleep apnea or other conditions. If you're worried about your snoring or breathing at night, talk to a doctor.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Settings")
            .onAppear { refreshStorage() }
            .onChange(of: settingsStore.settings.autoDeleteDays) { _, days in
                store.applyAutoDelete(olderThanDays: days)
                refreshStorage()
            }
            .onChange(of: store.sessions.count) { _, _ in
                refreshStorage()
            }
            .confirmationDialog("Delete all nights and recordings?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) {
                    player.stop()
                    store.deleteAll(except: recorder.session?.id)
                    refreshStorage()
                }
            } message: {
                Text("This can't be undone.")
            }
        }
    }

    private func clipBinding(for category: SoundCategory) -> Binding<Bool> {
        Binding(
            get: { settingsStore.settings.keepsClips(for: category) },
            set: { keep in
                var categories = Set(settingsStore.settings.clipCategories)
                if keep { categories.insert(category.rawValue) } else { categories.remove(category.rawValue) }
                settingsStore.settings.clipCategories = SoundCategory.allCases.map(\.rawValue).filter { categories.contains($0) }
            }
        )
    }

    private func refreshStorage() {
        storageBytes = store.storageBytes()
    }

    static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
