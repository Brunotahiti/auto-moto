import CarnetCore
import SwiftUI

// Libellés localisés, symboles et couleurs des énumérations du cœur.

extension VehicleKind {
    var label: String {
        switch self {
        case .car: return String(localized: "Voiture")
        case .motorcycle: return String(localized: "Moto")
        case .scooter: return String(localized: "Scooter ou cyclomoteur")
        case .van: return String(localized: "Utilitaire ou fourgon")
        case .motorhome: return String(localized: "Camping-car")
        case .truck: return String(localized: "Camion")
        case .quad: return String(localized: "Quad ou SSV")
        case .microcar: return String(localized: "Voiturette ou microcar")
        case .trailer: return String(localized: "Remorque ou caravane")
        case .boat: return String(localized: "Bateau ou jet-ski")
        case .other: return String(localized: "Autre")
        }
    }

    var shortLabel: String {
        switch self {
        case .scooter: return String(localized: "Scooter")
        case .van: return String(localized: "Utilitaire")
        case .quad: return String(localized: "Quad")
        case .microcar: return String(localized: "Voiturette")
        case .trailer: return String(localized: "Remorque")
        case .boat: return String(localized: "Bateau")
        default: return label
        }
    }

    var symbol: String {
        switch self {
        case .car: return "car.fill"
        case .motorcycle: return Symbol.resolve("motorcycle.fill", "bicycle")
        case .scooter: return Symbol.resolve("moped.fill", "scooter")
        case .van: return Symbol.resolve("box.truck.fill", "bus.fill")
        case .motorhome: return Symbol.resolve("bus.fill", "car.fill")
        case .truck: return Symbol.resolve("truck.box.fill", "box.truck.fill", "bus.fill")
        case .quad: return Symbol.resolve("truck.pickup.side.fill", "car.side.fill", "car.fill")
        case .microcar: return Symbol.resolve("car.side.fill", "car.fill")
        case .trailer: return Symbol.resolve("shippingbox.fill", "cube.box.fill")
        case .boat: return Symbol.resolve("sailboat.fill", "ferry.fill")
        case .other: return Symbol.resolve("steeringwheel", "car.fill")
        }
    }
}

extension VehicleKind {
    /// Illustration 3D du type de véhicule (ressource de l'app).
    var illustration: String { "Vehicule-\(rawValue)" }
}

/// Illustrations des états vides et des écrans d'accueil de fonction.
enum Illustration {
    static let garage = "Illustration-garage"
    static let logbook = "Illustration-carnet"
    static let checklist = "Illustration-checklist"
    static let documents = "Illustration-documents"
    static let scan = "Illustration-scan"
    static let reminders = "Illustration-rappels"
    static let expenses = "Illustration-depenses"
    static let tools = "Illustration-outils"
}

extension EnergyKind {
    var label: String {
        switch self {
        case .combustion: return String(localized: "Thermique")
        case .hybrid: return String(localized: "Hybride")
        case .plugInHybrid: return String(localized: "Hybride rechargeable")
        case .electric: return String(localized: "Électrique")
        case .none: return String(localized: "Sans motorisation")
        }
    }
}

extension MeterConfig {
    var label: String {
        switch self {
        case .distance: return String(localized: "Distance")
        case .hours: return String(localized: "Heures d’utilisation")
        case .both: return String(localized: "Distance et heures")
        case .none: return String(localized: "Aucun compteur")
        }
    }
}

extension MeterKind {
    var label: String {
        self == .distance ? String(localized: "Distance") : String(localized: "Heures")
    }
}

extension DistanceUnit {
    var label: String {
        self == .kilometers ? String(localized: "Kilomètres") : String(localized: "Miles")
    }
}

