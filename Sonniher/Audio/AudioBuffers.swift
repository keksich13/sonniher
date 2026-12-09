import AVFoundation
import Accelerate

extension AVAudioPCMBuffer {
    /// A copy that owns its own memory (tap buffers may be reused by the engine).
    func deepCopy() -> AVAudioPCMBuffer? {
        guard let source = floatChannelData,
              let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength),
              let destination = copy.floatChannelData else { return nil }
        copy.frameLength = frameLength
        let channels = Int(format.channelCount)
        let floatSize = MemoryLayout<Float>.size
        if format.isInterleaved {
            memcpy(destination[0], source[0], Int(frameLength) * channels * floatSize)
        } else {
            for channel in 0..<channels {
                memcpy(destination[channel], source[channel], Int(frameLength) * floatSize)
            }
        }
        return copy
    }

    /// Loudness of the first channel in dBFS (0 is full scale, quiet rooms are around -60 to -50).
    func rmsLevel() -> Float {
        guard let data = floatChannelData, frameLength > 0 else { return -120 }
        var rms: Float = 0
        let stride = format.isInterleaved ? vDSP_Stride(format.channelCount) : 1
        vDSP_rmsqv(data[0], stride, &rms, vDSP_Length(frameLength))
        return 20 * log10(max(rms, 1e-6))
    }
}

/// Keeps the last few seconds of audio so a clip can start before the sound was recognized.
struct PCMRingBuffer {
    struct Item {
        let time: TimeInterval
        let duration: TimeInterval
        let buffer: AVAudioPCMBuffer
    }

    let capacity: TimeInterval
    private(set) var items: [Item] = []

    init(capacity: TimeInterval) {
        self.capacity = capacity
    }

    mutating func append(_ buffer: AVAudioPCMBuffer, at time: TimeInterval, duration: TimeInterval) {
        items.append(Item(time: time, duration: duration, buffer: buffer))
        let newest = time + duration
        while let first = items.first, newest - first.time > capacity {
            items.removeFirst()
        }
    }

    /// Buffers that end after `time`, oldest first.
    func buffers(endingAfter time: TimeInterval) -> [Item] {
        items.filter { $0.time + $0.duration > time }
    }

    mutating func removeAll() {
        items.removeAll()
    }
}

/// Writes one event's audio to a compressed AAC (.m4a) file.
final class ClipWriter {
    let url: URL
    private var file: AVAudioFile?
    private let sampleRate: Double
    private(set) var frames: AVAudioFramePosition = 0

    var duration: TimeInterval { Double(frames) / sampleRate }

    init(url: URL, format: AVAudioFormat) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        self.url = url
        self.sampleRate = format.sampleRate
        self.file = try AVAudioFile(
            forWriting: url,
            settings: settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        guard let file else { return }
        do {
            try file.write(from: buffer)
            frames += AVAudioFramePosition(buffer.frameLength)
        } catch {
            close()
        }
    }

    /// Finishes the file. AVAudioFile writes its header when released.
    func close() {
        file = nil
    }
}
