import Foundation

/// Unité d'affichage des distances. Les distances sont toujours stockées en kilomètres.
public enum DistanceUnit: String, Codable, CaseIterable, Sendable {
    case kilometers
    case miles

    public static let kilometersPerMile: Double = 1.609344

    /// Convertit une valeur stockée (km) vers cette unité d'affichage.
    public func fromKilometers(_ km: Double) -> Double {
        self == .kilometers ? km : km / Self.kilometersPerMile
    }

    /// Convertit une valeur saisie dans cette unité vers la valeur stockée (km).
    public func toKilometers(_ value: Double) -> Double {
        self == .kilometers ? value : value * Self.kilometersPerMile
    }
}

/// Type de compteur suivi par un relevé.
public enum MeterKind: String, Codable, CaseIterable, Sendable {
    /// Distance, stockée en kilomètres.
    case distance
    /// Heures d'utilisation, stockées en heures décimales.
    case hours
}

/// Compteurs suivis pour un véhicule.
public enum MeterConfig: String, Codable, CaseIterable, Sendable {
    case distance
    case hours
    case both
    case none

    public var kinds: [MeterKind] {
        switch self {
        case .distance: return [.distance]
        case .hours: return [.hours]
        case .both: return [.distance, .hours]
        case .none: return []
        }
    }

    public var tracksDistance: Bool { kinds.contains(.distance) }
    public var tracksHours: Bool { kinds.contains(.hours) }
}

/// Motorisation.
public enum EnergyKind: String, Codable, CaseIterable, Sendable {
    case combustion
    case hybrid
    case plugInHybrid
    case electric
    case none

    /// Le véhicule fait le plein de carburant.
    public var usesFuel: Bool { self == .combustion || self == .hybrid || self == .plugInHybrid }
    /// Le véhicule se recharge sur une prise.
    public var usesCharging: Bool { self == .electric || self == .plugInHybrid }
}

/// Type de véhicule.
public enum VehicleKind: String, Codable, CaseIterable, Sendable {
    case car
    case motorcycle
    case scooter
    case van
    case motorhome
    case truck
    case quad
    case microcar
    case trailer
    case boat
    case other

    /// Compteur proposé à la création ; l'utilisateur peut le changer.
    public var suggestedMeter: MeterConfig {
        switch self {
        case .trailer: return .none
        case .boat: return .hours
        case .quad: return .both
        default: return .distance
        }
    }

    /// Motorisation proposée à la création.
    public var suggestedEnergy: EnergyKind {
        self == .trailer ? .none : .combustion
    }

    /// Le véhicule porte habituellement une immatriculation routière.
    public var usuallyRegistered: Bool { true }
}
