import Foundation

/// Fenêtre estimée pour atteindre un seuil de compteur.
public struct DueForecast: Equatable, Sendable {
    public var earliest: Date
    public var latest: Date
    /// Date du dernier relevé utilisé : à afficher avec l'estimation.
    public var lastReadingDate: Date
    /// Rythme moyen retenu, en unités de compteur par jour.
    public var ratePerDay: Double
}

public enum ForecastGap: Error, Equatable, Sendable {
    /// Pas assez de relevés, ou relevés trop rapprochés.
    case notEnoughReadings
    /// Les relevés reculent ou ne progressent pas.
    case inconsistentReadings
    /// Le seuil est déjà atteint.
    case alreadyReached
}

public enum Forecaster {
    public static let minimumReadings = 3
    public static let minimumDays: Double = 14
    public static let recentWindowDays: Double = 90

    /// Estime quand le compteur atteindra `threshold`, à partir du rythme observé.
    /// Deux rythmes sont calculés (tout l'historique et les 90 derniers jours) ;
    /// leur écart donne la fenêtre. L'estimation est retirée si les données ne suffisent pas.
    public static func estimate(threshold: Double, readings: [MeterReading], kind: MeterKind, now: Date)
        -> Result<DueForecast, ForecastGap> {
        let ordered: [MeterReading] = Readings.chronological(readings.filter { $0.kind == kind })
        guard ordered.count >= minimumReadings, let first = ordered.first, let last = ordered.last else {
            return .failure(.notEnoughReadings)
        }
        for (previous, next) in zip(ordered, ordered.dropFirst()) where next.value < previous.value {
            return .failure(.inconsistentReadings)
        }
        guard last.value < threshold else { return .failure(.alreadyReached) }
        let day: Double = 86_400
        let totalDays: Double = last.date.timeIntervalSince(first.date) / day
        guard totalDays >= minimumDays else { return .failure(.notEnoughReadings) }
        let overall: Double = (last.value - first.value) / totalDays
        guard overall > 0 else { return .failure(.inconsistentReadings) }

        var rates: [Double] = [overall]
        let recentStart: Date = last.date.addingTimeInterval(-recentWindowDays * day)
        if let anchor = ordered.last(where: { $0.date <= recentStart }) ?? ordered.first(where: { $0.date > recentStart }),
           anchor.id != last.id {
            let days: Double = last.date.timeIntervalSince(anchor.date) / day
            if days >= minimumDays {
                let recent: Double = (last.value - anchor.value) / days
                if recent > 0 { rates.append(recent) }
            }
        }
        let fastest: Double = rates.max() ?? overall
        let slowest: Double = rates.min() ?? overall
        let remaining: Double = threshold - last.value
        // Marge de 10 % de part et d'autre : le rythme d'usage n'est jamais régulier.
        let earliest: Date = last.date.addingTimeInterval(remaining / (fastest * 1.1) * day)
        let latest: Date = last.date.addingTimeInterval(remaining / (slowest * 0.9) * day)
        return .success(DueForecast(
            earliest: max(earliest, now), latest: max(latest, now), lastReadingDate: last.date,
            ratePerDay: rates.reduce(0, +) / Double(rates.count)))
    }
}

/// Coût de possession : prix d'achat + dépenses retenues − prix de revente.
public struct OwnershipCost: Equatable, Sendable {
    /// Dépenses retenues, par devise.
    public var expenses: MoneyTotals
    public var purchase: Money?
    /// Prix de revente réel, s'il existe.
    public var resale: Money?
    /// Coût net par devise : achat + dépenses − revente (la revente n'est déduite que
    /// dans sa propre devise ; aucune conversion).
    public var net: MoneyTotals
    /// Vrai si le prix de revente utilisé est une estimation de l'utilisateur.
    public var isScenario: Bool
}

public enum OwnershipCalculator {
    public static func compute(purchase: Money?, expenses: [LedgerEntry], resale: Money?, isScenario: Bool) -> OwnershipCost {
        let totals: MoneyTotals = Ledger.totals(expenses)
        var net: MoneyTotals = totals
        net.add(purchase)
        if let resale { net.add(Money(minor: -resale.minor, currency: resale.currency)) }
        return OwnershipCost(expenses: totals, purchase: purchase, resale: resale, net: net, isScenario: isScenario)
    }
}

/// Suivi d'un budget annuel.
public struct BudgetStatus: Equatable, Sendable {
    public var year: Int
    public var budget: Money
    /// Dépenses de l'année dans la devise du budget.
    public var spentMinor: Int
    /// Dépenses de l'année dans d'autres devises, non comptées dans le budget.
    public var otherCurrencies: [Money]
    public var months: [(month: Int, minor: Int)]

    public var remainingMinor: Int { budget.minor - spentMinor }
    public var fraction: Double { budget.minor > 0 ? Double(spentMinor) / Double(budget.minor) : 0 }

    public static func == (a: BudgetStatus, b: BudgetStatus) -> Bool {
        a.year == b.year && a.budget == b.budget && a.spentMinor == b.spentMinor && a.otherCurrencies == b.otherCurrencies
            && a.months.map(\.minor) == b.months.map(\.minor)
    }
}

public enum BudgetCalculator {
    public static func status(budget: Money, year: Int, entries: [LedgerEntry], calendar: Calendar = .current) -> BudgetStatus {
        let inYear: [LedgerEntry] = Ledger.unique(entries).filter { calendar.component(.year, from: $0.date) == year }
        var months: [Int] = Array(repeating: 0, count: 12)
        var other = MoneyTotals()
        var spent = 0
        for entry in inYear {
            guard let money = entry.money else { continue }
            if money.currency == budget.currency {
                spent += money.minor
                months[calendar.component(.month, from: entry.date) - 1] += money.minor
            } else {
                other.add(money)
            }
        }
        return BudgetStatus(
            year: year, budget: budget, spentMinor: spent, otherCurrencies: other.sorted,
            months: months.enumerated().map { (month: $0.offset + 1, minor: $0.element) })
    }
}
