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
    /// "7h 12m", "12m", "45s" (Russian: "7 ч 12 мин", "12 мин", "45 с")
    static func duration(_ interval: TimeInterval, locale: Locale? = nil) -> String {
        let total = max(0, interval.rounded())
        if total >= 60 {
            let wholeMinutes = total - total.truncatingRemainder(dividingBy: 60)
            return formatter([.hour, .minute], .abbreviated, locale).string(from: wholeMinutes) ?? ""
        }
        return formatter([.second], .abbreviated, locale).string(from: total) ?? ""
    }

    /// "12 sec", "4 min" (Russian: "12 с", "4 мин")
    static func shortDuration(_ interval: TimeInterval, locale: Locale? = nil) -> String {
        let total = max(0, interval.rounded())
        if total < 60 {
            return formatter([.second], .short, locale).string(from: total) ?? ""
        }
        let minutes = (total / 60).rounded() * 60
        return formatter([.minute], .short, locale).string(from: minutes) ?? ""
    }

    /// "18 min", "<1 min", "0 min"
    static func minutes(_ seconds: Double, locale: Locale? = nil) -> String {
        let minuteFormatter = formatter([.minute], .short, locale)
        if seconds <= 0 {
            minuteFormatter.zeroFormattingBehavior = .default
            defer { minuteFormatter.zeroFormattingBehavior = .dropAll }
            return minuteFormatter.string(from: 0) ?? "0"
        }
        let minutes = (seconds / 60).rounded()
        if minutes < 1 { return "<" + (minuteFormatter.string(from: 60) ?? "1") }
        return minuteFormatter.string(from: minutes * 60) ?? ""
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

    static func percent(_ fraction: Double) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)))
    }

    static func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    // MARK: - Formatter cache (used on the main thread only)

    private struct FormatterKey: Hashable {
        let units: UInt
        let style: Int
        let locale: String
    }

    nonisolated(unsafe) private static var cache: [FormatterKey: DateComponentsFormatter] = [:]

    private static func formatter(_ units: NSCalendar.Unit, _ style: DateComponentsFormatter.UnitsStyle,
                                  _ locale: Locale?) -> DateComponentsFormatter {
        let resolvedLocale = locale ?? .autoupdatingCurrent
        let key = FormatterKey(units: units.rawValue, style: style.rawValue, locale: resolvedLocale.identifier)
        if let cached = cache[key] { return cached }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = units
        formatter.unitsStyle = style
        formatter.zeroFormattingBehavior = .dropAll
        formatter.maximumUnitCount = 2
        var calendar = Calendar.current
        calendar.locale = resolvedLocale
        formatter.calendar = calendar
        cache[key] = formatter
        return formatter
    }
}
