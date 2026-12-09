import XCTest
@testable import Sonniher

/// Drives an EventDetector with synthetic audio: a loudness reading every 0.1 s and a classifier result every 0.5 s
/// (1 s windows with 50% overlap), the same cadence the app uses.
private final class Feed {
    let detector: EventDetector
    private(set) var outputs: [EventDetector.Output] = []
    private var step = 0

    init(sensitivity: Sensitivity = .medium) {
        detector = EventDetector(config: EventDetector.Config(sensitivity: sensitivity))
    }

    var now: TimeInterval { Double(step) / 10 }

    func run(seconds: Double, level: Float, labels: [(String, Double)]) {
        let steps = Int((seconds * 10).rounded())
        for _ in 0..<steps {
            step += 1
            let time = Double(step) / 10
            outputs += detector.ingestLevel(time: time, level: level, duration: 0.1)
            if step % 5 == 0 {
                let items = labels.map { (identifier: $0.0, confidence: $0.1) }
                outputs += detector.ingestClassification(time: time, window: 1, hop: 0.5, classifications: items)
            }
        }
    }

    func flush() {
        outputs += detector.flush(time: now)
    }

    var ended: [EventDetector.Detected] {
        outputs.compactMap { output in
            if case let .ended(detected) = output { return detected }
            return nil
        }
    }

    var startedCount: Int {
        outputs.filter { output in
            if case .started = output { return true }
            return false
        }.count
    }
}

private let quiet: Float = -60
private let silence = [("silence", 0.95)]

final class EventDetectorTests: XCTestCase {
    func testQuietRoomProducesNoEvents() {
        let feed = Feed()
        feed.run(seconds: 60, level: quiet, labels: silence)
        feed.flush()
        XCTAssertTrue(feed.outputs.isEmpty)
        XCTAssertEqual(feed.detector.categorySeconds[.snoring, default: 0], 0)
    }

    func testSnoringEpisodeBecomesOneLabeledEvent() throws {
        let feed = Feed()
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.run(seconds: 6, level: -45, labels: [("snoring", 0.9), ("breathing", 0.3)])
        feed.run(seconds: 15, level: quiet, labels: silence)

        XCTAssertEqual(feed.startedCount, 1)
        let event = try XCTUnwrap(feed.ended.first)
        XCTAssertEqual(feed.ended.count, 1)
        XCTAssertEqual(event.category, .snoring)
        XCTAssertEqual(event.topLabel, "snoring")
        XCTAssertEqual(event.start, 9.5, accuracy: 0.6)
        XCTAssertEqual(event.duration, 6.5, accuracy: 1.0)
        XCTAssertGreaterThan(event.peakLevel, 10)
        XCTAssertEqual(feed.detector.categorySeconds[.snoring, default: 0], 6, accuracy: 1)
        XCTAssertGreaterThan(feed.detector.weightedSnoreMinutes, 0)
    }

    func testShortPausesKeepSnoringInOneEvent() {
        let feed = Feed()
        feed.run(seconds: 5, level: quiet, labels: silence)
        for _ in 0..<4 {
            feed.run(seconds: 2, level: -45, labels: [("snoring", 0.85)])
            feed.run(seconds: 3, level: quiet, labels: silence)
        }
        feed.run(seconds: 15, level: quiet, labels: silence)

        XCTAssertEqual(feed.ended.count, 1)
        XCTAssertEqual(feed.ended.first?.category, .snoring)
    }

    func testLongPausesSplitEvents() {
        let feed = Feed()
        feed.run(seconds: 5, level: quiet, labels: silence)
        feed.run(seconds: 3, level: -45, labels: [("snoring", 0.85)])
        feed.run(seconds: 14, level: quiet, labels: silence)
        feed.run(seconds: 3, level: -45, labels: [("snoring", 0.85)])
        feed.run(seconds: 14, level: quiet, labels: silence)

        XCTAssertEqual(feed.ended.count, 2)
        XCTAssertTrue(feed.ended.allSatisfy { $0.category == .snoring })
    }