extension ServiceCategory {
    var label: String {
        switch self {
        case .service: return String(localized: "Révision")
        case .oilChange: return String(localized: "Vidange")
        case .tires: return String(localized: "Pneus")
        case .brakes: return String(localized: "Freins")
        case .battery: return String(localized: "Batterie")
        case .filters: return String(localized: "Filtres")
        case .coolant: return String(localized: "Liquide de refroidissement")
        case .transmission: return String(localized: "Transmission et embrayage")
        case .timingBelt: return String(localized: "Courroie de distribution")
        case .chain: return String(localized: "Kit chaîne")
        case .variator: return String(localized: "Variateur et courroie")
        case .sparkPlugs: return String(localized: "Bougies")
        case .suspension: return String(localized: "Suspension et direction")
        case .exhaust: return String(localized: "Échappement")
        case .bodywork: return String(localized: "Carrosserie")
        case .electrical: return String(localized: "Électricité")
        case .airConditioning: return String(localized: "Climatisation")
        case .technicalInspection: return String(localized: "Contrôle technique")
        case .bearings: return String(localized: "Roulements")
        case .sealing: return String(localized: "Étanchéité")
        case .gasSystem: return String(localized: "Circuit de gaz")
        case .impeller: return String(localized: "Turbine")
        case .anodes: return String(localized: "Anodes")
        case .hull: return String(localized: "Coque et carénage")
        case .winterizing: return String(localized: "Hivernage")
        case .lights: return String(localized: "Éclairage")
        case .diagnostic: return String(localized: "Diagnostic")
        case .repair: return String(localized: "Réparation")
        case .accessories: return String(localized: "Accessoires")
        case .custom: return String(localized: "Autre intervention")
        }
    }

    var symbol: String {
        switch self {
        case .service: return "wrench.and.screwdriver.fill"
        case .oilChange: return Symbol.resolve("oilcan.fill", "drop.fill")
        case .tires: return Symbol.resolve("tire", "circle.circle.fill")
        case .brakes: return Symbol.resolve("brakesignal", "exclamationmark.octagon.fill")
        case .battery: return Symbol.resolve("minus.plus.batteryblock.fill", "bolt.fill")
        case .filters: return Symbol.resolve("fan.fill", "wind")
        case .coolant: return "drop.fill"
        case .transmission: return "gearshape.2.fill"
        case .timingBelt, .chain, .variator: return "link"
        case .sparkPlugs: return "bolt.fill"
        case .suspension: return Symbol.resolve("steeringwheel", "arrow.up.and.down")
        case .exhaust: return Symbol.resolve("carbon.dioxide.cloud.fill", "cloud.fill")
        case .bodywork: return "hammer.fill"
        case .electrical: return Symbol.resolve("powerplug.fill", "bolt.fill")
        case .airConditioning: return "snowflake"
        case .technicalInspection: return "checkmark.seal.fill"
        case .bearings: return "circle.circle.fill"
        case .sealing: return "umbrella.fill"
        case .gasSystem: return "flame.fill"
        case .impeller: return Symbol.resolve("fan.fill", "wind")
        case .anodes: return "shield.lefthalf.filled"
        case .hull: return Symbol.resolve("water.waves", "drop.fill")
        case .winterizing: return "snowflake"
        case .lights: return Symbol.resolve("headlight.high.beam.fill", "lightbulb.fill")
        case .diagnostic: return "stethoscope"
        case .repair: return Symbol.resolve("wrench.adjustable.fill", "wrench.fill")
        case .accessories: return "bag.fill"
        case .custom: return "wrench.fill"
        }
    }
}

extension ServiceLineKind {
    var label: String {
        switch self {
        case .part: return String(localized: "Pièce")
        case .consumable: return String(localized: "Consommable")
        case .labor: return String(localized: "Main-d’œuvre")
        case .other: return String(localized: "Autre")
        }
    }
}

extension ExpenseCategory {
    var label: String {
        switch self {
        case .insurance: return String(localized: "Assurance")
        case .parking: return String(localized: "Parking")
        case .toll: return String(localized: "Péage")
        case .tax: return String(localized: "Taxes et immatriculation")
        case .fine: return String(localized: "Amende")
        case .equipment: return String(localized: "Équipement")
        case .cleaning: return String(localized: "Nettoyage")
        case .financing: return String(localized: "Financement")
        case .storage: return String(localized: "Stationnement longue durée")
        case .other: return String(localized: "Autre dépense")
        }
    }

