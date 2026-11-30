import Foundation

/// Catégories d'entretien. Toutes restent accessibles quel que soit le véhicule ;
/// `suggested(for:)` met seulement les plus pertinentes en avant.
public enum ServiceCategory: String, Codable, CaseIterable, Sendable {
    case service
    case oilChange
    case tires
    case brakes
    case battery
    case filters
    case coolant
    case transmission
    case timingBelt
    case chain
    case variator
    case sparkPlugs
    case suspension
    case exhaust
    case bodywork
    case electrical
    case airConditioning
    case technicalInspection
    case bearings
    case sealing
    case gasSystem
    case impeller
    case anodes
    case hull
    case winterizing
    case lights
    case diagnostic
    case repair
    case accessories
    case custom

    public static func suggested(for kind: VehicleKind) -> [ServiceCategory] {
        switch kind {
        case .car, .microcar:
            return [.service, .oilChange, .tires, .brakes, .battery, .technicalInspection, .timingBelt, .airConditioning]
        case .motorcycle:
            return [.service, .oilChange, .chain, .tires, .brakes, .battery, .sparkPlugs, .suspension]
        case .scooter:
            return [.service, .oilChange, .variator, .tires, .brakes, .battery, .sparkPlugs, .filters]
        case .van, .truck:
            return [.service, .oilChange, .tires, .brakes, .battery, .technicalInspection, .timingBelt, .filters]
        case .motorhome:
            return [.service, .oilChange, .sealing, .gasSystem, .tires, .brakes, .battery, .technicalInspection]
        case .quad:
            return [.service, .oilChange, .tires, .brakes, .chain, .variator, .filters, .suspension]
        case .trailer:
            return [.bearings, .tires, .brakes, .lights, .technicalInspection, .sealing, .repair, .accessories]
        case .boat:
            return [.service, .oilChange, .impeller, .anodes, .hull, .winterizing, .battery, .filters]
        case .other:
            return [.service, .oilChange, .tires, .brakes, .battery, .repair, .accessories, .custom]
        }
    }

    /// Suggestions d'abord, puis toutes les autres catégories.
    public static func ordered(for kind: VehicleKind) -> [ServiceCategory] {
        let first: [ServiceCategory] = suggested(for: kind)
        return first + allCases.filter { !first.contains($0) }
    }
}

/// Nature d'une ligne de détail d'intervention.
public enum ServiceLineKind: String, Codable, CaseIterable, Sendable {
    case part
    case consumable
    case labor
    case other
}

/// Catégories de dépenses indépendantes d'un entretien.
public enum ExpenseCategory: String, Codable, CaseIterable, Sendable {
    case insurance
    case parking
    case toll
    case tax
    case fine
    case equipment
    case cleaning
    case financing
    case storage
    case other
}

/// Sections du coffre documentaire.
public enum DocumentSection: String, Codable, CaseIterable, Sendable {
    case insurance
    case registration
    case technicalInspection
    case warranty
    case purchaseInvoice
    case manual
    case certificate
    case other
}
