import Foundation

/// Devises : l'argent est stocké en unités mineures (centimes pour l'euro,
/// francs entiers pour le franc pacifique) avec un code ISO 4217.
public enum Currency {
    /// Devises proposées en premier dans l'interface. Tout code ISO reste accepté.
    public static let common: [String] = ["XPF", "EUR", "USD"]

    /// Nombre de décimales de l'unité mineure.
    public static func minorDigits(_ code: String) -> Int {
        switch code.uppercased() {
        case "XPF", "JPY", "KRW", "VUV", "XAF", "XOF", "CLP", "ISK", "VND", "PYG", "UGX", "RWF", "GNF", "KMF", "DJF":
            return 0
        case "BHD", "KWD", "TND", "OMR", "JOD", "IQD", "LYD":
            return 3
        default:
            return 2
        }
    }

    private static func scale(_ code: String) -> Decimal {
        var result: Decimal = 1
        for _ in 0..<minorDigits(code) { result *= 10 }
        return result
    }

    /// Valeur décimale d'un montant en unités mineures.
    public static func decimal(minor: Int, code: String) -> Decimal {
        Decimal(minor) / scale(code)
    }

    /// Unités mineures d'un montant décimal, arrondi au plus proche.
    public static func minor(from value: Decimal, code: String) -> Int {
        var scaled: Decimal = value * scale(code)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}

/// Un montant dans une devise. Zéro est un vrai montant ; l'absence de montant
/// se représente par `nil`.
public struct Money: Hashable, Codable, Sendable {
    public var minor: Int
    public var currency: String

    public init(minor: Int, currency: String) {
        self.minor = minor
        self.currency = currency.uppercased()
    }

    public var decimal: Decimal { Currency.decimal(minor: minor, code: currency) }
}

/// Totaux séparés par devise : aucune conversion automatique.
public struct MoneyTotals: Equatable, Sendable {
    public private(set) var byCurrency: [String: Int] = [:]

    public init() {}

    public init(_ values: [Money]) {
        for value in values { add(value) }
    }

    public mutating func add(_ money: Money?) {
        guard let money else { return }
        byCurrency[money.currency, default: 0] += money.minor
    }

    public mutating func add(_ other: MoneyTotals) {
        for (code, minor) in other.byCurrency { byCurrency[code, default: 0] += minor }
    }

    public var isEmpty: Bool { byCurrency.isEmpty }

    /// Montants triés par code de devise, pour un affichage stable.
    public var sorted: [Money] {
        byCurrency.keys.sorted().map { Money(minor: byCurrency[$0] ?? 0, currency: $0) }
    }

    public func amount(_ currency: String) -> Int? { byCurrency[currency.uppercased()] }
}

/// Lecture d'un montant tapé par l'utilisateur.
public enum AmountInput {
    /// Convertit une saisie (« 1 990 », « 12,50 », « 12.5 ») en unités mineures.
    /// La virgule et le point sont des séparateurs décimaux ; les espaces sont ignorés.
    /// Retourne `nil` pour une saisie vide ou invalide : un champ vide n'est pas zéro.
    public static func minor(from text: String, currency: String) -> Int? {
        let cleaned: String = text
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else { return nil }
        let parts: [Substring] = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }) else { return nil }
        guard !(parts.count == 2 && parts[0].isEmpty && parts[1].isEmpty) else { return nil }
        guard let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        guard value >= 0, value < 1_000_000_000_000 else { return nil }
        return Currency.minor(from: value, code: currency)
    }

    /// Texte éditable d'un montant, sans symbole de devise ni séparateur de milliers.
    public static func text(minor: Int, currency: String, decimalSeparator: String = ",") -> String {
        let digits: Int = Currency.minorDigits(currency)
        guard digits > 0 else { return String(minor) }
        var divisor = 1
        for _ in 0..<digits { divisor *= 10 }
        let whole: Int = minor / divisor
        let fraction: Int = abs(minor % divisor)
        let padded: String = String(repeating: "0", count: digits - String(fraction).count) + String(fraction)
        return "\(whole)\(decimalSeparator)\(padded)"
    }
}

extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
