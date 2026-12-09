import Charts
import SwiftUI

struct TrendsView: View {
    @EnvironmentObject private var store: SessionStore
    @State private var range: TrendRange = .month

    enum TrendRange: String, CaseIterable, Identifiable {
        case week, month, all
        var id: String { rawValue }
        var title: String {
            switch self {
            case .week: return String(localized: "7 nights", comment: "Trends range")
            case .month: return String(localized: "30 nights", comment: "Trends range")
            case .all: return String(localized: "All", comment: "Trends range: all nights")
            }
        }
        var limit: Int? {
            switch self {
            case .week: return 7
            case .month: return 30
            case .all: return nil
            }
        }
    }

    struct NightCount: Identifiable {
        let night: Date
        let category: SoundCategory
        let count: Int
        var id: String { "\(night.timeIntervalSince1970)-\(category.rawValue)" }
    }

    private var nights: [SleepSession] {
        let finished = store.sessions.filter { !$0.isActive && $0.listeningSeconds >= 60 }
        let limited = range.limit.map { Array(finished.prefix($0)) } ?? finished
        return limited.sorted { $0.start < $1.start }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Range", selection: $range) {
                        ForEach(TrendRange.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if nights.isEmpty {
                        ContentUnavailableView(
                            "No trends yet",
                            systemImage: "chart.xyaxis.line",
                            description: Text("Track a few nights to see how your snoring and sleep sounds change.")
                        )
                        .padding(.top, 40)
                    } else {
                        averagesCard
                        scoreCard
                        eventsCard
                        factorsCard
                    }
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("Trends")
        }
    }

    private var averagesCard: some View {
        let nights = self.nights
        return VStack(alignment: .leading, spacing: 12) {
            Text("Average night")
                .font(.headline)
            HStack(alignment: .top) {
                stat(value: "\(Int(TrendStats.averageScore(nights).rounded()))", label: "Snore Score")
                stat(value: Format.minutes(TrendStats.averageSeconds(nights, of: .snoring)), label: "Snoring")
                stat(value: Format.decimal(TrendStats.averageCount(nights, of: .talking)), label: "Sleep talk")
                stat(value: "\(nights.count)", label: "Nights")
            }
        }
        .card()
    }

    private func stat(value: String, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Snore Score")
                .font(.headline)
            Chart(nights) { night in
                BarMark(
                    x: .value("Night", night.nightOf, unit: .day),
                    y: .value("Score", night.snoreScore)
                )
                .foregroundStyle(SoundCategory.snoring.color.gradient)
                .cornerRadius(4)
            }
            .chartYScale(domain: 0...max(10, (nights.map(\.snoreScore).max() ?? 0) + 5))
            .frame(height: 170)
        }
        .card()
    }

    private var eventsCard: some View {
        let counts = nights.flatMap { night in
            SoundCategory.allCases.map { NightCount(night: night.nightOf, category: $0, count: night.count(of: $0)) }
        }
        .filter { $0.count > 0 }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Sounds per night")
                .font(.headline)
            if counts.isEmpty {
                Text("No sounds detected in this period.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            } else {
                Chart(counts) { item in
                    BarMark(
                        x: .value("Night", item.night, unit: .day),
                        y: .value("Events", item.count)
                    )
                    .foregroundStyle(by: .value("Sound", item.category.title))
                }
                .chartForegroundStyleScale(
                    domain: SoundCategory.allCases.map(\.title),
                    range: SoundCategory.allCases.map(\.color)
                )
                .chartLegend(position: .bottom, spacing: 8)
                .frame(height: 190)
            }
        }
        .card()
    }

    private var factorsCard: some View {
        let impacts = TrendStats.factorImpacts(nights)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Factors and remedies")
                .font(.headline)
            if impacts.isEmpty {
                Text("Tag nights with factors like alcohol or a nasal strip on the Tonight screen. Once you have nights with and without a tag, you'll see how it changes your Snore Score.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Average Snore Score on nights with each tag compared with nights without it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(impacts) { impact in
                    HStack(spacing: 10) {
                        Image(systemName: impact.factor.systemImage)
                            .frame(width: 24)
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(impact.factor.title)
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: Self.impactLine(impact))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        differenceBadge(impact.difference)
                    }
                    .padding(.vertical, 4)
                }
                Text("More nights give a more reliable comparison.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .card()
    }

    private func differenceBadge(_ difference: Double) -> some View {
        let rounded = Int(difference.rounded())
        let color: Color = rounded > 0 ? .orange : (rounded < 0 ? .green : .secondary)
        let text = rounded == 0 ? String(localized: "No change", comment: "Factor made no difference to the Snore Score") : (rounded > 0 ? "+\(rounded)" : "\(rounded)")
        return Text(text)
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.15)))
            .accessibilityLabel(
                rounded == 0 ? Text("No change") : (rounded > 0 ? Text("\(abs(rounded)) points higher") : Text("\(abs(rounded)) points lower"))
            )
    }

    /// "3 nights · 42 vs 30": how many nights had the tag, then the average score with and without it.
    static func impactLine(_ impact: FactorImpact) -> String {
        let nights = String(localized: "\(impact.nightsWith) nights", comment: "Number of nights")
        let comparison = String(localized: "\(Int(impact.averageWith.rounded())) vs \(Int(impact.averageWithout.rounded()))",
                                comment: "Average Snore Score with a factor vs without it")
        return "\(nights) · \(comparison)"
    }
}
