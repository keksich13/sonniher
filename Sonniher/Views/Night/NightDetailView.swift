import Charts
import SwiftUI

/// The morning report for one night.
struct NightDetailView: View {
    let sessionID: UUID

    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var player: ClipPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var filter: SoundCategory?
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let night = store.session(id: sessionID) {
                content(night)
            } else {
                ContentUnavailableView("Night not found", systemImage: "moon.zzz")
            }
        }
        .screenBackground()
    }

    private func content(_ night: SleepSession) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                header(night)
                ScoreCard(night: night)
                CategorySummaryGrid(night: night, filter: $filter)
                TimelineCard(night: night)
                EventMapCard(night: night)
                EventsPerHourCard(night: night)
                EventListSection(night: night, filter: $filter)
                NightJournalCard(night: night)
            }
            .padding()
        }
        .accessibilityIdentifier("night-report")
        .navigationTitle(Format.nightTitle(night))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    ShareLink(
                        item: EventsCSV(sessions: [night], fileName: "sonniher-\(night.nightOf.formatted(.iso8601.year().month().day())).csv"),
                        preview: SharePreview("Sonniher events", image: Image(systemName: "tablecells"))
                    ) {
                        Label("Export events (CSV)", systemImage: "square.and.arrow.up")
                    }
                    if !night.isActive {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete night", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("Delete this night and all its clips?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete night", role: .destructive) {
                player.stop()
                store.delete(night.id)
                dismiss()
            }
        }
        .onDisappear {
            player.stop()
        }
    }

    /// "7h 58m in bed · detection after 15 min" as one piece of text, so longer languages wrap it like a sentence.
    private func subtitle(_ night: SleepSession) -> String {
        let inBed = String(localized: "\(Format.duration(night.duration)) in bed")
        guard night.startDelayMinutes > 0 else { return inBed }
        return inBed + " " + String(localized: "· detection after \(night.startDelayMinutes) min")
    }

    private func header(_ night: SleepSession) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Format.timeRange(night))
                .font(.title3.weight(.semibold))
            Text(verbatim: subtitle(night))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if night.isActive {
                Label("Still recording", systemImage: "record.circle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if night.interrupted {
                Label("This night ended unexpectedly (the app was closed). Data up to \(Format.clock(night.effectiveEnd)) was saved.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if !night.pauses.isEmpty {
                let paused = night.pauses.reduce(0.0) { $0 + $1.duration }
                Label("Listening was paused \(night.pauses.count)× by other apps or calls (\(Format.duration(paused)) total).", systemImage: "pause.circle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Score

struct ScoreCard: View {
    let night: SleepSession

    var body: some View {
        let snoring = night.seconds(of: .snoring)
        let share = night.listeningSeconds > 0 ? snoring / night.listeningSeconds : 0
        HStack(spacing: 20) {
            ScoreRing(score: night.snoreScore, size: 104)
            VStack(alignment: .leading, spacing: 6) {
                Text("Snore Score")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Text(SnoreScore.describe(night.snoreScore))
                    .font(.title2.weight(.bold))
                Text("Snoring \(Format.minutes(snoring)) (\(Format.percent(share)) of listening time)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let loudest = night.events.max(by: { $0.peakLevel < $1.peakLevel }) {
                    Text("Loudest: \(loudest.detailName) at \(Format.clock(loudest.start)), +\(Int(loudest.peakLevel)) dB")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .card()
    }
}

// MARK: - Category tiles

struct CategorySummaryGrid: View {
    let night: SleepSession
    @Binding var filter: SoundCategory?

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(SoundCategory.allCases) { category in
                let selected = filter == category
                Button {
                    withAnimation(.snappy) { filter = selected ? nil : category }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        CategoryIcon(category: category, size: 30)
                        Text(night.count(of: category), format: .number)
                            .font(.title2.weight(.bold).monospacedDigit())
                        Text(category.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(Format.minutes(heardSeconds(category)))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(selected ? category.color.opacity(0.25) : Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(selected ? category.color : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(category.title): \(night.count(of: category)), \(Format.minutes(heardSeconds(category)))"))
                .accessibilityHint(selected ? Text("Shows all sounds") : Text("Shows only \(category.title)"))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("tile-\(category.rawValue)")
            }
        }
    }

    private func heardSeconds(_ category: SoundCategory) -> Double {
        if category == .other {
            return night.events(of: .other).reduce(0) { $0 + $1.duration }
        }
        return night.seconds(of: category)
    }
}

// MARK: - Charts

struct TimelineCard: View {
    let night: SleepSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Through the night")
                .font(.headline)
            Text("Loudness each minute above the room's background, colored by the sound heard most.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if night.timeline.isEmpty {
                Text("Not enough data yet.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                Chart {
                    ForEach(night.timeline, id: \.start) { bin in
                        BarMark(
                            x: .value("Time", bin.start, unit: .minute),
                            y: .value("dB above room", Double(bin.peakLevel))
                        )
                        .foregroundStyle(bin.dominantCategory?.color ?? Color.white.opacity(0.22))
                    }
                }
                .chartYAxisLabel("dB")
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour())
                    }
                }
                .frame(height: 150)
                legend
            }
        }
        .card()
    }

    private var legend: some View {
        let present = Set(night.timeline.compactMap(\.dominantCategory))
        return FlowLayout(spacing: 12) {
            ForEach(SoundCategory.allCases.filter { present.contains($0) }) { category in
                HStack(spacing: 4) {
                    Circle().fill(category.color).frame(width: 8, height: 8)
                    Text(category.title).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct EventMapCard: View {
    let night: SleepSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("When it happened")
                .font(.headline)
            if night.events.isEmpty {
                (night.isActive ? Text("Nothing heard yet.") : Text("No sounds were detected. A quiet night!"))
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Chart(night.events) { event in
                    PointMark(
                        x: .value("Time", event.start),
                        y: .value("Sound", event.category.shortTitle)
                    )
                    .foregroundStyle(event.category.color)
                    .symbolSize(40 + Double(min(event.peakLevel, 30)) * 5)
                    .opacity(0.85)
                }
                .chartXScale(domain: night.start...max(night.effectiveEnd, night.start.addingTimeInterval(60)))
                .chartYScale(domain: SoundCategory.allCases.map(\.shortTitle))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour())
                    }
                }
                .frame(height: 170)
                Text("Bigger dots are louder.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .card()
    }
}

struct EventsPerHourCard: View {
    let night: SleepSession

    struct HourCount: Identifiable {
        let hour: Date
        let category: SoundCategory
        let count: Int
        var id: String { "\(hour.timeIntervalSince1970)-\(category.rawValue)" }
    }

    var body: some View {
        let counts = hourCounts()
        VStack(alignment: .leading, spacing: 10) {
            Text("How often, hour by hour")
                .font(.headline)
            if counts.isEmpty {
                Text("No events yet.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Chart(counts) { item in
                    BarMark(
                        x: .value("Hour", item.hour, unit: .hour),
                        y: .value("Events", item.count)
                    )
                    .foregroundStyle(by: .value("Sound", item.category.title))
                }
                .chartForegroundStyleScale(
                    domain: SoundCategory.allCases.map(\.title),
                    range: SoundCategory.allCases.map(\.color)
                )
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour())
                    }
                }
                .chartLegend(position: .bottom, spacing: 8)
                .frame(height: 170)
            }
        }
        .card()
    }

    private func hourCounts() -> [HourCount] {
        let calendar = Calendar.current
        var buckets: [Date: [SoundCategory: Int]] = [:]
        for event in night.events {
            let hour = calendar.dateInterval(of: .hour, for: event.start)?.start ?? event.start
            buckets[hour, default: [:]][event.category, default: 0] += 1
        }
        return buckets.keys.sorted().flatMap { hour in
            SoundCategory.allCases.compactMap { category -> HourCount? in
                guard let count = buckets[hour]?[category], count > 0 else { return nil }
                return HourCount(hour: hour, category: category, count: count)
            }
        }
    }
}
