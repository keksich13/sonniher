import AVFoundation
import XCTest
@testable import Sonniher

/// Runs real audio through `AudioPipeline`: Apple's sound classifier, the event detector, clip files,
/// the timeline and the night's statistics. Only the microphone is replaced, by `ingest(_:)`.
@MainActor
final class PipelineEndToEndTests: XCTestCase {
    private static var cachedSpeech: [Float]?
    /// The pipeline only holds its delegate weakly.
    private var retained: [PipelineOutput] = []

    // MARK: - Tests

    func testSpeechBecomesASleepTalkEventWithAPlayableClip() async throws {
        let speech = try await speechSamples()
        var audio = TestAudio.roomTone(seconds: 8 + TestAudio.seconds(speech) + 12)
        TestAudio.mix(speech, into: &audio, at: 8)
        let speechEnd = 8 + TestAudio.seconds(speech)

        let (output, folder) = try await run(audio)

        XCTAssertEqual(output.events.count, 1, "One stretch of talking should be one event: \(describe(output.events))")
        let event = try XCTUnwrap(output.events.first)
        XCTAssertEqual(event.category, .talking)
        XCTAssertTrue(LabelMapper.talking.contains(event.topLabel), "Unexpected label \(event.topLabel)")
        XCTAssertEqual(event.start.timeIntervalSince(TestAudio.origin), 8, accuracy: 1.0, "The event should start when the talking starts")
        XCTAssertGreaterThan(event.end.timeIntervalSince(TestAudio.origin), speechEnd - 1.5)
        XCTAssertGreaterThan(event.peakLevel, 25, "Talking at about -20 dBFS in a -60 dBFS room")
        XCTAssertGreaterThan(event.confidence, 0.4)
        XCTAssertEqual(output.eventStarts.count, 1)

        // The clip: AAC on disk, starts about 3 s before the sound, plays in AVAudioPlayer.
        let name = try XCTUnwrap(event.clipFileName, "A clip should be saved for sleep talk")
        let url = folder.appendingPathComponent(name)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(event.clipLeadIn, 3, accuracy: 0.4, "The clip should include about 3 s of audio before the sound")
        XCTAssertGreaterThan(event.clipDuration, TestAudio.seconds(speech))
        XCTAssertLessThanOrEqual(event.clipDuration, 30.2)
        let player = try AVAudioPlayer(contentsOf: url)
        XCTAssertEqual(player.duration, event.clipDuration, accuracy: 0.5)
        let bytes = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
        print(String(format: "Clip size: %.1f s, %d bytes, %.1f KB per second", event.clipDuration, bytes,
                     Double(bytes) / 1024 / event.clipDuration))
        let file = try AVAudioFile(forReading: url)
        XCTAssertEqual(file.fileFormat.sampleRate, TestAudio.sampleRate)
        XCTAssertGreaterThan(file.length, AVAudioFramePosition(TestAudio.seconds(speech) * TestAudio.sampleRate))

        // Statistics and the minute-by-minute timeline.
        let stats = try XCTUnwrap(output.stats)
        XCTAssertEqual(stats.listeningSeconds, TestAudio.seconds(audio), accuracy: 0.2)
        XCTAssertGreaterThan(stats.categorySeconds["talking"] ?? 0, 1)
        XCTAssertNil(stats.categorySeconds["snoring"])
        XCTAssertEqual(stats.weightedSnoreMinutes, 0)
        let noiseFloor = try XCTUnwrap(stats.noiseFloor)
        XCTAssertEqual(noiseFloor, -60, accuracy: 3, "The background should be learned as about -60 dBFS")
        XCTAssertEqual(output.bins.count, 1, "Under a minute of audio is one timeline bin")
        XCTAssertEqual(output.bins.first?.dominantCategory, .talking)
        XCTAssertGreaterThan(output.bins.first?.peakLevel ?? 0, 25)
        XCTAssertGreaterThan(output.armedReadings, 0)
        XCTAssertEqual(output.unarmedReadings, 0)
    }

