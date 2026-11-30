import CarnetCore
import Foundation

/// Mise en forme localisée des montants, compteurs et dates.
enum Fmt {
    static func money(_ money: Money, locale: Locale = .current) -> String {
        let digits: Int = Currency.minorDigits(money.currency)
        return money.decimal.formatted(
            .currency(code: money.currency).precision(.fractionLength(digits)).locale(locale))
    }

    static func money(minor: Int?, currency: String) -> String? {
        minor.map { money(Money(minor: $0, currency: currency)) }
    }

    /// Totaux par devise, séparés : « 12 500 F CFP · 89,90 € ».
    static func totals(_ totals: MoneyTotals) -> String {
        totals.sorted.map { money($0) }.joined(separator: " · ")
    }

    static func number(_ value: Double, decimals: Int = 0, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...decimals)).locale(locale))
    }

    static func distance(km: Double, unit: DistanceUnit, locale: Locale = .current) -> String {
        "\(number(unit.fromKilometers(km), locale: locale)) \(unitLabel(unit))"
    }

    static func hours(_ value: Double) -> String {
        "\(number(value, decimals: 1)) h"
    }

    static func meter(_ value: Double, kind: MeterKind, unit: DistanceUnit) -> String {
        kind == .distance ? distance(km: value, unit: unit) : hours(value)
    }

    static func unitLabel(_ unit: DistanceUnit) -> String {
        unit == .kilometers ? "km" : "mi"
    }

    /// Volume de carburant stocké en litres, affiché en litres ou en gallons selon le réglage.
    static func volume(liters: Double, units: FuelUnits) -> String {
        "\(number(units.volumeFromLiters(liters), decimals: 2)) \(volumeLabel(units))"
    }

    static func volumeLabel(_ units: FuelUnits) -> String { units.showsGallons ? "gal" : "L" }

    /// Libellé des miles par gallon : le gallon impérial est précisé pour ne pas être confondu avec l'américain.
    static func mpgLabel(_ units: FuelUnits) -> String { units == .uk ? "mpg (UK)" : "mpg" }
    static func kWh(_ value: Double) -> String { "\(number(value, decimals: 1)) kWh" }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).year())
    }

    static func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    static func dayMonth(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide))
    }

    static func monthYear(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year()).capitalizedFirst
    }

    static func shortMonth(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated))
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }

    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Lecture d'un nombre tapé (virgule ou point).
enum NumberInput {
    static func double(_ text: String) -> Double? {
        let cleaned: String = text
            .replacingOccurrences(of: "\u{00A0}", with: "").replacingOccurrences(of: "\u{202F}", with: "")
            .replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite, value >= 0 else { return nil }
        return value
    }

    static func text(_ value: Double?, decimals: Int = 1) -> String {
        guard let value else { return "" }
        let rounded: Double = (value * pow(10, Double(decimals))).rounded() / pow(10, Double(decimals))
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.\(decimals)f", locale: .current, rounded)
    }
}
