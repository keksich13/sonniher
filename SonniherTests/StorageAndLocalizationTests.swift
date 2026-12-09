import SoundAnalysis
import XCTest
@testable import Sonniher

@MainActor
final class SessionStoreTests: XCTestCase {
    private func makeRoot() -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("StoreTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    /// A finished night with one clip file per entry in `clips`.
    @discardableResult
    private func addNight(to store: SessionStore, daysAgo: Double, clips: [(SoundCategory, favorite: Bool)] = [],
                          finished: Bool = true) throws -> SleepSession {
        let start = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - daysAgo * 86_400).rounded())
        var night = SleepSession(start: start, startDelayMinutes: 0, sensitivity: .medium, factors: ["alcohol"])
        night.lastUpdate = start.addingTimeInterval(2 * 3600)
        if finished { night.end = start.addingTimeInterval(8 * 3600) }
        let folder = try store.prepareDirectory(for: night.id)
        for (index, clip) in clips.enumerated() {
            let name = "clip-\(index).m4a"
            try Data(repeating: 7, count: 1000).write(to: folder.appendingPathComponent(name))
            night.events.append(SoundEvent(
                id: UUID(), category: clip.0, detectedCategory: clip.0, topLabel: clip.0.rawValue,
                start: start.addingTimeInterval(Double(index + 1) * 600), duration: 5, peakLevel: 12,
                confidence: 0.8, clipFileName: name, clipLeadIn: 3, clipDuration: 8, isFavorite: clip.favorite
            ))
        }
        store.save(night)
        return night
    }

    private func fileExists(_ store: SessionStore, _ night: SleepSession, _ name: String) -> Bool {
        FileManager.default.fileExists(atPath: store.directory(for: night.id).appendingPathComponent(name).path)
    }

    func testNightsLoadBackFromDiskNewestFirst() throws {
        let root = makeRoot()
        let store = SessionStore(root: root)
        let older = try addNight(to: store, daysAgo: 3, clips: [(.snoring, false)])
        let newer = try addNight(to: store, daysAgo: 1, clips: [(.talking, true), (.other, false)])

        let reopened = SessionStore(root: root)
        XCTAssertEqual(reopened.sessions.map(\.id), [newer.id, older.id])
        XCTAssertEqual(reopened.session(id: newer.id), newer)
        XCTAssertEqual(reopened.session(id: older.id), older)
    }

    func testANightThatWasNeverStoppedEndsAtItsLastSave() throws {
        let root = makeRoot()
        let store = SessionStore(root: root)
        let night = try addNight(to: store, daysAgo: 1, finished: false)
        XCTAssertTrue(store.session(id: night.id)?.isActive ?? false)

        let reopened = SessionStore(root: root)
        let closed = try XCTUnwrap(reopened.session(id: night.id))
        XCTAssertEqual(closed.end, night.lastUpdate)
        XCTAssertTrue(closed.interrupted)
        XCTAssertFalse(closed.isActive)
        XCTAssertEqual(SessionStore(root: root).session(id: night.id), closed, "The fix is saved to disk")
    }

    func testDamagedFilesAreSkipped() throws {
        let root = makeRoot()
        let store = SessionStore(root: root)
        let night = try addNight(to: store, daysAgo: 1)
        let broken = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: broken.appendingPathComponent("night.json"))

        XCTAssertEqual(SessionStore(root: root).sessions.map(\.id), [night.id])
    }

    func testRelabelKeepsWhatWasDetected() throws {
        let root = makeRoot()
        let store = SessionStore(root: root)
        let night = try addNight(to: store, daysAgo: 1, clips: [(.talking, false)])
        let event = try XCTUnwrap(night.events.first)

        store.relabel(event.id, in: night.id, as: .snoring)

        let saved = try XCTUnwrap(SessionStore(root: root).session(id: night.id)?.events.first)
        XCTAssertEqual(saved.category, .snoring)
        XCTAssertEqual(saved.detectedCategory, .talking)
        XCTAssertTrue(saved.wasRelabeled)
        XCTAssertEqual(SessionStore(root: root).session(id: night.id)?.count(of: .snoring), 1)
    }

    func testFavoritesToggle() throws {
        let store = SessionStore(root: makeRoot())
        let night = try addNight(to: store, daysAgo: 1, clips: [(.coughing, false)])
        let id = try XCTUnwrap(night.events.first?.id)

        store.toggleFavorite(id, in: night.id)
        XCTAssertEqual(store.session(id: night.id)?.events.first?.isFavorite, true)
        store.toggleFavorite(id, in: night.id)
        XCTAssertEqual(store.session(id: night.id)?.events.first?.isFavorite, false)
    }

    func testDeletingASoundRemovesItsClip() throws {
        let store = SessionStore(root: makeRoot())
        let night = try addNight(to: store, daysAgo: 1, clips: [(.talking, false), (.snoring, false)])
        let removed = night.events[0]
        XCTAssertTrue(fileExists(store, night, "clip-0.m4a"))

        store.deleteEvent(removed.id, in: night.id)

        XCTAssertFalse(fileExists(store, night, "clip-0.m4a"))
        XCTAssertTrue(fileExists(store, night, "clip-1.m4a"))
        XCTAssertEqual(store.session(id: night.id)?.events.map(\.id), [night.events[1].id])
    }

    func testAutoDeleteRemovesOldClipsButKeepsFavoritesAndCounts() throws {
        let store = SessionStore(root: makeRoot())
        let old = try addNight(to: store, daysAgo: 40, clips: [(.snoring, false), (.talking, true)])
        let recent = try addNight(to: store, daysAgo: 2, clips: [(.snoring, false)])

        store.applyAutoDelete(olderThanDays: 0)
        XCTAssertTrue(fileExists(store, old, "clip-0.m4a"), "0 means keep clips forever")

        store.applyAutoDelete(olderThanDays: 30)

        let trimmed = try XCTUnwrap(store.session(id: old.id))
        XCTAssertEqual(trimmed.events.count, 2, "Events and counts stay")
        XCTAssertNil(trimmed.events[0].clipFileName)
        XCTAssertEqual(trimmed.events[0].clipDuration, 0)
        XCTAssertFalse(fileExists(store, old, "clip-0.m4a"))
        XCTAssertEqual(trimmed.events[1].clipFileName, "clip-1.m4a", "Favorites are never deleted automatically")
        XCTAssertTrue(fileExists(store, old, "clip-1.m4a"))
        XCTAssertEqual(store.session(id: recent.id), recent)
        XCTAssertTrue(fileExists(store, recent, "clip-0.m4a"))
    }

    func testDeleteAllKeepsTheNightBeingRecorded() throws {
        let root = makeRoot()
        let store = SessionStore(root: root)
        let first = try addNight(to: store, daysAgo: 3, clips: [(.snoring, false)])
        try addNight(to: store, daysAgo: 2)
        let active = try addNight(to: store, daysAgo: 0, finished: false)

        store.deleteAll(except: active.id)

        XCTAssertEqual(store.sessions.map(\.id), [active.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directory(for: first.id).path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [active.id.uuidString])
    }

    func testStorageCountsClipsAndClipURLsPointIntoTheNight() throws {
        let store = SessionStore(root: makeRoot())
        XCTAssertEqual(store.storageBytes(), 0)
        let night = try addNight(to: store, daysAgo: 1, clips: [(.snoring, false), (.talking, false)])
        XCTAssertGreaterThan(store.storageBytes(), 2000)

        let url = try XCTUnwrap(store.clipURL(for: night.events[0], in: night.id))
        XCTAssertEqual(url, store.directory(for: night.id).appendingPathComponent("clip-0.m4a"))
        var withoutClip = night.events[0]
        withoutClip.clipFileName = nil
        XCTAssertNil(store.clipURL(for: withoutClip, in: night.id))
    }
}