    func testAQuietRoomProducesNoEvents() async throws {
        let audio = TestAudio.roomTone(seconds: 45)
        let (output, folder) = try await run(audio)

        XCTAssertEqual(output.events, [], "Nothing should be detected in a quiet room: \(describe(output.events))")
        XCTAssertEqual(output.eventStarts, [])
        XCTAssertEqual(try clipFiles(in: folder), [])
        let stats = try XCTUnwrap(output.stats)
        XCTAssertEqual(stats.listeningSeconds, 45, accuracy: 0.2)
        XCTAssertEqual(stats.categorySeconds, [:])
        XCTAssertEqual(output.bins.count, 1)
        XCTAssertLessThan(output.bins.first?.peakLevel ?? 99, 3)
        XCTAssertNil(output.bins.first?.dominantCategory)
    }

    func testKnockingIsOtherNoise() async throws {
        var audio = TestAudio.roomTone(seconds: 20)
        TestAudio.mix(TestAudio.knocks(), into: &audio, at: 10)

        let (output, folder) = try await run(audio)

        XCTAssertEqual(output.events.count, 1, "Three knocks should be one event: \(describe(output.events))")
        let event = try XCTUnwrap(output.events.first)
        XCTAssertEqual(event.category, .other)
        XCTAssertFalse(LabelMapper.background.contains(event.topLabel), "A background class must not name a sound: \(event.topLabel)")
        XCTAssertFalse(LabelMapper.displayName(for: event.topLabel).isEmpty)
        XCTAssertEqual(event.start.timeIntervalSince(TestAudio.origin), 10, accuracy: 0.5)
        XCTAssertGreaterThan(event.peakLevel, 30)
        XCTAssertNotNil(event.clipFileName)
        XCTAssertEqual(try clipFiles(in: folder).count, 1)
        print("Knocking was labeled \(event.topLabel) (\(LabelMapper.displayName(for: event.topLabel)))")
    }

    func testClipsAreOnlyKeptForChosenSounds() async throws {
        let speech = try await speechSamples()
        var audio = TestAudio.roomTone(seconds: 6 + TestAudio.seconds(speech) + 10)
        TestAudio.mix(speech, into: &audio, at: 6)
        var settings = TestAudio.settings()
        settings.keepClips = [.snoring, .coughing]

        let (output, folder) = try await run(audio, settings: settings)

        let event = try XCTUnwrap(output.events.first { $0.category == .talking }, "Talking is still detected and counted")
        XCTAssertNil(event.clipFileName)
        XCTAssertEqual(event.clipDuration, 0)
        XCTAssertEqual(try clipFiles(in: folder), [], "No audio should stay on disk for sounds without clips")
    }

    func testLongClipsStopAtTheMaximumLength() async throws {
        let speech = try await speechSamples()
        var audio = TestAudio.roomTone(seconds: 4 + TestAudio.seconds(speech) + 10)
        TestAudio.mix(speech, into: &audio, at: 4)
        var settings = TestAudio.settings()
        settings.maxClipSeconds = 5

        let (output, folder) = try await run(audio, settings: settings)

        let event = try XCTUnwrap(output.events.first)
        XCTAssertGreaterThan(event.duration, 5, "The event itself is not shortened")
        XCTAssertLessThanOrEqual(event.clipDuration, 5.1)
        XCTAssertGreaterThanOrEqual(event.clipDuration, 4.9)
        let url = folder.appendingPathComponent(try XCTUnwrap(event.clipFileName))
        XCTAssertEqual(try AVAudioPlayer(contentsOf: url).duration, 5, accuracy: 0.3)
    }

