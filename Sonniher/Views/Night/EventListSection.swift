import SwiftUI

/// All sounds of a night, newest first, with playback.
struct EventListSection: View {
    let night: SleepSession
    @Binding var filter: SoundCategory?

    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var player: ClipPlayer
    @State private var favoritesOnly = false
    @State private var oldestFirst = true

    /// A Group (not a stack) so the rows become children of the screen's LazyVStack and load lazily.
    var body: some View {
        let events = visibleEvents
        Group {
            HStack {
                headerTitle(count: events.count)
                    .font(.headline)
                Spacer()
                Menu {
                    Picker("Show", selection: $filter) {
                        Text("All sounds").tag(SoundCategory?.none)
                        ForEach(SoundCategory.allCases) { category in
                            Label(category.title, systemImage: category.systemImage).tag(SoundCategory?.some(category))
                        }
                    }
                    Toggle("Favorites only", isOn: $favoritesOnly)
                    Toggle("Oldest first", isOn: $oldestFirst)
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.title3)
                }
                .accessibilityLabel("Filter sounds")
            }

            let playable = playableItems(events)
            if !playable.isEmpty {
                Button {
                    player.playAll(playable)
                } label: {
                    Label("Play all \(playable.count) clips", systemImage: "play.square.stack.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("play-all")
            }

            if events.isEmpty {
                (night.events.isEmpty ? Text("No sounds yet.") : Text("No sounds match this filter."))
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ForEach(events) { event in
                    EventRow(event: event, sessionID: night.id)
                }
            }
        }
    }

    private func headerTitle(count: Int) -> Text {
        if let filter {
            return Text(verbatim: "\(filter.title) (\(count))")
        }
        return Text("All sounds (\(count))")
    }

    private var visibleEvents: [SoundEvent] {
        var events = night.events
        if let filter { events = events.filter { $0.category == filter } }
        if favoritesOnly { events = events.filter(\.isFavorite) }
        return events.sorted { oldestFirst ? $0.start < $1.start : $0.start > $1.start }
    }

    private func playableItems(_ events: [SoundEvent]) -> [ClipPlayer.Item] {
        events.compactMap { event in
            store.clipURL(for: event, in: night.id).map { ClipPlayer.Item(id: event.id, url: $0) }
        }
    }
}

struct EventRow: View {
    let event: SoundEvent
    let sessionID: UUID

    @EnvironmentObject private var store: SessionStore
    @EnvironmentObject private var player: ClipPlayer
    @State private var confirmDelete = false

    var body: some View {
        let url = store.clipURL(for: event, in: sessionID)
        let isCurrent = player.currentID == event.id
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                CategoryIcon(category: event.category, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(event.category.title)
                            .font(.subheadline.weight(.semibold))
                        if event.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(.yellow)
                                .accessibilityLabel("Favorite")
                        }
                        if event.wasRelabeled {
                            Image(systemName: "pencil")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Relabeled")
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("+\(Int(event.peakLevel)) dB")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                if let url {
                    Button {
                        player.toggle(ClipPlayer.Item(id: event.id, url: url))
                    } label: {
                        Image(systemName: isCurrent && player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(event.category.color)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isCurrent && player.isPlaying ? Text("Pause") : Text("Play \(event.category.title) at \(Format.clock(event.start))"))
                    .accessibilityIdentifier(isCurrent && player.isPlaying ? "pause-clip" : "play-clip-\(event.category.rawValue)")
                } else {
                    Image(systemName: "waveform.slash")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                        .frame(width: 34)
                        .accessibilityLabel("No clip saved")
                }
                actionsMenu(url: url)
            }
            if isCurrent {
                PlaybackScrubber(leadIn: event.clipLeadIn)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isCurrent ? event.category.color.opacity(0.15) : Theme.card)
        )
        .confirmationDialog("Delete this sound?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if player.currentID == event.id { player.stop() }
                store.deleteEvent(event.id, in: sessionID)
            }
        } message: {
            Text("The clip and its entry are removed from this night.")
        }
    }

    /// "1:16 AM · 8 s · Speech". The detected sound is left out when it just repeats the label.
    private var subtitle: String {
        var parts = [Format.clock(event.start), Format.shortDuration(event.duration)]
        if event.detailName.caseInsensitiveCompare(event.category.title) != .orderedSame {
            parts.append(event.detailName)
        }
        return parts.joined(separator: " · ")
    }

    private func actionsMenu(url: URL?) -> some View {
        Menu {
            Menu {
                ForEach(SoundCategory.allCases) { category in
                    Button {
                        store.relabel(event.id, in: sessionID, as: category)
                    } label: {
                        if category == event.category {
                            Label(category.title, systemImage: "checkmark")
                        } else {
                            Text(category.title)
                        }
                    }
                }
            } label: {
                Label("Change label", systemImage: "tag")
            }
            Button {
                store.toggleFavorite(event.id, in: sessionID)
            } label: {
                if event.isFavorite {
                    Label("Remove from favorites", systemImage: "star.slash")
                } else {
                    Label("Add to favorites", systemImage: "star")
                }
            }
            if let url {
                ShareLink(item: url) {
                    Label("Share clip", systemImage: "square.and.arrow.up")
                }
            }
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .frame(width: 28, height: 34)
                .contentShape(Rectangle())
        }
        .foregroundStyle(.secondary)
        .accessibilityLabel("More actions")
        .accessibilityIdentifier("event-actions")
    }
}

/// Scrub bar for the clip that's playing. Shows where the detected sound starts after the pre-roll.
struct PlaybackScrubber: View {
    let leadIn: TimeInterval
    @EnvironmentObject private var player: ClipPlayer

    var body: some View {
        ScrubberBar(progress: player.progress, duration: player.duration, queueCount: player.queueCount,
                    leadIn: leadIn, seek: { player.seek(to: $0) }, skip: { player.skip() })
    }
}

private struct ScrubberBar: View {
    @ObservedObject var progress: PlaybackProgress
    let duration: TimeInterval
    let queueCount: Int
    let leadIn: TimeInterval
    let seek: @MainActor (TimeInterval) -> Void
    let skip: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(get: { progress.currentTime }, set: { seek($0) }),
                in: 0...max(duration, 0.1)
            )
            HStack {
                Text(Format.mmss(progress.currentTime))
                Spacer()
                if leadIn > 0.5 {
                    Text("Sound starts at \(Format.mmss(leadIn))")
                }
                Spacer()
                if queueCount > 0 {
                    Button {
                        skip()
                    } label: {
                        Label("Next (\(queueCount))", systemImage: "forward.fill")
                    }
                    .buttonStyle(.borderless)
                }
                Text(Format.mmss(duration))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}
