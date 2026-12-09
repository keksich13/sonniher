import Foundation
import Combine

enum Sensitivity: String, Codable, CaseIterable, Identifiable {
    case low, medium, high
    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    var explanation: String {
        switch self {
        case .low: return "Only clear, loud sounds. Fewer false alarms, may miss quiet whispers."
        case .medium: return "Balanced for most bedrooms."
        case .high: return "Catches quiet sounds too. Best when the phone is far from the bed."
        }
    }

    /// Minimum classifier confidence for a labeled sound.
    var confidenceThreshold: Double {
        switch self {
        case .low: return 0.75
        case .medium: return 0.6
        case .high: return 0.45
        }
    }

    /// A labeled sound must be at least this many dB above the room's noise floor.
    var minLevelAboveFloor: Float {
        switch self {
        case .low: return 8
        case .medium: return 5
        case .high: return 3
        }
    }

    /// Any sound this many dB above the noise floor is recorded as "Other noise" even without a label.
    var loudNoiseAboveFloor: Float {
        switch self {
        case .low: return 22
        case .medium: return 16
        case .high: return 11
        }
    }
}

struct AppSettings: Codable, Equatable {
    var sensitivity: Sensitivity = .medium
    /// Labels whose clips are kept. Events of other labels are still counted.
    var clipCategories: [String] = SoundCategory.allCases.map(\.rawValue)
    var maxClipSeconds: Int = 30
    var startDelayMinutes: Int = 0
    /// 0 means never stop automatically.
    var autoStopHours: Int = 0
    var keepScreenOn: Bool = false
    /// 0 means keep clips forever. Favorites are always kept.
    var autoDeleteDays: Int = 0

    func keepsClips(for category: SoundCategory) -> Bool { clipCategories.contains(category.rawValue) }
}

@MainActor
final class SettingsStore: ObservableObject {
    private static let key = "sonniher.settings.v1"
    private let defaults: UserDefaults

    @Published var settings: AppSettings {
        didSet { save() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
        } else {
            settings = AppSettings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
