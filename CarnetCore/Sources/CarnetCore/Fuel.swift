import Foundation

/// Un plein, vu par les calculs. `meter` est le relevé associé (km ou heures), s'il existe.
public struct FuelFill: Sendable, Equatable {
    public var date: Date
    public var meter: Double?
    public var liters: Double
    public var isFull: Bool

    public init(date: Date, meter: Double?, liters: Double, isFull: Bool) {
        self.date = date
        self.meter = meter
        self.liters = liters
        self.isFull = isFull
    }
}

/// Une recharge, vue par les calculs.
public struct ChargeSession: Sendable, Equatable {
    public var date: Date
    public var meter: Double?
    public var kWh: Double

    public init(date: Date, meter: Double?, kWh: Double) {
        self.date = date
        self.meter = meter
        self.kWh = kWh
    }
}

/// Ce qu'il manque pour calculer.
public enum ConsumptionGap: Error, Equatable, Sendable {
    /// Il faut au moins deux pleins complets (ou deux recharges) avec un relevé.
    case needTwoComparable
    /// Les relevés ne progressent pas entre les deux bornes.
    case inconsistentReadings
}

public struct ConsumptionSegment: Equatable, Sendable {
    public var from: Date
    public var to: Date
    /// Distance (km) ou durée (heures) entre les deux bornes.
    public var span: Double
    /// Litres ou kWh ajoutés après la borne de départ, jusqu'à la borne d'arrivée incluse.
    public var quantity: Double
}

public struct ConsumptionResult: Equatable, Sendable {
    public var segments: [ConsumptionSegment]
    public var totalSpan: Double
    public var totalQuantity: Double

    /// Quantité pour 100 unités de compteur (litres ou kWh aux 100 km).
    public var per100: Double { totalQuantity / totalSpan * 100 }
    /// Quantité par unité de compteur (litres par heure).
    public var perUnit: Double { totalQuantity / totalSpan }
}

public enum Consumption {
    /// Consommation entre pleins complets comparables. Entre deux pleins complets
    /// munis d'un relevé, on additionne tout le carburant ajouté après le plein de
    /// départ jusqu'au plein d'arrivée inclus, pleins partiels compris.
    public static func fuel(_ fills: [FuelFill]) -> Result<ConsumptionResult, ConsumptionGap> {
        let ordered: [FuelFill] = fills
            .filter { $0.liters.isFinite && $0.liters >= 0 }
            .enumerated()
            .sorted { a, b in a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset }
            .map(\.element)
        var segments: [ConsumptionSegment] = []
        var anchor: FuelFill?
        var pending: Double = 0
        var comparable = 0
        var inconsistent = false
        for fill in ordered {
            if anchor != nil { pending += fill.liters }
            guard fill.isFull, let meter = fill.meter else { continue }
            comparable += 1
            if let start = anchor, let startMeter = start.meter {
                let span: Double = meter - startMeter
                if span > 0 {
                    segments.append(ConsumptionSegment(from: start.date, to: fill.date, span: span, quantity: pending))
                } else {
                    inconsistent = true
                }
            }
            anchor = fill
            pending = 0
        }
        return result(segments, comparable: comparable, inconsistent: inconsistent)
    }

    /// Énergie rechargée entre la première et la dernière recharge munies d'un relevé.
    /// Ce n'est pas la consommation mesurée par le véhicule : c'est l'énergie remise.
    public static func charging(_ sessions: [ChargeSession]) -> Result<ConsumptionResult, ConsumptionGap> {
        let ordered: [ChargeSession] = sessions
            .filter { $0.kWh.isFinite && $0.kWh >= 0 }
            .enumerated()
            .sorted { a, b in a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset }
            .map(\.element)
        var segments: [ConsumptionSegment] = []
        var anchor: ChargeSession?
        var pending: Double = 0
        var comparable = 0
        var inconsistent = false
        for session in ordered {
            if anchor != nil { pending += session.kWh }
            guard let meter = session.meter else { continue }
            comparable += 1
            if let start = anchor, let startMeter = start.meter {
                let span: Double = meter - startMeter
                if span > 0 {
                    segments.append(ConsumptionSegment(from: start.date, to: session.date, span: span, quantity: pending))
                } else {
                    inconsistent = true
                }
            }
            anchor = session
            pending = 0
        }
        return result(segments, comparable: comparable, inconsistent: inconsistent)
    }

    private static func result(_ segments: [ConsumptionSegment], comparable: Int, inconsistent: Bool)
        -> Result<ConsumptionResult, ConsumptionGap> {
        let span: Double = segments.reduce(0) { $0 + $1.span }
        guard !segments.isEmpty, span > 0 else {
            return .failure(comparable >= 2 && inconsistent ? .inconsistentReadings : .needTwoComparable)
        }
        return .success(ConsumptionResult(
            segments: segments, totalSpan: span, totalQuantity: segments.reduce(0) { $0 + $1.quantity }))
    }
}
