import Foundation

/// Things that may change how a night sounds. People tag a night with them, and Trends compares nights with and without each one.
struct SleepFactor: Identifiable, Hashable {
    enum Kind: String { case factor, remedy }

    let id: String
    let title: String
    let systemImage: String
    let kind: Kind

    static let all: [SleepFactor] = [
        SleepFactor(id: "alcohol", title: String(localized: "Alcohol"), systemImage: "wineglass", kind: .factor),
        SleepFactor(id: "late_meal", title: String(localized: "Late meal"), systemImage: "fork.knife", kind: .factor),
        SleepFactor(id: "caffeine", title: String(localized: "Caffeine"), systemImage: "cup.and.saucer.fill", kind: .factor),
        SleepFactor(id: "congestion", title: String(localized: "Stuffy nose"), systemImage: "allergens", kind: .factor),
        SleepFactor(id: "tired", title: String(localized: "Very tired"), systemImage: "battery.25", kind: .factor),
        SleepFactor(id: "stress", title: String(localized: "Stressed"), systemImage: "brain.head.profile", kind: .factor),
        SleepFactor(id: "exercise", title: String(localized: "Exercised"), systemImage: "figure.run", kind: .factor),
        SleepFactor(id: "sleep_aid", title: String(localized: "Sleep aid"), systemImage: "pills.fill", kind: .factor),
        SleepFactor(id: "nasal_strip", title: String(localized: "Nasal strip"), systemImage: "bandage.fill", kind: .remedy),
        SleepFactor(id: "mouthguard", title: String(localized: "Mouthguard"), systemImage: "mouth.fill", kind: .remedy),
        SleepFactor(id: "side_sleeping", title: String(localized: "Side sleeping"), systemImage: "bed.double.fill", kind: .remedy),
        SleepFactor(id: "extra_pillow", title: String(localized: "Extra pillow"), systemImage: "square.stack.fill", kind: .remedy),
        SleepFactor(id: "humidifier", title: String(localized: "Humidifier"), systemImage: "humidifier.fill", kind: .remedy),
        SleepFactor(id: "mouth_tape", title: String(localized: "Mouth tape"), systemImage: "bandage", kind: .remedy),
    ]

    static func named(_ id: String) -> SleepFactor? { all.first { $0.id == id } }
}
