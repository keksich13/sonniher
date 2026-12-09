import Foundation

/// How nights with a factor (alcohol, nasal strip...) compare with nights without it.
struct FactorImpact: Identifiable, Equatable {
    let factor: SleepFactor
    let nightsWith: Int
    let nightsWithout: Int
    let averageWith: Double
    let averageWithout: Double

    var id: String { factor.id }
    var difference: Double { averageWith - averageWithout }
}

enum TrendStats {
    static func averageScore(_ nights: [SleepSession]) -> Double {
        guard !nights.isEmpty else { return 0 }
        return Double(nights.reduce(0) { $0 + $1.snoreScore }) / Double(nights.count)
    }

    static func averageCount(_ nights: [SleepSession], of category: SoundCategory) -> Double {
        guard !nights.isEmpty else { return 0 }
        return Double(nights.reduce(0) { $0 + $1.count(of: category) }) / Double(nights.count)
    }

    static func averageSeconds(_ nights: [SleepSession], of category: SoundCategory) -> Double {
        guard !nights.isEmpty else { return 0 }
        return nights.reduce(0) { $0 + $1.seconds(of: category) } / Double(nights.count)
    }

    /// Factors used on at least one night and missing on at least one other, biggest effect first.
    static func factorImpacts(_ nights: [SleepSession]) -> [FactorImpact] {
        SleepFactor.all.compactMap { factor -> FactorImpact? in
            let with = nights.filter { $0.factors.contains(factor.id) }
            let without = nights.filter { !$0.factors.contains(factor.id) }
            guard !with.isEmpty, !without.isEmpty else { return nil }
            return FactorImpact(
                factor: factor,
                nightsWith: with.count,
                nightsWithout: without.count,
                averageWith: averageScore(with),
                averageWithout: averageScore(without)
            )
        }
        .sorted { abs($0.difference) > abs($1.difference) }
    }
}
