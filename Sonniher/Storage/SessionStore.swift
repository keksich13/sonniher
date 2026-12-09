import Foundation

/// Saves each night as `Nights/<id>/night.json` next to its clips, in Application Support.
@MainActor
final class SessionStore: ObservableObject {
    @Published private(set) var sessions: [SleepSession] = []

    let root: URL
    private let fileManager = FileManager.default
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
    private let decoder = JSONDecoder()

    init(root: URL? = nil) {
        let base = root ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nights", isDirectory: true)
        self.root = base
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        load()
        closeAbandonedNights()
    }

    func load() {
        let folders = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var loaded: [SleepSession] = []
        for folder in folders {
            let file = folder.appendingPathComponent("night.json")
            guard let data = try? Data(contentsOf: file),
                  let night = try? decoder.decode(SleepSession.self, from: data) else { continue }
            loaded.append(night)
        }
        sessions = loaded.sorted { $0.start > $1.start }
    }

    /// A night that was never stopped (the app was closed or crashed) ends at its last saved moment.
    func closeAbandonedNights() {
        for var night in sessions where night.end == nil {
            night.end = night.lastUpdate
            night.interrupted = true
            save(night)
        }
    }

    // MARK: - Files

    func directory(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func prepareDirectory(for id: UUID) throws -> URL {
        let folder = directory(for: id)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Where the event's clip is stored. Cheap (no disk access), so views can call it while redrawing.
    func clipURL(for event: SoundEvent, in sessionID: UUID) -> URL? {
        guard let name = event.clipFileName else { return nil }
        return directory(for: sessionID).appendingPathComponent(name)
    }

    func storageBytes() -> Int64 {
        guard let enumerator = fileManager.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }

    // MARK: - Reading and writing nights

    func session(id: UUID) -> SleepSession? {
        sessions.first { $0.id == id }
    }

    func save(_ night: SleepSession) {
        if let index = sessions.firstIndex(where: { $0.id == night.id }) {
            sessions[index] = night
        } else {
            sessions.append(night)
            sessions.sort { $0.start > $1.start }
        }
        write(night)
    }

    func update(_ id: UUID, _ change: (inout SleepSession) -> Void) {
        guard var night = session(id: id) else { return }
        change(&night)
        save(night)
    }

    private func write(_ night: SleepSession) {
        do {
            let folder = try prepareDirectory(for: night.id)
            let data = try encoder.encode(night)
            try data.write(to: folder.appendingPathComponent("night.json"), options: .atomic)
        } catch {
            print("Sonniher: could not save night \(night.id): \(error)")
        }
    }

    // MARK: - Editing events

    func relabel(_ eventID: UUID, in sessionID: UUID, as category: SoundCategory) {
        update(sessionID) { night in
            guard let index = night.events.firstIndex(where: { $0.id == eventID }) else { return }
            night.events[index].category = category
        }
    }

    func toggleFavorite(_ eventID: UUID, in sessionID: UUID) {
        update(sessionID) { night in
            guard let index = night.events.firstIndex(where: { $0.id == eventID }) else { return }
            night.events[index].isFavorite.toggle()
        }
    }

    /// Removes the event and its clip.
    func deleteEvent(_ eventID: UUID, in sessionID: UUID) {
        let folder = directory(for: sessionID)
        update(sessionID) { night in
            if let event = night.events.first(where: { $0.id == eventID }), let name = event.clipFileName {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
            night.events.removeAll { $0.id == eventID }
        }
    }

    func delete(_ id: UUID) {
        sessions.removeAll { $0.id == id }
        try? fileManager.removeItem(at: directory(for: id))
    }

    func deleteAll(except activeID: UUID?) {
        for night in sessions where night.id != activeID {
            delete(night.id)
        }
    }

    /// Deletes clips (not the events) of nights older than `days`. Favorite clips are kept.
    func applyAutoDelete(olderThanDays days: Int, now: Date = Date()) {
        guard days > 0 else { return }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        for night in sessions where night.start < cutoff && night.end != nil {
            var copy = night
            var changed = false
            for index in copy.events.indices where !copy.events[index].isFavorite {
                guard let name = copy.events[index].clipFileName else { continue }
                try? fileManager.removeItem(at: directory(for: night.id).appendingPathComponent(name))
                copy.events[index].clipFileName = nil
                copy.events[index].clipDuration = 0
                changed = true
            }
            if changed { save(copy) }
        }
    }
}
