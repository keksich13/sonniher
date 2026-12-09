import Foundation

/// Maps Apple's built-in SoundAnalysis classes (303 of them) to Sonniher labels.
enum LabelMapper {
    static let snoring: Set<String> = ["snoring"]
    static let talking: Set<String> = [
        "speech", "whispering", "shout", "yell", "screaming", "babble",
        "laughter", "giggling", "giggle", "chuckle_chortle", "belly_laugh", "crying_sobbing"
    ]
    static let coughing: Set<String> = ["cough", "sneeze", "throat_clearing"]
    static let breathing: Set<String> = ["gasp", "breathing", "sigh", "wheeze", "pant"]

    /// Classes that describe the room rather than a sound event; never used as the name of an "Other noise".
    static let background: Set<String> = [
        "silence", "noise", "white_noise", "pink_noise", "hum", "mechanical_fan", "air_conditioner",
        "rain", "raindrop", "wind", "wind_noise_microphone", "refrigerator", "static", "tick", "tick_tock"
    ]

    static func category(for identifier: String) -> SoundCategory? {
        if snoring.contains(identifier) { return .snoring }
        if talking.contains(identifier) { return .talking }
        if coughing.contains(identifier) { return .coughing }
        if breathing.contains(identifier) { return .breathing }
        return nil
    }

    /// Breathing is quiet and constant; ask for more confidence before calling it an event.
    static func extraConfidence(for category: SoundCategory) -> Double {
        category == .breathing ? 0.1 : 0
    }

    /// "dog_bark" -> "Dog bark"
    static func displayName(for identifier: String) -> String {
        if identifier == loudNoiseLabel { return "Loud noise" }
        let words = identifier.replacingOccurrences(of: "_", with: " ")
        guard let first = words.first else { return "Sound" }
        return first.uppercased() + words.dropFirst()
    }

    static let loudNoiseLabel = "loud_noise"
}
