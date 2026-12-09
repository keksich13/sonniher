import SwiftUI

/// Factors, wake-up feeling and a note for one night.
struct NightJournalCard: View {
    let night: SleepSession

    @EnvironmentObject private var store: SessionStore
    @State private var note: String
    @State private var saveTask: Task<Void, Never>?

    init(night: SleepSession) {
        self.night = night
        _note = State(initialValue: night.note)
    }

    private struct Rating: Identifiable {
        let value: Int
        let symbol: String
        let label: String
        var id: Int { value }
    }

    private static let ratings = [
        Rating(value: 1, symbol: "cloud.bolt.rain.fill", label: "Awful"),
        Rating(value: 2, symbol: "cloud.rain.fill", label: "Poor"),
        Rating(value: 3, symbol: "cloud.sun.fill", label: "Okay"),
        Rating(value: 4, symbol: "sun.min.fill", label: "Good"),
        Rating(value: 5, symbol: "sun.max.fill", label: "Great"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your notes")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                Text("How did you feel when you woke up?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 0) {
                    ForEach(Self.ratings) { rating in
                        let selected = night.wakeRating == rating.value
                        Button {
                            store.update(night.id) { $0.wakeRating = selected ? nil : rating.value }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: rating.symbol)
                                    .font(.title3)
                                    .symbolRenderingMode(.multicolor)
                                    .opacity(selected || night.wakeRating == nil ? 1 : 0.35)
                                Text(rating.label)
                                    .font(.caption2)
                                    .foregroundStyle(selected ? .primary : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Theme.accent.opacity(0.2) : Color.clear))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(rating.label)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }

            FactorPicker(selection: Binding(
                get: { Set(night.factors) },
                set: { newValue in store.update(night.id) { $0.factors = newValue.sorted() } }
            ))

            TextField("Add a note (dreams, how you slept…)", text: $note, axis: .vertical)
                .lineLimit(2...6)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
                .onChange(of: note) { _, newValue in
                    saveTask?.cancel()
                    saveTask = Task {
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        guard !Task.isCancelled else { return }
                        store.update(night.id) { $0.note = newValue }
                    }
                }
        }
        .card()
    }
}