    func testLoudUnlabeledSoundIsOtherNoiseWithItsName() throws {
        let feed = Feed()
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.run(seconds: 1, level: -30, labels: [("dog_bark", 0.8), ("dog", 0.7)])
        feed.run(seconds: 10, level: quiet, labels: silence)

        let event = try XCTUnwrap(feed.ended.first)
        XCTAssertEqual(feed.ended.count, 1)
        XCTAssertEqual(event.category, .other)
        XCTAssertEqual(event.topLabel, "dog_bark")
        XCTAssertEqual(LabelMapper.displayName(for: event.topLabel), "Dog bark")
    }

    func testQuietSpeechIsSleepTalk() throws {
        let feed = Feed()
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.run(seconds: 3, level: -52, labels: [("speech", 0.8), ("whispering", 0.4)])
        feed.run(seconds: 10, level: quiet, labels: silence)

        let event = try XCTUnwrap(feed.ended.first)
        XCTAssertEqual(event.category, .talking)
        XCTAssertEqual(event.topLabel, "speech")
    }

    func testBreathingNeedsMoreConfidenceThanTalking() throws {
        let feed = Feed()
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.run(seconds: 3, level: -50, labels: [("breathing", 0.65), ("speech", 0.62)])
        feed.run(seconds: 10, level: quiet, labels: silence)

        let event = try XCTUnwrap(feed.ended.first)
        XCTAssertEqual(event.category, .talking)
        XCTAssertEqual(feed.detector.categorySeconds[.breathing, default: 0], 0)
    }

    func testLabelsBelowLoudnessGateAreIgnored() {
        let feed = Feed()
        feed.run(seconds: 10, level: quiet, labels: silence)
        // Classifier is confident, but the sound is barely above the room (2 dB < 5 dB gate).
        feed.run(seconds: 5, level: -58, labels: [("speech", 0.9)])
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.flush()

        XCTAssertTrue(feed.ended.isEmpty)
    }

    func testNothingIsDetectedWhileNotArmed() {
        let feed = Feed()
        feed.detector.isArmed = false
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.run(seconds: 6, level: -45, labels: [("snoring", 0.9)])
        feed.run(seconds: 2, level: -25, labels: [("door", 0.9)])
        feed.run(seconds: 15, level: quiet, labels: silence)
        feed.flush()

        XCTAssertTrue(feed.outputs.isEmpty)
        XCTAssertEqual(feed.detector.categorySeconds[.snoring, default: 0], 0)
    }

    func testLowSensitivityIgnoresWhatHighSensitivityCatches() {
        let low = Feed(sensitivity: .low)
        let high = Feed(sensitivity: .high)
        for feed in [low, high] {
            feed.run(seconds: 10, level: quiet, labels: silence)
            feed.run(seconds: 3, level: -54, labels: [("speech", 0.55)])
            feed.run(seconds: 10, level: quiet, labels: silence)
            feed.flush()
        }
        XCTAssertTrue(low.ended.isEmpty)
        XCTAssertEqual(high.ended.count, 1)
    }

    func testVeryLongSnoringIsSplitButFullyCounted() {
        let feed = Feed()
        feed.run(seconds: 5, level: quiet, labels: silence)
        // 12 minutes of breath-by-breath snoring.
        for _ in 0..<(12 * 60 / 4) {
            feed.run(seconds: 1.5, level: -42, labels: [("snoring", 0.9)])
            feed.run(seconds: 2.5, level: quiet, labels: [("snoring", 0.9)])
        }
        feed.run(seconds: 20, level: quiet, labels: silence)

        XCTAssertGreaterThanOrEqual(feed.ended.count, 2)
        XCTAssertTrue(feed.ended.allSatisfy { $0.category == .snoring })
        XCTAssertTrue(feed.ended.allSatisfy { $0.duration <= 600.5 })
        XCTAssertGreaterThan(feed.detector.categorySeconds[.snoring, default: 0], 7 * 60)
    }

    func testFlushClosesOpenEvent() {
        let feed = Feed()
        feed.run(seconds: 10, level: quiet, labels: silence)
        feed.run(seconds: 3, level: -45, labels: [("cough", 0.9)])
        XCTAssertTrue(feed.detector.hasActiveEvent)
        feed.flush()
        XCTAssertFalse(feed.detector.hasActiveEvent)
        XCTAssertEqual(feed.ended.first?.category, .coughing)
    }
}