    var symbol: String {
        switch self {
        case .insurance: return "shield.lefthalf.filled"
        case .parking: return Symbol.resolve("parkingsign", "p.circle.fill")
        case .toll: return Symbol.resolve("road.lanes", "signpost.right.fill")
        case .tax: return "building.columns.fill"
        case .fine: return "exclamationmark.triangle.fill"
        case .equipment: return "bag.fill"
        case .cleaning: return "sparkles"
        case .financing: return "creditcard.fill"
        case .storage: return "house.fill"
        case .other: return "tag.fill"
        }
    }
}

extension LedgerCategory {
    var label: String {
        switch self {
        case .maintenance: return String(localized: "Entretien")
        case .fuel: return String(localized: "Carburant")
        case .charging: return String(localized: "Recharge")
        case .expense(let category): return category.label
        }
    }

    var symbol: String {
        switch self {
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .fuel: return "fuelpump.fill"
        case .charging: return Symbol.resolve("ev.charger.fill", "bolt.fill")
        case .expense(let category): return category.symbol
        }
    }
}

extension DocumentSection {
    var label: String {
        switch self {
        case .insurance: return String(localized: "Assurance")
        case .registration: return String(localized: "Immatriculation")
        case .technicalInspection: return String(localized: "Contrôle technique")
        case .warranty: return String(localized: "Garantie")
        case .purchaseInvoice: return String(localized: "Facture d’achat")
        case .manual: return String(localized: "Manuel")
        case .certificate: return String(localized: "Certificat")
        case .other: return String(localized: "Autre document")
        }
    }

    var symbol: String {
        switch self {
        case .insurance: return "shield.lefthalf.filled"
        case .registration: return Symbol.resolve("person.text.rectangle.fill", "doc.text.fill")
        case .technicalInspection: return "checkmark.seal.fill"
        case .warranty: return "rosette"
        case .purchaseInvoice: return "doc.text.fill"
        case .manual: return Symbol.resolve("text.book.closed.fill", "book.closed.fill")
        case .certificate: return "seal.fill"
        case .other: return "doc.fill"
        }
    }
}

extension DueState {
    var color: Color {
        switch self {
        case .ok: return Theme.success
        case .soon: return Theme.warning
        case .due: return Theme.danger
        }
    }

    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .soon: return "clock.fill"
        case .due: return "exclamationmark.circle.fill"
        }
    }
}

/// Texte d'une échéance : toujours un fait vérifiable, jamais un score.
enum DueText {
    static func describe(_ status: ReminderStatus, due: ReminderDue, unit: DistanceUnit) -> String {
        if status.missingReading, status.trigger == nil {
            return String(localized: "Ajoutez un relevé pour suivre ce seuil")
        }
        switch status.trigger {
        case .date:
            guard let days = status.remainingDays else { return "" }
            if days < 0 { return String(localized: "Dépassée depuis \(-days) jours") }
            if days == 0 { return String(localized: "Aujourd’hui") }
            if days <= 60 { return String(localized: "Dans \(days) jours") }
            return due.date.map { String(localized: "Le \(Fmt.shortDay($0))") } ?? ""
        case .distance:
            guard let km = status.remainingKm else { return "" }
            let value: String = Fmt.distance(km: abs(km), unit: unit)
            return km <= 0 ? String(localized: "Dépassée de \(value)") : String(localized: "Dans \(value)")
        case .hours:
            guard let hours = status.remainingHours else { return "" }
            let value: String = Fmt.hours(abs(hours))
            return hours <= 0 ? String(localized: "Dépassée de \(value)") : String(localized: "Dans \(value)")
        case nil:
            return String(localized: "Sans échéance")
        }
    }

    static func stateLabel(_ state: DueState) -> String {
        switch state {
        case .ok: return String(localized: "À venir")
        case .soon: return String(localized: "Échéance proche")
        case .due: return String(localized: "Échéance dépassée")
        }
    }

    /// Détail des seuils d'un rappel : « 15 mars 2027 · 58 200 km ».
    static func thresholds(_ due: ReminderDue, unit: DistanceUnit) -> String {
        var parts: [String] = []
        if let date = due.date { parts.append(Fmt.shortDay(date)) }
        if let km = due.distanceKm { parts.append(Fmt.distance(km: km, unit: unit)) }
        if let hours = due.hours { parts.append(Fmt.hours(hours)) }
        return parts.joined(separator: " · ")
    }
}
