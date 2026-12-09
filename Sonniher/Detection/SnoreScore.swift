import Foundation

/// Snore Score from 0 (no snoring) to 100 (loud snoring the whole night).
///
/// Each second of snoring counts 1x when quiet (under 10 dB above the room), 2x when medium (10-20 dB)
/// and 3x when loud (over 20 dB). The weighted snoring minutes per hour of listening are scaled so that
/// 60 loud minutes per hour equals 100.
enum SnoreScore {
    static func intensityWeight(levelAboveFloor: Float) -> Double {
        switch levelAboveFloor {
        case ..<10: return 1
        case ..<20: return 2
        default: return 3
        }
    }

    static func score(weightedSnoreMinutes: Double, listeningSeconds: Double) -> Int {
        guard listeningSeconds >= 60 else { return 0 }
        let perHour = weightedSnoreMinutes / (listeningSeconds / 3600)
        let scaled = perHour / 180 * 100
        return Int(min(100, max(0, scaled)).rounded())
    }

    static func describe(_ score: Int) -> String {
        switch score {
        case 0: return String(localized: "Quiet", comment: "Snore score level")
        case 1..<10: return String(localized: "Mild", comment: "Snore score level")
        case 10..<25: return String(localized: "Moderate", comment: "Snore score level")
        case 25..<50: return String(localized: "Loud", comment: "Snore score level")
        default: return String(localized: "Epic", comment: "Snore score level")
        }
    }
}