final class FormatTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let russian = Locale(identifier: "ru_RU")

    /// Formatters may use non-breaking spaces.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
    }

    func testEnglishDurations() {
        XCTAssertEqual(plain(Format.duration(7 * 3600 + 12 * 60 + 20, locale: english)), "7h 12m")
        XCTAssertEqual(plain(Format.duration(12 * 60, locale: english)), "12m")
        XCTAssertEqual(plain(Format.duration(45, locale: english)), "45s")
        XCTAssertEqual(plain(Format.shortDuration(12, locale: english)), "12 sec")
        XCTAssertEqual(plain(Format.shortDuration(11 * 60 + 54, locale: english)), "12 min")
        XCTAssertEqual(plain(Format.minutes(0, locale: english)), "0 min")
        XCTAssertEqual(plain(Format.minutes(20, locale: english)), "<1 min")
        XCTAssertEqual(plain(Format.minutes(18 * 60 + 10, locale: english)), "18 min")
        XCTAssertEqual(Format.mmss(65), "1:05")
    }

    func testRussianDurations() {
        let night = plain(Format.duration(7 * 3600 + 12 * 60, locale: russian))
        XCTAssertTrue(night.hasPrefix("7 ч") && night.contains("12 мин"), night)
        XCTAssertTrue(plain(Format.duration(45, locale: russian)).hasPrefix("45 с"))
        XCTAssertEqual(plain(Format.minutes(18 * 60, locale: russian)), "18 мин")
        XCTAssertEqual(plain(Format.minutes(20, locale: russian)), "<1 мин")
        XCTAssertTrue(plain(Format.shortDuration(12, locale: russian)).hasPrefix("12 с"))
    }
}

