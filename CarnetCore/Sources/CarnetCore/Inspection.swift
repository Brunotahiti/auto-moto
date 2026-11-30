import Foundation

public enum InspectionItemState: String, Codable, CaseIterable, Sendable {
    case toCheck
    case observed
    case notApplicable
}

public enum InspectionSection: String, Codable, CaseIterable, Sendable {
    case documents
    case history
    case exterior
    case mechanical
    case equipment
    case testDrive
    case specific
}

public struct InspectionTemplateItem: Equatable, Sendable {
    public var section: InspectionSection
    /// Clé stable ; le libellé localisé est fourni par l'application.
    public var key: String
}

public enum InspectionTemplate {
    /// Liste de vérification proposée pour un type de véhicule. L'utilisateur peut
    /// ensuite modifier, ajouter ou retirer des points.
    public static func items(for kind: VehicleKind) -> [InspectionTemplateItem] {
        var keys: [(InspectionSection, [String])] = [
            (.documents, ["doc.registration", "doc.ownerIdentity", "doc.serialMatches", "doc.noLien", "doc.keys"]),
            (.history, ["hist.serviceBook", "hist.invoices", "hist.ownersCount", "hist.accidents"]),
        ]
        switch kind {
        case .boat:
            keys += [
                (.exterior, ["boat.hull", "boat.gelcoat", "boat.deck", "boat.upholstery"]),
                (.mechanical, ["boat.engineStart", "boat.engineHours", "boat.cooling", "boat.propeller", "boat.anodes", "boat.bilge"]),
                (.equipment, ["boat.safetyGear", "boat.electronics", "boat.battery", "boat.trailer"]),
                (.testDrive, ["boat.seaTrial", "boat.steering", "boat.vibrations"]),
            ]
        case .trailer:
            keys += [
                (.exterior, ["ext.chassisRust", "trailer.floor", "trailer.sealing"]),
                (.mechanical, ["trailer.bearings", "trailer.coupling", "trailer.brake", "ext.tires"]),
                (.equipment, ["trailer.lights", "trailer.jockeyWheel", "trailer.spareWheel"]),
            ]
        case .motorcycle, .scooter, .quad:
            keys += [
                (.exterior, ["ext.fairing", "ext.frame", "ext.tires", "ext.rust"]),
                (.mechanical, ["mech.coldStart", "mech.leaks", "mech.brakes", "mech.suspension",
                               kind == .scooter ? "mech.variator" : "mech.chain", "mech.battery", "mech.exhaust"]),
                (.equipment, ["equip.lights", "equip.dashboard", "equip.accessories"]),
                (.testDrive, ["test.idle", "test.gearbox", "test.braking", "test.straightLine"]),
            ]
        case .motorhome:
            keys += [
                (.exterior, ["ext.body", "ext.tires", "ext.rust", "camper.sealing", "camper.roof"]),
                (.mechanical, ["mech.coldStart", "mech.leaks", "mech.brakes", "mech.timingBelt", "mech.battery", "mech.exhaust"]),
                (.equipment, ["camper.gas", "camper.water", "camper.fridge", "camper.heating", "camper.auxBattery", "equip.lights"]),
                (.testDrive, ["test.idle", "test.gearbox", "test.braking", "test.straightLine", "test.noises"]),
            ]
        default:
            keys += [
                (.exterior, ["ext.body", "ext.paint", "ext.tires", "ext.rust", "ext.glass"]),
                (.mechanical, ["mech.coldStart", "mech.leaks", "mech.brakes", "mech.timingBelt", "mech.battery", "mech.exhaust", "mech.suspension"]),
                (.equipment, ["equip.lights", "equip.dashboard", "equip.airConditioning", "equip.windows", "equip.spareWheel"]),
                (.testDrive, ["test.idle", "test.gearbox", "test.braking", "test.straightLine", "test.noises"]),
            ]
        }
        if kind == .car || kind == .van || kind == .truck || kind == .motorhome || kind == .microcar {
            keys.append((.documents, ["doc.technicalInspection"]))
        }
        return keys.flatMap { section, list in list.map { InspectionTemplateItem(section: section, key: $0) } }
    }
}

/// Progression d'une inspection, calculée sur les points réellement examinés.
public struct InspectionProgress: Equatable, Sendable {
    public var observed: Int
    /// Points à compter : le total moins les « Sans objet ».
    public var applicable: Int

    public var fraction: Double { applicable > 0 ? Double(observed) / Double(applicable) : 0 }
    public var isComplete: Bool { applicable > 0 && observed == applicable }

    public static func compute(_ states: [InspectionItemState]) -> InspectionProgress {
        InspectionProgress(
            observed: states.filter { $0 == .observed }.count,
            applicable: states.filter { $0 != .notApplicable }.count)
    }
}