    func testNothingIsDetectedDuringTheStartDelay() async throws {
        let speech = try await speechSamples()
        let delay = 8 + TestAudio.seconds(speech) + 6
        var audio = TestAudio.roomTone(seconds: delay + 15)
        TestAudio.mix(speech, into: &audio, at: 8)
        var settings = TestAudio.settings()
        settings.startDelay = delay

        let (output, folder) = try await run(audio, settings: settings)

        XCTAssertEqual(output.events, [], "Talking before detection starts must be ignored: \(describe(output.events))")
        XCTAssertEqual(try clipFiles(in: folder), [])
        let stats = try XCTUnwrap(output.stats)
        XCTAssertEqual(stats.listeningSeconds, 15, accuracy: 0.3, "Only time after the delay counts as listening")
        XCTAssertNil(stats.categorySeconds["talking"])
        XCTAssertGreaterThan(output.unarmedReadings, 0)
        XCTAssertGreaterThan(output.armedReadings, 0)
    }

    func testAutoStopIsReported() async throws {
        var settings = TestAudio.settings()
        settings.autoStopAfter = 10
        let (output, _) = try await run(TestAudio.roomTone(seconds: 14), settings: settings)
        XCTAssertTrue(output.reachedAutoStop)

        let (untimed, _) = try await run(TestAudio.roomTone(seconds: 14))
        XCTAssertFalse(untimed.reachedAutoStop)
    }

    func testLowSensitivityIgnoresQuietTalkingThatHighSensitivityHears() async throws {
        let speech = try await speechSamples()
        // The loudest moment of the talking, mixed with the room, is about 6 dB above the room.
        let quiet = TestAudio.scaled(speech, peakBufferLevel: -55)
        var audio = TestAudio.roomTone(seconds: 10 + TestAudio.seconds(quiet) + 10)
        TestAudio.mix(quiet, into: &audio, at: 10)

        var low = TestAudio.settings()
        low.sensitivity = .low
        let (lowOutput, _) = try await run(audio, settings: low)
        XCTAssertEqual(lowOutput.events, [], "Low sensitivity needs 8 dB above the room: \(describe(lowOutput.events))")

        var high = TestAudio.settings()
        high.sensitivity = .high
        let (highOutput, _) = try await run(audio, settings: high)
        XCTAssertEqual(highOutput.events.map(\.category), [.talking], "High sensitivity should hear quiet talking: \(describe(highOutput.events))")
    }

    func testListeningResumesOnTheSameClockAfterAPause() async throws {
        let speech = try await speechSamples()
        let (pipeline, output, folder) = try makePipeline()
        feed(TestAudio.roomTone(seconds: 10), to: pipeline)
        pipeline.pause() // as during a phone call
        try pipeline.startOffline(format: TestAudio.format)
        var afterCall = TestAudio.roomTone(seconds: 4 + TestAudio.seconds(speech) + 8, seed: 9)
        TestAudio.mix(speech, into: &afterCall, at: 4)
        feed(afterCall, to: pipeline)
        await finish(pipeline)

        XCTAssertEqual(output.events.map(\.category), [.talking], describe(output.events))
        let event = try XCTUnwrap(output.events.first)
        XCTAssertEqual(event.start.timeIntervalSince(TestAudio.origin), 14, accuracy: 1, "Times continue after the pause")
        XCTAssertNotNil(event.clipFileName)
        XCTAssertEqual(try clipFiles(in: folder).count, 1)
        XCTAssertEqual(try XCTUnwrap(output.stats).listeningSeconds, 10 + TestAudio.seconds(afterCall), accuracy: 0.3)
    }

