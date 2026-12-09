import Foundation

/// Things that may change how a night sounds. People tag a night with them, and Trends compares nights with and without each one.
struct SleepFactor: Identifiable, Hashable {
    enum Kind: String { case factor, remedy }

    let id: String
    let title: String
    let systemImage: String
    let kind: Kind

    static let all: [SleepFactor] = [
        SleepFactor(id: "alcohol", title: "Alcohol", systemImage: "wineglass", kind: .factor),
        SleepFactor(id: "late_meal", title: "Late meal", systemImage: "fork.knife", kind: .factor),
        SleepFactor(id: "caffeine", title: "Caffeine", systemImage: "cup.and.saucer.fill", kind: .factor),
        SleepFactor(id: "congestion", title: "Stuffy nose", systemImage: "allergens", kind: .factor),
        SleepFactor(id: "tired", title: "Very tired", systemImage: "battery.25", kind: .factor),
        SleepFactor(id: "stress", title: "Stressed", systemImage: "brain.head.profile", kind: .factor),
        SleepFactor(id: "exercise", title: "Exercised", systemImage: "figure.run", kind: .factor),
        SleepFactor(id: "sleep_aid", title: "Sleep aid", systemImage: "pills.fill", kind: .factor),
        SleepFactor(id: "nasal_strip", title: "Nasal strip", systemImage: "bandage.fill", kind: .remedy),
        SleepFactor(id: "mouthguard", title: "Mouthguard", systemImage: "mouth.fill", kind: .remedy),
        SleepFactor(id: "side_sleeping", title: "Side sleeping", systemImage: "bed.double.fill", kind: .remedy),
        SleepFactor(id: "extra_pillow", title: "Extra pillow", systemImage: "square.stack.fill", kind: .remedy),
        SleepFactor(id: "humidifier", title: "Humidifier", systemImage: "humidifier.fill", kind: .remedy),
        SleepFactor(id: "mouth_tape", title: "Mouth tape", systemImage: "bandage", kind: .remedy),
    ]

    static func named(_ id: String) -> SleepFactor? { all.first { $0.id == id } }
}
