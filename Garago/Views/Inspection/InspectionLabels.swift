import CarnetCore
import Foundation

extension InspectionSection {
    var label: String {
        switch self {
        case .documents: return String(localized: "Documents")
        case .history: return String(localized: "Historique")
        case .exterior: return String(localized: "État visuel")
        case .mechanical: return String(localized: "Mécanique")
        case .equipment: return String(localized: "Équipements")
        case .testDrive: return String(localized: "Essai")
        case .specific: return String(localized: "Points ajoutés")
        }
    }
}

extension InspectionItemState {
    var label: String {
        switch self {
        case .toCheck: return String(localized: "À vérifier")
        case .observed: return String(localized: "Observé")
        case .notApplicable: return String(localized: "Sans objet")
        }
    }

    var symbol: String {
        switch self {
        case .toCheck: return "circle"
        case .observed: return "checkmark.circle.fill"
        case .notApplicable: return "minus.circle"
        }
    }
}

/// Libellés des points de vérification proposés. Ce sont des aide-mémoire, pas un avis technique.
enum InspectionLabels {
    static func label(_ item: InspectionItem) -> String {
        if !item.label.isEmpty { return item.label }
        return item.templateKey.map(label(forKey:)) ?? String(localized: "Point à vérifier")
    }

    static func label(forKey key: String) -> String {
        switch key {
        case "doc.registration": return String(localized: "Certificat d’immatriculation ou titre de propriété présent")
        case "doc.ownerIdentity": return String(localized: "Identité du vendeur conforme aux papiers")
        case "doc.serialMatches": return String(localized: "Numéro de série identique sur le véhicule et les papiers")
        case "doc.noLien": return String(localized: "Absence de gage ou d’opposition déclarée par le vendeur")
        case "doc.keys": return String(localized: "Nombre de clés et double fournis")
        case "doc.technicalInspection": return String(localized: "Contrôle technique présenté et daté")
        case "hist.serviceBook": return String(localized: "Carnet d’entretien présenté")
        case "hist.invoices": return String(localized: "Factures d’entretien présentées")
        case "hist.ownersCount": return String(localized: "Nombre de propriétaires précédents indiqué")
        case "hist.accidents": return String(localized: "Accidents ou sinistres déclarés par le vendeur")
        case "ext.body": return String(localized: "Carrosserie : alignements et jeux entre les panneaux")
        case "ext.paint": return String(localized: "Peinture : différences de teinte ou reprises")
        case "ext.tires": return String(localized: "Pneus : usure et date de fabrication")
        case "ext.rust": return String(localized: "Corrosion visible")
        case "ext.glass": return String(localized: "Vitrages et pare-brise")
        case "ext.fairing": return String(localized: "Carénages : fissures ou traces de chute")
        case "ext.frame": return String(localized: "Cadre et butées de direction")
        case "ext.chassisRust": return String(localized: "Châssis : corrosion et soudures")
        case "mech.coldStart": return String(localized: "Démarrage à froid")
        case "mech.leaks": return String(localized: "Fuites visibles sous le véhicule")
        case "mech.brakes": return String(localized: "Freins : disques et plaquettes")
        case "mech.timingBelt": return String(localized: "Distribution : date du dernier remplacement")
        case "mech.battery": return String(localized: "Batterie : âge et bornes")
        case "mech.exhaust": return String(localized: "Échappement : fumée et bruit")
        case "mech.suspension": return String(localized: "Suspension et amortisseurs")
        case "mech.variator": return String(localized: "Variateur et courroie : date du dernier remplacement")
        case "mech.chain": return String(localized: "Kit chaîne : tension et usure")
        case "equip.lights": return String(localized: "Éclairage et clignotants")
        case "equip.dashboard": return String(localized: "Tableau de bord : voyants allumés")
        case "equip.airConditioning": return String(localized: "Climatisation")
        case "equip.windows": return String(localized: "Vitres, rétroviseurs et verrouillage")
        case "equip.spareWheel": return String(localized: "Roue de secours ou kit de réparation")
        case "equip.accessories": return String(localized: "Accessoires fournis")
        case "test.idle": return String(localized: "Ralenti stable")
        case "test.gearbox": return String(localized: "Boîte et embrayage à l’essai")
        case "test.braking": return String(localized: "Freinage en ligne")
        case "test.straightLine": return String(localized: "Tenue de cap en ligne droite")
        case "test.noises": return String(localized: "Bruits anormaux à l’essai")
        case "boat.hull": return String(localized: "Coque : chocs, osmose ou réparations")
        case "boat.gelcoat": return String(localized: "Gelcoat ou flotteurs : état général")
        case "boat.deck": return String(localized: "Pont et tableau arrière")
        case "boat.upholstery": return String(localized: "Sellerie et bâches")
        case "boat.engineStart": return String(localized: "Moteur : démarrage et témoin de refroidissement")
        case "boat.engineHours": return String(localized: "Heures moteur relevées")
        case "boat.cooling": return String(localized: "Circuit de refroidissement et turbine")
        case "boat.propeller": return String(localized: "Hélice et embase")
        case "boat.anodes": return String(localized: "Anodes")
        case "boat.bilge": return String(localized: "Cale et pompe de cale")
        case "boat.safetyGear": return String(localized: "Armement de sécurité")
        case "boat.electronics": return String(localized: "Électronique de bord")
        case "boat.battery": return String(localized: "Batteries et coupe-circuit")
        case "boat.trailer": return String(localized: "Remorque fournie : état et papiers")
        case "boat.seaTrial": return String(localized: "Essai en mer")
        case "boat.steering": return String(localized: "Direction et commandes")
        case "boat.vibrations": return String(localized: "Vibrations à différents régimes")
        case "trailer.floor": return String(localized: "Plancher ou berceau")
        case "trailer.sealing": return String(localized: "Étanchéité (caravane)")
        case "trailer.bearings": return String(localized: "Roulements : jeu et bruit")
        case "trailer.coupling": return String(localized: "Tête d’attelage et câble de rupture")
        case "trailer.brake": return String(localized: "Frein à inertie et frein de parc")
        case "trailer.lights": return String(localized: "Feux et prise électrique")
        case "trailer.jockeyWheel": return String(localized: "Roue jockey")
        case "trailer.spareWheel": return String(localized: "Roue de secours")
        case "camper.sealing": return String(localized: "Étanchéité de la cellule : traces d’humidité")
        case "camper.roof": return String(localized: "Toit et lanterneaux")
        case "camper.gas": return String(localized: "Circuit de gaz")
        case "camper.water": return String(localized: "Circuit d’eau et pompe")
        case "camper.fridge": return String(localized: "Réfrigérateur")
        case "camper.heating": return String(localized: "Chauffage et chauffe-eau")
        case "camper.auxBattery": return String(localized: "Batterie cellule")
        default: return key
        }
    }
}