    /// Ten minutes of a quiet room with a few words every two minutes: separate events, one timeline bin per minute,
    /// and how much faster than real time the whole chain runs.
    func testTenMinutesWithTalkingEveryTwoMinutes() async throws {
        let speech = try await speechSamples()
        let rate = Int(TestAudio.sampleRate)
        let total = 10 * 60 * rate
        let talkingStarts = [60, 180, 300, 420, 540].map { $0 * rate }
        var noise = NoiseSource(seed: 3)
        let (pipeline, output, folder) = try makePipeline()

        var processing: CFTimeInterval = 0
        var position = 0
        while position < total {
            let count = min(4096, total - position)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: TestAudio.format, frameCapacity: AVAudioFrameCount(count)))
            buffer.frameLength = AVAudioFrameCount(count)
            let channel = try XCTUnwrap(buffer.floatChannelData?[0])
            let talking = talkingStarts.last { $0 < position + count }
            for index in 0..<count {
                let sample = position + index
                var value = noise.next() * 0.0017
                if let start = talking, sample >= start, sample - start < speech.count {
                    value += speech[sample - start]
                }
                channel[index] = value
            }
            let before = CFAbsoluteTimeGetCurrent()
            pipeline.ingest(buffer)
            processing += CFAbsoluteTimeGetCurrent() - before
            position += count
        }
        await finish(pipeline)
        print(String(format: "Processed 10 minutes of audio in %.1f s of processing (%.0fx real time, Debug build in the simulator)",
                     processing, 600 / processing))

        XCTAssertEqual(output.events.count, 5, describe(output.events))
        XCTAssertEqual(Set(output.events.map(\.category)), [.talking])
        let starts = output.events.map { $0.start.timeIntervalSince(TestAudio.origin) }
        for (found, expected) in zip(starts, [60.0, 180, 300, 420, 540]) {
            XCTAssertEqual(found, expected, accuracy: 1)
        }
        XCTAssertEqual(try clipFiles(in: folder).count, 5)
        XCTAssertEqual(output.bins.count, 10)
        XCTAssertEqual(output.bins.map(\.dominantCategory), [nil, .talking, nil, .talking, nil, .talking, nil, .talking, nil, .talking])
        let stats = try XCTUnwrap(output.stats)
        XCTAssertEqual(stats.listeningSeconds, 600, accuracy: 0.5)
        XCTAssertEqual(stats.categorySeconds.keys.sorted(), ["talking"])
    }

    // MARK: - Running the pipeline

    private func makePipeline(settings: DetectionSettings = TestAudio.settings()) throws -> (AudioPipeline, PipelineOutput, URL) {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("PipelineTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let pipeline = AudioPipeline(directory: folder, origin: TestAudio.origin, settings: settings)
        let output = PipelineOutput()
        pipeline.delegate = output
        retained.append(output)
        try pipeline.startOffline(format: TestAudio.format)
        return (pipeline, output, folder)
    }

    private func feed(_ samples: [Float], to pipeline: AudioPipeline) {
        for buffer in TestAudio.buffers(samples) {
            pipeline.ingest(buffer)
        }
    }

    private func finish(_ pipeline: AudioPipeline) async {
        pipeline.finishOfflineInput()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            pipeline.stop { continuation.resume() }
        }
    }

    private func run(_ samples: [Float], settings: DetectionSettings = TestAudio.settings()) async throws -> (PipelineOutput, URL) {
        let (pipeline, output, folder) = try makePipeline(settings: settings)
        feed(samples, to: pipeline)
        await finish(pipeline)
        return (output, folder)
    }

    private func clipFiles(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".m4a") }
    }

    private func describe(_ events: [SoundEvent]) -> String {
        events.map { event in
            let start = event.start.timeIntervalSince(TestAudio.origin)
            return String(format: "%@/%@ at %.1fs for %.1fs, +%.0f dB, %.2f", event.category.rawValue, event.topLabel,
                          start, event.duration, event.peakLevel, event.confidence)
        }
        .joined(separator: "; ")
    }

    /// A few sentences from the system's speech synthesizer at 48 kHz, peaking around -6 dBFS.
    private func speechSamples() async throws -> [Float] {
        if let cached = Self.cachedSpeech { return cached }
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: "I told you the train leaves at seven. No, not that one. Wait for me by the window, I will bring the map.")
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        let collector = BufferCollector()
        synthesizer.write(utterance) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 {
                collector.finish()
            } else {
                collector.append(pcm)
            }
        }
        // The simulator doesn't always send the empty buffer that marks the end, so also stop once audio stops coming.
        var lastCount = -1
        var unchangedSince = Date()
        let deadline = Date().addingTimeInterval(30)
        while !collector.isFinished, Date() < deadline {
            let count = collector.buffers.count
            if count != lastCount {
                lastCount = count
                unchangedSince = Date()
            } else if count > 0, Date().timeIntervalSince(unchangedSince) > 2 {
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        withExtendedLifetime(synthesizer) {}
        let buffers = collector.buffers
        guard !buffers.isEmpty else {
            throw XCTSkip("The speech synthesizer produced no audio on this machine.")
        }
        let converted = try TestAudio.convert(buffers)
        guard TestAudio.peakBufferLevel(converted) > -40 else {
            throw XCTSkip("The speech synthesizer produced silence on this machine.")
        }
        let speech = TestAudio.scaled(TestAudio.trimmed(converted), peak: 0.5)
        Self.cachedSpeech = speech
        print(String(format: "Synthesized %.1f s of speech", TestAudio.seconds(speech)))
        return speech
    }
}

