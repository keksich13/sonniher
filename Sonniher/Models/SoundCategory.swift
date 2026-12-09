import SwiftUI

/// The labels Sonniher shows to people. Raw SoundAnalysis classes are mapped onto these by `LabelMapper`.
enum SoundCategory: String, Codable, CaseIterable, Identifiable, Hashable {
    case snoring
    case talking
    case coughing
    case breathing
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .snoring: return String(localized: "Snoring")
        case .talking: return String(localized: "Sleep talk")
        case .coughing: return String(localized: "Cough & sneeze")
        case .breathing: return String(localized: "Breathing")
        case .other: return String(localized: "Other noise")
        }
    }

    var shortTitle: String {
        switch self {
        case .snoring: return String(localized: "Snore", comment: "Short label under an icon")
        case .talking: return String(localized: "Talk", comment: "Short label under an icon")
        case .coughing: return String(localized: "Cough", comment: "Short label under an icon")
        case .breathing: return String(localized: "Breath", comment: "Short label under an icon")
        case .other: return String(localized: "Noise", comment: "Short label under an icon")
        }
    }

    var systemImage: String {
        switch self {
        case .snoring: return "zzz"
        case .talking: return "bubble.left.and.bubble.right.fill"
        case .coughing: return "allergens"
        case .breathing: return "wind"
        case .other: return "speaker.wave.2.fill"
        }
    }

    var color: Color {
        switch self {
        case .snoring: return Color(red: 0.55, green: 0.47, blue: 1.0)
        case .talking: return Color(red: 0.25, green: 0.78, blue: 0.95)
        case .coughing: return Color(red: 1.0, green: 0.62, blue: 0.30)
        case .breathing: return Color(red: 0.35, green: 0.85, blue: 0.60)
        case .other: return Color(red: 0.75, green: 0.75, blue: 0.80)
        }
    }

    /// How long a sound may pause before the event is considered over.
    /// Snoring comes in breaths several seconds apart, so one episode should stay one event.
    var holdTime: TimeInterval {
        switch self {
        case .snoring: return 8
        case .talking: return 3.5
        case .coughing: return 2.5
        case .breathing: return 3
        case .other: return 2
        }
    }
}
