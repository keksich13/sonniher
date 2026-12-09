import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var player: ClipPlayer

    struct MonthSection: Identifiable {
        let id: Date
        let title: String
        let nights: [SleepSession]
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.sessions.isEmpty {
                    ContentUnavailableView(
                        "No nights yet",
                        systemImage: "moon.zzz",
                        description: Text("Start tracking tonight. Your nights and their sounds will show up here.")
                    )
                } else {
                    List {
                        ForEach(sections) { section in
                            Section(section.title) {
                                ForEach(section.nights) { night in
                                    NavigationLink(value: night.id) {
                                        NightSummaryRow(session: night)
                                    }
                                    .accessibilityIdentifier("night-row")
                                    .listRowBackground(Theme.card)
                                    .swipeActions {
                                        if !night.isActive {
                                            Button(role: .destructive) {
                                                player.stop()
                                                store.delete(night.id)
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .screenBackground()
            .navigationTitle("Nights")
            .navigationDestination(for: UUID.self) { id in
                NightDetailView(sessionID: id)
            }
            .toolbar {
                if !store.sessions.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(
                            item: EventsCSV(sessions: store.sessions, fileName: "sonniher-all-events.csv"),
                            preview: SharePreview("Sonniher events", image: Image(systemName: "tablecells"))
                        ) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Export all events")
                        .accessibilityIdentifier("export-all")
                    }
                }
            }
        }
    }

    private var sections: [MonthSection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: store.sessions) { night in
            calendar.dateInterval(of: .month, for: night.nightOf)?.start ?? night.nightOf
        }
        return grouped.keys.sorted(by: >).map { month in
            MonthSection(
                id: month,
                title: month.formatted(.dateTime.month(.wide).year()),
                nights: (grouped[month] ?? []).sorted { $0.start > $1.start }
            )
        }
    }
}