/// Collects what an AudioPipeline reports.
@MainActor
private final class PipelineOutput: AudioPipelineDelegate {
    var events: [SoundEvent] = []
    var bins: [TimelineBin] = []
    var stats: PipelineStats?
    var eventStarts: [Date] = []
    var reachedAutoStop = false
    var armedReadings = 0
    var unarmedReadings = 0

    func pipeline(_ pipeline: AudioPipeline, didMeasureLevel aboveFloor: Float, armed: Bool) {
        if armed { armedReadings += 1 } else { unarmedReadings += 1 }
    }

    func pipeline(_ pipeline: AudioPipeline, didStartEventAt date: Date) { eventStarts.append(date) }
    func pipeline(_ pipeline: AudioPipeline, didFinish event: SoundEvent) { events.append(event) }
    func pipeline(_ pipeline: AudioPipeline, didFinish bin: TimelineBin) { bins.append(bin) }
    func pipeline(_ pipeline: AudioPipeline, didUpdate stats: PipelineStats) { self.stats = stats }
    func pipelineReachedAutoStop(_ pipeline: AudioPipeline) { reachedAutoStop = true }
}

/// Gathers buffers from the speech synthesizer's callback thread.
private final class BufferCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var collected: [AVAudioPCMBuffer] = []
    private var finished = false

    func finish() {
        lock.lock()
        finished = true
        lock.unlock()
    }

    var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return }
        copy.frameLength = buffer.frameLength
        let source = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: buffer.audioBufferList))
        let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, target) {
            if let data = from.mData, let destination = to.mData {
                memcpy(destination, data, Int(min(from.mDataByteSize, to.mDataByteSize)))
            }
        }
        lock.lock()
        collected.append(copy)
        lock.unlock()
    }

    var buffers: [AVAudioPCMBuffer] {
        lock.lock()
        defer { lock.unlock() }
        return collected
    }
}

/// Builds microphone-like test audio: 48 kHz mono Float32.
enum TestAudio {
    static let sampleRate = 48_000.0
    static let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    static let origin = Date(timeIntervalSince1970: 1_765_000_000)

    static func settings() -> DetectionSettings {
        DetectionSettings(settings: AppSettings(), startDelayMinutes: 0)
    }

    static func seconds(_ samples: [Float]) -> Double {
        Double(samples.count) / sampleRate
    }

    /// A quiet bedroom: white noise at about -60 dBFS.
    static func roomTone(seconds: Double, seed: UInt64 = 42) -> [Float] {
        var noise = NoiseSource(seed: seed)
        return (0..<Int(seconds * sampleRate)).map { _ in noise.next() * 0.0017 }
    }

