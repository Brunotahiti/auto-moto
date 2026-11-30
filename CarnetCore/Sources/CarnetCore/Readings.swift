import Foundation

/// Un relevé de compteur daté, en unité normalisée (km ou heures).
public struct MeterReading: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var kind: MeterKind
    public var date: Date
    public var value: Double
    /// Date de création de la fiche : départage deux relevés de même date.
    public var createdAt: Date

    public init(id: UUID = UUID(), kind: MeterKind, date: Date, value: Double, createdAt: Date = Date()) {
        self.id = id
        self.kind = kind
        self.date = date
        self.value = value
        self.createdAt = createdAt
    }
}

/// Résultat du contrôle de cohérence d'un relevé dans la chronologie.
public enum ReadingConsistency: Equatable, Sendable {
    case consistent
    /// Le relevé est inférieur à un relevé plus ancien.
    case belowEarlier(MeterReading)
    /// Le relevé est supérieur à un relevé plus récent.
    case aboveLater(MeterReading)
}

public enum Readings {
    /// Ordre chronologique stable : date, puis date de création, puis identifiant.
    public static func chronological(_ readings: [MeterReading]) -> [MeterReading] {
        readings.sorted(by: precedes)
    }

    static func precedes(_ a: MeterReading, _ b: MeterReading) -> Bool {
        if a.date != b.date { return a.date < b.date }
        if a.createdAt != b.createdAt { return a.createdAt < b.createdAt }
        return a.id.uuidString < b.id.uuidString
    }

    /// Valeur courante : le dernier relevé de ce type dans la chronologie.
    /// Une facture ancienne saisie aujourd'hui ne remplace donc pas un relevé récent.
    public static func current(_ readings: [MeterReading], kind: MeterKind) -> MeterReading? {
        chronological(readings.filter { $0.kind == kind }).last
    }

    /// Vérifie qu'un relevé (nouveau ou modifié) ne crée pas de baisse dans la chronologie.
    public static func check(_ candidate: MeterReading, against existing: [MeterReading]) -> ReadingConsistency {
        let others: [MeterReading] = existing.filter { $0.kind == candidate.kind && $0.id != candidate.id }
        let earlier: [MeterReading] = others.filter { precedes($0, candidate) }
        if let highest = earlier.max(by: { $0.value < $1.value }), highest.value > candidate.value {
            return .belowEarlier(highest)
        }
        let later: [MeterReading] = others.filter { precedes(candidate, $0) }
        if let lowest = later.min(by: { $0.value < $1.value }), lowest.value < candidate.value {
            return .aboveLater(lowest)
        }
        return .consistent
    }
}