final class LocalizationTests: XCTestCase {
    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), "\(language).lproj is missing from the app")
        return try XCTUnwrap(Bundle(path: path))
    }

    private func russian(_ key: String) throws -> String {
        try bundle("ru").localizedString(forKey: key, value: "\u{1}missing", table: nil)
    }

    func testAppOffersEnglishAndRussian() {
        XCTAssertTrue(Bundle.main.localizations.contains("ru"), "\(Bundle.main.localizations)")
        XCTAssertTrue(Bundle.main.localizations.contains("en"))
        XCTAssertEqual(Bundle.main.infoDictionary?["CFBundleLocalizations"] as? [String], ["en", "ru"])
    }

    func testRussianInterface() throws {
        XCTAssertEqual(try russian("Tonight"), "Сегодня")
        XCTAssertEqual(try russian("Start tracking"), "Начать отслеживание")
        XCTAssertEqual(try russian("Snoring"), "Храп")
        XCTAssertEqual(try russian("Sleep talk"), "Речь во сне")
        XCTAssertEqual(try russian("Hold to stop"), "Удерживайте для остановки")
        XCTAssertEqual(try russian("Play %@ at %@"), "Воспроизвести: %1$@ в %2$@")
    }

    func testRussianPlurals() throws {
        let ru = try bundle("ru")
        func nights(_ count: Int) -> String {
            String(localized: "\(count) nights", bundle: ru, locale: Locale(identifier: "ru_RU"))
        }
        XCTAssertEqual(nights(1), "1 ночь")
        XCTAssertEqual(nights(3), "3 ночи")
        XCTAssertEqual(nights(5), "5 ночей")
        XCTAssertEqual(nights(12), "12 ночей")
        XCTAssertEqual(nights(21), "21 ночь")
        XCTAssertEqual(String(localized: "\(2) points higher", bundle: ru, locale: Locale(identifier: "ru_RU")), "На 2 балла выше")
    }

    func testEnglishPlurals() throws {
        let en = try bundle("en")
        XCTAssertEqual(String(localized: "\(1) nights", bundle: en, locale: Locale(identifier: "en_US")), "1 night")
        XCTAssertEqual(String(localized: "\(4) nights", bundle: en, locale: Locale(identifier: "en_US")), "4 nights")
        XCTAssertEqual(String(localized: "Play all \(1) clips", bundle: en, locale: Locale(identifier: "en_US")), "Play 1 clip")
    }

    func testRussianFormatArgumentsWork() throws {
        let ru = try bundle("ru")
        let text = String(localized: "Loudest: \("Храп") at \("2:13"), +\(18) dB", bundle: ru, locale: Locale(identifier: "ru_RU"))
        XCTAssertEqual(text, "Самый громкий: Храп в 2:13, +18 дБ")
    }

    func testMicrophonePermissionIsTranslated() throws {
        let text = try bundle("ru").localizedString(forKey: "NSMicrophoneUsageDescription", value: "\u{1}missing", table: "InfoPlist")
        XCTAssertTrue(text.contains("храп"), text)
    }

    func testEveryClassifierSoundHasANameInBothLanguages() throws {
        let known = try SNClassifySoundRequest(classifierIdentifier: .version1).knownClassifications
        XCTAssertGreaterThanOrEqual(known.count, 300)
        for language in ["en", "ru"] {
            let names = try bundle(language)
            let missing = known.filter { names.localizedString(forKey: $0, value: "\u{1}missing", table: "SoundNames") == "\u{1}missing" }
            XCTAssertEqual(missing, [], "\(language) names missing for: \(missing.joined(separator: ", "))")
        }
        let mapped = LabelMapper.snoring.union(LabelMapper.talking).union(LabelMapper.coughing).union(LabelMapper.breathing)
        print("Mapped classes the classifier doesn't have: \(mapped.subtracting(known).sorted())")
        XCTAssertTrue(mapped.contains("snoring") && known.contains("snoring"))
        XCTAssertTrue(known.contains("speech") && known.contains("cough") && known.contains("sneeze"))
    }

    func testSoundNames() throws {
        let ru = try bundle("ru")
        let en = try bundle("en")
        XCTAssertEqual(LabelMapper.displayName(for: "dog_bark", bundle: ru), "Лай собаки")
        XCTAssertEqual(LabelMapper.displayName(for: "loud_noise", bundle: ru), "Громкий звук")
        XCTAssertEqual(LabelMapper.displayName(for: "chuckle_chortle", bundle: en), "Chuckle")
        XCTAssertEqual(LabelMapper.displayName(for: "some_new_class", bundle: ru), "Some new class", "Unknown classes fall back to a readable form")
    }
}