    /// Three knocks on a door: short decaying bursts a quarter second apart.
    static func knocks() -> [Float] {
        var samples = [Float](repeating: 0, count: Int(1.0 * sampleRate))
        let noise = roomTone(seconds: 0.1, seed: 7).map { $0 / 0.0017 }
        for knock in 0..<3 {
            let offset = Int(Double(knock) * 0.25 * sampleRate)
            for index in 0..<noise.count {
                let decay = Float(exp(-Double(index) / (0.012 * sampleRate)))
                let thump = Float(sin(2 * Double.pi * 140 * Double(index) / sampleRate))
                samples[offset + index] += 0.6 * decay * (0.6 * noise[index] + 0.4 * thump)
            }
        }
        return samples
    }

    static func mix(_ sound: [Float], into base: inout [Float], at seconds: Double) {
        let offset = Int(seconds * sampleRate)
        for index in sound.indices where offset + index < base.count {
            base[offset + index] += sound[index]
        }
    }

    static func scaled(_ samples: [Float], peak: Float) -> [Float] {
        let current = samples.map(abs).max() ?? 0
        guard current > 0 else { return samples }
        return samples.map { $0 * peak / current }
    }

    /// Scales the sound so its loudest 4096-sample stretch (what the pipeline measures) has this RMS level.
    static func scaled(_ samples: [Float], peakBufferLevel: Float) -> [Float] {
        let current = TestAudio.peakBufferLevel(samples)
        let gain = Float(pow(10, Double(peakBufferLevel - current) / 20))
        return samples.map { $0 * gain }
    }

    static func peakBufferLevel(_ samples: [Float]) -> Float {
        stride(from: 0, to: samples.count, by: 4096).map { start -> Float in
            let chunk = samples[start..<min(start + 4096, samples.count)]
            let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(chunk.count))
            return 20 * log10(max(rms, 1e-6))
        }
        .max() ?? -120
    }

    /// Removes leading and trailing silence.
    static func trimmed(_ samples: [Float]) -> [Float] {
        let threshold: Float = 0.01
        guard let first = samples.firstIndex(where: { abs($0) > threshold }),
              let last = samples.lastIndex(where: { abs($0) > threshold }) else { return samples }
        return Array(samples[first...last])
    }

    static func buffers(_ samples: [Float], size: Int = 4096) -> [AVAudioPCMBuffer] {
        stride(from: 0, to: samples.count, by: size).compactMap { start in
            let count = min(size, samples.count - start)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
                  let channel = buffer.floatChannelData?[0] else { return nil }
            buffer.frameLength = AVAudioFrameCount(count)
            samples.withUnsafeBufferPointer { source in
                channel.update(from: source.baseAddress! + start, count: count)
            }
            return buffer
        }
    }

    /// Converts synthesizer output (any rate, Int16 or Float32) to 48 kHz mono Float32.
    static func convert(_ input: [AVAudioPCMBuffer]) throws -> [Float] {
        guard let first = input.first else { return [] }
        guard let converter = AVAudioConverter(from: first.format, to: format) else {
            throw NSError(domain: "TestAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "No converter from \(first.format)"])
        }
        var output: [Float] = []
        var next = 0
        while true {
            guard let chunk = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_384) else { break }
            var error: NSError?
            let status = converter.convert(to: chunk, error: &error) { _, inputStatus in
                guard next < input.count else {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                inputStatus.pointee = .haveData
                next += 1
                return input[next - 1]
            }
            if let error { throw error }
            if let channel = chunk.floatChannelData?[0], chunk.frameLength > 0 {
                output.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(chunk.frameLength)))
            }
            if status != .haveData { break }
        }
        return output
    }
}

/// Repeatable white noise between -1 and 1.
struct NoiseSource {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state % 1_000_000) / 500_000 - 1
    }
}
