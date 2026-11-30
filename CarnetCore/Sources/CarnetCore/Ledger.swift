import Foundation

/// Poste de dépense dans le bilan.
public enum LedgerCategory: Hashable, Sendable {
    case maintenance
    case fuel
    case charging
    case expense(ExpenseCategory)

    public var key: String {
        switch self {
        case .maintenance: return "maintenance"
        case .fuel: return "fuel"
        case .charging: return "charging"
        case .expense(let category): return "expense.\(category.rawValue)"
        }
    }

    public static let all: [LedgerCategory] =
        [.maintenance, .fuel, .charging] + ExpenseCategory.allCases.map { .expense($0) }
}

/// Une ligne du bilan. Chaque entretien, plein, recharge ou dépense y figure une seule
/// fois, identifiée par l'identifiant de sa fiche d'origine.
public struct LedgerEntry: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var date: Date
    public var category: LedgerCategory
    /// `nil` : montant non renseigné (différent de zéro).
    public var money: Money?

    public init(id: UUID, vehicleID: UUID, date: Date, category: LedgerCategory, money: Money?) {
        self.id = id
        self.vehicleID = vehicleID
        self.date = date
        self.category = category
        self.money = money
    }
}

public struct MonthlyAverage: Equatable, Sendable {
    public var from: Date
    public var to: Date
    public var months: Int
    /// Moyenne mensuelle par devise, en unités mineures arrondies.
    public var perMonth: [Money]
}

public enum Ledger {
    /// Retire les doublons d'identifiant : garantit qu'une fiche ne compte qu'une fois.
    public static func unique(_ entries: [LedgerEntry]) -> [LedgerEntry] {
        var seen = Set<UUID>()
        return entries.filter { seen.insert($0.id).inserted }
    }

    public static func filter(
        _ entries: [LedgerEntry], interval: DateInterval? = nil, vehicleID: UUID? = nil,
        categories: Set<LedgerCategory>? = nil
    ) -> [LedgerEntry] {
        unique(entries).filter { entry in
            if let interval, !(entry.date >= interval.start && entry.date < interval.end) { return false }
            if let vehicleID, entry.vehicleID != vehicleID { return false }
            if let categories, !categories.contains(entry.category) { return false }
            return true
        }
    }

    public static func totals(_ entries: [LedgerEntry]) -> MoneyTotals {
        MoneyTotals(unique(entries).compactMap(\.money))
    }

    /// Totaux par mois civil, du plus ancien au plus récent. Les mois sans dépense
    /// entre le premier et le dernier figurent avec un total vide.
    public static func byMonth(_ entries: [LedgerEntry], calendar: Calendar = .current) -> [(month: Date, totals: MoneyTotals)] {
        let dated: [LedgerEntry] = unique(entries).filter { $0.money != nil }
        guard let first = dated.map(\.date).min(), let last = dated.map(\.date).max() else { return [] }
        var buckets: [Date: MoneyTotals] = [:]
        for entry in dated {
            buckets[monthStart(entry.date, calendar), default: MoneyTotals()].add(entry.money)
        }
        var result: [(Date, MoneyTotals)] = []
        var cursor: Date = monthStart(first, calendar)
        let end: Date = monthStart(last, calendar)
        while cursor <= end {
            result.append((cursor, buckets[cursor] ?? MoneyTotals()))
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    public static func byCategory(_ entries: [LedgerEntry]) -> [(category: LedgerCategory, totals: MoneyTotals)] {
        var buckets: [LedgerCategory: MoneyTotals] = [:]
        for entry in unique(entries) where entry.money != nil {
            buckets[entry.category, default: MoneyTotals()].add(entry.money)
        }
        return LedgerCategory.all.compactMap { category in
            buckets[category].map { (category, $0) }
        }
    }

    public static func byVehicle(_ entries: [LedgerEntry]) -> [UUID: MoneyTotals] {
        var buckets: [UUID: MoneyTotals] = [:]
        for entry in unique(entries) where entry.money != nil {
            buckets[entry.vehicleID, default: MoneyTotals()].add(entry.money)
        }
        return buckets
    }

    /// Moyenne mensuelle sur les mois civils allant de la première à la dernière dépense
    /// (ou sur la période donnée). La période et le nombre de mois sont retournés pour
    /// être affichés avec la moyenne.
    public static func monthlyAverage(_ entries: [LedgerEntry], interval: DateInterval? = nil, calendar: Calendar = .current) -> MonthlyAverage? {
        let dated: [LedgerEntry] = filter(entries, interval: interval).filter { $0.money != nil }
        guard !dated.isEmpty else { return nil }
        let from: Date
        let to: Date
        if let interval {
            from = interval.start
            to = interval.end.addingTimeInterval(-1)
        } else {
            from = dated.map(\.date).min() ?? Date()
            to = dated.map(\.date).max() ?? Date()
        }
        let months: Int = max(1, (calendar.dateComponents([.month], from: monthStart(from, calendar), to: monthStart(to, calendar)).month ?? 0) + 1)
        let totals: MoneyTotals = totals(dated)
        let perMonth: [Money] = totals.sorted.map { money in
            Money(minor: Int((Double(money.minor) / Double(months)).rounded()), currency: money.currency)
        }
        return MonthlyAverage(from: from, to: to, months: months, perMonth: perMonth)
    }

    public static func monthStart(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }
}

/// Coût d'usage : dépenses enregistrées rapportées à la distance ou aux heures relevées.
public struct UsageCost: Equatable, Sendable {
    public var from: Date
    public var to: Date
    /// Distance (km) ou heures entre le premier et le dernier relevé de la période.
    public var span: Double
    public var totals: MoneyTotals

    /// Coût par unité de compteur, par devise, en valeur décimale de la devise.
    public func perUnit(_ currency: String) -> Double? {
        guard let minor = totals.amount(currency), span > 0 else { return nil }
        return NSDecimalNumber(decimal: Currency.decimal(minor: minor, code: currency)).doubleValue / span
    }
}

public enum UsageCostGap: Error, Equatable, Sendable {
    /// Il faut au moins deux relevés sur la période.
    case needTwoReadings
    case inconsistentReadings
    case noExpense
}

public enum UsageCostCalculator {
    /// Les dépenses retenues sont celles datées entre le premier et le dernier relevé
    /// de la période : les montants et la distance couvrent ainsi la même fenêtre.
    public static func compute(entries: [LedgerEntry], readings: [MeterReading], kind: MeterKind, interval: DateInterval? = nil)
        -> Result<UsageCost, UsageCostGap> {
        var relevant: [MeterReading] = Readings.chronological(readings.filter { $0.kind == kind })
        if let interval { relevant = relevant.filter { $0.date >= interval.start && $0.date < interval.end } }
        guard let first = relevant.first, let last = relevant.last, relevant.count >= 2 else {
            return .failure(.needTwoReadings)
        }
        let span: Double = last.value - first.value
        guard span > 0, last.date > first.date else { return .failure(.inconsistentReadings) }
        let window: [LedgerEntry] = Ledger.unique(entries).filter { $0.date >= first.date && $0.date <= last.date }
        let totals: MoneyTotals = Ledger.totals(window)
        guard !totals.isEmpty else { return .failure(.noExpense) }
        return .success(UsageCost(from: first.date, to: last.date, span: span, totals: totals))
    }
}
