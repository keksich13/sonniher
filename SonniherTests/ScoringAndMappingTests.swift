import XCTest
@testable import Sonniher

final class SnoreScoreTests: XCTestCase {
    func testNoSnoringIsZero() {
        XCTAssertEqual(SnoreScore.score(weightedSnoreMinutes: 0, listeningSeconds: 8 * 3600), 0)
    }

    func testLoudSnoringAllNightIsHundred() {
        XCTAssertEqual(SnoreScore.score(weightedSnoreMinutes: 8 * 60 * 3, listeningSeconds: 8 * 3600), 100)
    }

    func testHalfAnHourOfQuietSnoringPerHour() {
        XCTAssertEqual(SnoreScore.score(weightedSnoreMinutes: 30, listeningSeconds: 3600), 17)
    }

    func testTooShortNightScoresZero() {
        XCTAssertEqual(SnoreScore.score(weightedSnoreMinutes: 1, listeningSeconds: 30), 0)
    }

    func testIntensityWeights() {
        XCTAssertEqual(SnoreScore.intensityWeight(levelAboveFloor: 5), 1)
        XCTAssertEqual(SnoreScore.intensityWeight(levelAboveFloor: 15), 2)
        XCTAssertEqual(SnoreScore.intensityWeight(levelAboveFloor: 25), 3)
    }
}

final class LabelMapperTests: XCTestCase {
    func testMapsSleepSounds() {
        XCTAssertEqual(LabelMapper.category(for: "snoring"), .snoring)
        XCTAssertEqual(LabelMapper.category(for: "speech"), .talking)
        XCTAssertEqual(LabelMapper.category(for: "whispering"), .talking)
        XCTAssertEqual(LabelMapper.category(for: "cough"), .coughing)
        XCTAssertEqual(LabelMapper.category(for: "sneeze"), .coughing)
        XCTAssertEqual(LabelMapper.category(for: "gasp"), .breathing)
        XCTAssertNil(LabelMapper.category(for: "dog_bark"))
        XCTAssertNil(LabelMapper.category(for: "door"))
    }

    func testDisplayNames() {
        XCTAssertEqual(LabelMapper.displayName(for: "dog_bark"), "Dog bark")
        XCTAssertEqual(LabelMapper.displayName(for: "snoring"), "Snoring")
        XCTAssertEqual(LabelMapper.displayName(for: LabelMapper.loudNoiseLabel), "Loud noise")
    }
}

final class NoiseFloorTrackerTests: XCTestCase {
    func testFallsFastAndRisesSlowly() throws {
        var tracker = NoiseFloorTracker()
        tracker.update(level: -40, dt: 0.1)
        XCTAssertEqual(try XCTUnwrap(tracker.floor), -40, accuracy: 0.001)

        for _ in 0..<20 { tracker.update(level: -60, dt: 0.1) }
        XCTAssertLessThan(try XCTUnwrap(tracker.floor), -59)

        for _ in 0..<50 { tracker.update(level: -30, dt: 0.1) }
        XCTAssertLessThan(try XCTUnwrap(tracker.floor), -55, "Five seconds of a loud sound must not become the new background")
        XCTAssertEqual(tracker.levelAboveFloor(-30), 30, accuracy: 5)
    }
}

final class TimelineAccumulatorTests: XCTestCase {
    func testClosesABinEveryMinute() throws {
        var timeline = TimelineAccumulator()
        for second in 1...59 {
            XCTAssertNil(timeline.ingest(time: Double(second), aboveFloor: second == 30 ? 20 : 2))
        }
        timeline.add(category: .snoring, seconds: 12)
        let bin = try XCTUnwrap(timeline.ingest(time: 61, aboveFloor: 1))
        XCTAssertEqual(bin.minute, 0)
        XCTAssertEqual(bin.peak, 20)
        XCTAssertEqual(bin.seconds[.snoring], 12)
        XCTAssertEqual(timeline.flush()?.minute, 1)
    }
}

