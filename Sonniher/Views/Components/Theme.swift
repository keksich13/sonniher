import SwiftUI

enum Theme {
    static let backgroundTop = Color(red: 0.05, green: 0.06, blue: 0.16)
    static let backgroundBottom = Color(red: 0.12, green: 0.08, blue: 0.24)
    static let background = LinearGradient(colors: [backgroundTop, backgroundBottom], startPoint: .top, endPoint: .bottom)
    static let card = Color.white.opacity(0.06)
    static let accent = Color(red: 0.55, green: 0.78, blue: 1.0)
    static let moon = Color(red: 1.0, green: 0.86, blue: 0.55)
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }

    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }
}

enum Format {
    /// "7h 12m", "12m", "45s"
    static func duration(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(total)s"
    }

    /// "12 s", "1 min 5 s"
    static func shortDuration(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        if total < 60 { return "\(total) s" }
        let seconds = total % 60
        return seconds == 0 ? "\(total / 60) min" : "\(total / 60) min \(seconds) s"
    }

    /// "18 min", "<1 min"
    static func minutes(_ seconds: Double) -> String {
        if seconds <= 0 { return "0 min" }
        let minutes = Int((seconds / 60).rounded())
        return minutes < 1 ? "<1 min" : "\(minutes) min"
    }

    static func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// "1:05"
    static func mmss(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    static func nightTitle(_ night: SleepSession) -> String {
        night.nightOf.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    static func timeRange(_ night: SleepSession) -> String {
        "\(clock(night.start)) – \(clock(night.effectiveEnd))"
    }
}