final class SessionModelTests: XCTestCase {
    private func event(_ category: SoundCategory, at offset: TimeInterval, from start: Date) -> SoundEvent {
        SoundEvent(id: UUID(), category: category, detectedCategory: category, topLabel: category.rawValue,
                   start: start.addingTimeInterval(offset), duration: 4, peakLevel: 12, confidence: 0.8,
                   clipFileName: nil, clipLeadIn: 0, clipDuration: 0, isFavorite: false)
    }

    func testCodableRoundTrip() throws {
        let start = Date(timeIntervalSince1970: 1_765_000_000)
        var night = SleepSession(start: start, startDelayMinutes: 20, sensitivity: .high, factors: ["alcohol"])
        night.events = [event(.snoring, at: 600, from: start), event(.talking, at: 900, from: start)]
        night.timeline = [TimelineBin(start: start, peakLevel: 14, meanLevel: 3, seconds: ["snoring": 20])]
        night.categorySeconds = ["snoring": 20]
        night.end = start.addingTimeInterval(8 * 3600)

        let data = try JSONEncoder().encode(night)
        let decoded = try JSONDecoder().decode(SleepSession.self, from: data)
        XCTAssertEqual(decoded, night)
        XCTAssertEqual(decoded.count(of: .snoring), 1)
        XCTAssertEqual(decoded.timeline.first?.dominantCategory, .snoring)
    }

    func testRelabeledFlag() {
        let start = Date()
        var item = event(.talking, at: 0, from: start)
        XCTAssertFalse(item.wasRelabeled)
        item.category = .other
        XCTAssertTrue(item.wasRelabeled)
    }

    func testNightAfterMidnightBelongsToPreviousEvening() {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 10
        components.hour = 1
        let afterMidnight = Calendar.current.date(from: components)!
        let night = SleepSession(start: afterMidnight, startDelayMinutes: 0, sensitivity: .medium, factors: [])
        XCTAssertEqual(Calendar.current.component(.day, from: night.nightOf), 9)
    }

    func testFactorImpacts() throws {
        func night(score weighted: Double, factors: [String]) -> SleepSession {
            var night = SleepSession(startDelayMinutes: 0, sensitivity: .medium, factors: factors)
            night.listeningSeconds = 3600
            night.weightedSnoreMinutes = weighted
            night.end = night.start.addingTimeInterval(3600)
            return night
        }
        let nights = [
            night(score: 90, factors: ["alcohol"]),   // 50
            night(score: 90, factors: ["alcohol"]),   // 50
            night(score: 18, factors: []),            // 10
            night(score: 18, factors: ["nasal_strip"]), // 10
        ]
        let impacts = TrendStats.factorImpacts(nights)
        let alcohol = try XCTUnwrap(impacts.first { $0.factor.id == "alcohol" })
        XCTAssertEqual(alcohol.nightsWith, 2)
        XCTAssertEqual(alcohol.averageWith, 50, accuracy: 0.01)
        XCTAssertEqual(alcohol.averageWithout, 10, accuracy: 0.01)
        XCTAssertEqual(impacts.first?.factor.id, "alcohol")
        XCTAssertNil(impacts.first { $0.factor.id == "mouthguard" })
    }

    func testCSVExport() {
        let start = Date(timeIntervalSince1970: 1_765_000_000)
        var night = SleepSession(start: start, startDelayMinutes: 0, sensitivity: .medium, factors: [])
        night.events = [event(.snoring, at: 60, from: start)]
        let text = EventsCSV(sessions: [night], fileName: "test.csv").text()
        let lines = text.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("night_start,event_start,label"))
        XCTAssertTrue(lines[1].contains(",Snoring,Snoring,Snoring,4.0,12,0.80,no,"))
        XCTAssertEqual(EventsCSV.escape("Cough, sneeze"), "\"Cough, sneeze\"")
    }
}

final class AppBundleTests: XCTestCase {
    /// App Store Connect rejects uploads that use UserDefaults without a privacy manifest.
    func testPrivacyManifestIsBundled() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
    }

    func testInfoPlistHasMicrophoneAndBackgroundAudio() {
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertNotNil(info["NSMicrophoneUsageDescription"])
        XCTAssertEqual(info["UIBackgroundModes"] as? [String], ["audio"])
        XCTAssertEqual(info["ITSAppUsesNonExemptEncryption"] as? Bool, false)
    }
}
