#if DEBUG
import CarnetCore
import Foundation
import SwiftData
import UIKit

/// Carnet de démonstration, entièrement fictif, pour les captures d'écran et les tests
/// d'interface. Il vit dans un dossier temporaire : le carnet réel n'est jamais touché.
@MainActor
enum DemoData {
    private static var french: Bool { Locale.current.language.languageCode?.identifier == "fr" }
    private static func t(_ fr: String, _ en: String) -> String { french ? fr : en }

    private static func ago(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }

    /// Texte d'une facture fictive (aucun prestataire ni client réel).
    static var invoiceLines: [(String, String)] {
        french ? [
            ("GARAGE DU LAGON FICTIF", ""), ("BP 0000 - 98700 Papeete", ""), ("FACTURE N° F-2026-0412", ""),
            ("Date : 15/11/2026", ""), ("Scooter 125 - Kilométrage : 12 480 km", ""), ("", ""),
            ("Révision 12 000 km", "8 500"), ("Courroie de variateur réf. CV-125-A", "6 900"), ("Main-d'œuvre 1,5 h", "9 000"), ("", ""),
            ("Total HT", "24 400 F CFP"), ("TVA 13 %", "3 172 F CFP"), ("TOTAL TTC", "27 572 F CFP"), ("", ""),
            ("Payé par carte - Merci de votre visite", ""),
        ] : [
            ("SAMPLE LAGOON GARAGE", ""), ("PO Box 0000 - Sampletown", ""), ("INVOICE #F-2026-0412", ""),
            ("Invoice date: November 15, 2026", ""), ("Scooter 125 - Odometer: 7,755 mi", ""), ("", ""),
            ("12,000 km service", "USD 85.00"), ("Drive belt ref. CV-125-A", "USD 69.00"), ("Labor 1.5 h", "USD 90.00"), ("", ""),
            ("Subtotal", "USD 244.00"), ("Sales tax", "USD 19.52"), ("Total due", "USD 263.52"), ("", ""),
            ("Paid by card - Thank you", ""),
        ]
    }

    /// Image d'une facture fictive, pour le scan de démonstration et les tests de lecture.
    static func invoiceImage(lines: [(String, String)]? = nil) -> UIImage {
        let size = CGSize(width: 1_240, height: 1_754)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            var y: CGFloat = 120
            for (index, line) in (lines ?? invoiceLines).enumerated() {
                let font: UIFont = index == 0 ? .boldSystemFont(ofSize: 52) : .systemFont(ofSize: 36, weight: line.0.uppercased() == line.0 && !line.0.isEmpty ? .semibold : .regular)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
                (line.0 as NSString).draw(at: CGPoint(x: 110, y: y), withAttributes: attributes)
                if !line.1.isEmpty {
                    let width: CGFloat = (line.1 as NSString).size(withAttributes: attributes).width
                    (line.1 as NSString).draw(at: CGPoint(x: size.width - 110 - width, y: y), withAttributes: attributes)
                }
                y += index == 0 ? 90 : 68
            }
        }
    }

    static func seed(into environment: AppEnvironment) {
        guard let logbook = environment.logbook, logbook.vehicles.isEmpty else { return }
        let context: ModelContext = logbook.context
        let currency: String = french ? "XPF" : "USD"
        environment.settings.defaultCurrency = currency

        func amount(_ xpf: Int) -> Int { currency == "XPF" ? xpf : Int((Double(xpf) / 1.1).rounded()) }

        // Voiture hybride rechargeable, en kilomètres (ou en miles pour la version anglaise).
        let car = Vehicle(name: t("Berline familiale", "Family sedan"), kind: .car)
        car.brand = "Exemplar"; car.model = "Horizon"; car.year = 2021; car.energy = .plugInHybrid
        car.distanceUnit = french ? .kilometers : .miles
        car.plate = "000-DEMO"; car.vin = "VF0DEMO0000000001"
        car.purchaseDate = ago(900); car.purchasePriceMinor = amount(3_200_000); car.purchaseCurrency = currency
        car.annualBudgetMinor = amount(260_000); car.budgetCurrency = currency
        car.estimatedResaleMinor = amount(2_300_000); car.estimatedResaleCurrency = currency
        car.createdAt = ago(900)
        context.insert(car)

        let scooter = Vehicle(name: t("Scooter 125", "Scooter 125"), kind: .scooter)
        scooter.brand = "Citadin"; scooter.model = "S125"; scooter.year = 2023
        scooter.createdAt = ago(400)
        context.insert(scooter)

        let boat = Vehicle(name: t("Semi-rigide", "RIB boat"), kind: .boat)
        boat.brand = "Lagon"; boat.model = "550"; boat.year = 2019
        boat.createdAt = ago(300)
        context.insert(boat)

        let trailer = Vehicle(name: t("Remorque bateau", "Boat trailer"), kind: .trailer)
        trailer.createdAt = ago(299)
        context.insert(trailer)

        // Capture d'écran : `-vehicule 0…3` choisit le véhicule affiché (voiture, scooter, bateau, remorque).
        let shown: Vehicle = [car, scooter, boat, trailer][min(3, max(0, Int(LaunchConfiguration.argument("vehicule") ?? "0") ?? 0))]
        environment.settings.selectedVehicleUID = shown.uid
        environment.settings.freeActiveVehicleUID = car.uid

        func reading(_ vehicle: Vehicle, _ kind: MeterKind, _ days: Int, _ value: Double, source: ReadingSource = .manual, sourceUID: UUID? = nil) {
            let r = Reading(vehicleUID: vehicle.uid, kind: kind, date: ago(days), value: value, source: source, sourceUID: sourceUID)
            r.createdAt = ago(days)
            context.insert(r)
        }

        @discardableResult
        func service(_ vehicle: Vehicle, _ days: Int, _ category: ServiceCategory, _ provider: String, _ minor: Int?, summary: String = "",
                     km: Double? = nil, hours: Double? = nil, lines: [(ServiceLineKind, String, String, Int)] = []) -> ServiceRecord {
            let s = ServiceRecord(vehicleUID: vehicle.uid, date: ago(days), category: category, currency: currency)
            s.provider = provider; s.amountMinor = minor.map(amount); s.summary = summary; s.createdAt = ago(days)
            context.insert(s)
            if let km { reading(vehicle, .distance, days, km, source: .service, sourceUID: s.uid) }
            if let hours { reading(vehicle, .hours, days, hours, source: .service, sourceUID: s.uid) }
            for (index, line) in lines.enumerated() {
                let l = ServiceLine(serviceUID: s.uid, kind: line.0, label: line.1, position: index)
                l.reference = line.2; l.amountMinor = amount(line.3)
                context.insert(l)
            }
            return s
        }

        let garage: String = t("Garage du Lagon (fictif)", "Lagoon Garage (sample)")
        let tires: String = t("Pneus Express Démo", "Sample Tire Shop")

        // Voiture : deux ans d'historique.
        reading(car, .distance, 720, 21_400)
        service(car, 640, .service, garage, 38_500, summary: t("Révision des 30 000 km", "30,000 km service"), km: 30_150)
        service(car, 470, .tires, tires, 62_000, summary: t("Deux pneus avant", "Two front tires"), km: 36_900,
                lines: [(.part, t("Pneu 205/55 R16", "Tire 205/55 R16"), "PN-20555-16", 26_000), (.labor, t("Montage et équilibrage", "Fitting and balancing"), "", 10_000)])
        service(car, 300, .technicalInspection, t("Centre de contrôle Démo", "Sample Inspection Center"), 9_500, km: 42_300)
        service(car, 180, .brakes, garage, 27_800, summary: t("Plaquettes avant", "Front brake pads"), km: 46_050,
                lines: [(.part, t("Jeu de plaquettes avant", "Front pad set"), "PL-AV-8841", 12_800), (.labor, t("Main-d’œuvre", "Labor"), "", 15_000)])
        service(car, 42, .oilChange, garage, 18_900, summary: t("Vidange et filtre à huile", "Oil and filter change"), km: 51_200)
        reading(car, .distance, 3, 52_480)

        // Pleins : complets avec un partiel intermédiaire, pour le calcul de consommation.
        let fills: [(Int, Double, Double, Bool, Int)] = [
            (150, 47_600, 38.0, true, 7_200), (118, 48_250, 36.4, true, 6_950), (96, 48_700, 18.0, false, 3_450),
            (71, 49_300, 31.2, true, 5_980), (40, 50_900, 37.5, true, 7_150), (9, 52_300, 35.1, true, 6_700),
        ]
        for fill in fills {
            let f = Fuel(vehicleUID: car.uid, date: ago(fill.0), liters: fill.2, isFull: fill.3, currency: currency)
            f.amountMinor = amount(fill.4); f.station = t("Station Démo", "Sample Station"); f.createdAt = ago(fill.0)
            context.insert(f)
            reading(car, .distance, fill.0, fill.1, source: .fuel, sourceUID: f.uid)
        }
        for charge in [(130, 9.8, 420, 48_050.0), (100, 10.4, 450, 48_640.0), (60, 9.1, 0, 49_900.0), (20, 10.9, 470, 51_700.0)] {
            let c = Charge(vehicleUID: car.uid, date: ago(charge.0), kWh: charge.1, currency: currency)
            reading(car, .distance, charge.0, charge.3, source: .charge, sourceUID: c.uid)
            c.amountMinor = amount(charge.2); c.place = charge.2 == 0 ? t("Borne gratuite du centre commercial", "Free mall charger") : t("À la maison", "At home")
            c.createdAt = ago(charge.0)
            context.insert(c)
        }
        for expense in [(330, ExpenseCategory.insurance, 86_000, t("Assurance annuelle", "Annual insurance")),
                        (200, .tax, 12_000, t("Vignette", "Registration fee")),
                        (88, .parking, 2_400, t("Parking aéroport", "Airport parking")),
                        (35, .cleaning, 3_500, t("Nettoyage intérieur", "Interior cleaning")),
                        (12, .toll, 800, t("Péage", "Toll"))] {
            let e = Expense(vehicleUID: car.uid, date: ago(expense.0), category: expense.1, currency: currency)
            e.amountMinor = amount(expense.2); e.label = expense.3; e.createdAt = ago(expense.0)
            context.insert(e)
        }

        func reminder(_ vehicle: Vehicle, _ title: String, _ category: ServiceCategory?, inDays: Int? = nil, km: Double? = nil, hours: Double? = nil) {
            let r = Reminder(vehicleUID: vehicle.uid, title: title)
            r.categoryRaw = category?.rawValue
            r.dueDate = inDays.map { ago(-$0) }
            r.dueDistanceKm = km; r.dueHours = hours
            context.insert(r)
        }
        reminder(car, t("Contrôle technique", "Vehicle inspection"), .technicalInspection, inDays: 18)
        reminder(car, t("Révision des 60 000 km", "60,000 km service"), .service, inDays: 210, km: 60_000)
        reminder(car, t("Liquide de frein", "Brake fluid"), .brakes, inDays: -6)

        let insurance = VehicleDocument(vehicleUID: car.uid, section: .insurance, title: t("Attestation d’assurance", "Insurance certificate"))
        insurance.date = ago(330); insurance.expiry = ago(-35)
        context.insert(insurance)
        let registration = VehicleDocument(vehicleUID: car.uid, section: .registration, title: t("Carte grise", "Registration document"))
        registration.date = ago(900)
        context.insert(registration)
        let expiredWarranty = VehicleDocument(vehicleUID: car.uid, section: .warranty, title: t("Garantie constructeur", "Manufacturer warranty"))
        expiredWarranty.expiry = ago(170)
        context.insert(expiredWarranty)

        // Scooter.
        reading(scooter, .distance, 380, 1_200)
        service(scooter, 200, .service, garage, 14_500, summary: t("Révision des 6 000 km", "6,000 km service"), km: 6_050)
        service(scooter, 15, .variator, garage, 27_572, summary: t("Courroie et galets de variateur", "Drive belt and variator rollers"), km: 12_480,
                lines: [(.part, t("Courroie de variateur", "Drive belt"), "CV-125-A", 6_900), (.labor, t("Main-d’œuvre", "Labor"), "", 9_000)])
        reminder(scooter, t("Vidange", "Oil change"), .oilChange, km: 13_000)

        // Bateau suivi en heures.
        reading(boat, .hours, 290, 248)
        service(boat, 120, .impeller, t("Chantier Naval Démo", "Sample Boatyard"), 32_000, summary: t("Turbine de pompe à eau", "Water pump impeller"), hours: 298)
        service(boat, 30, .anodes, t("Chantier Naval Démo", "Sample Boatyard"), 12_400, hours: 312.5)
        reminder(boat, t("Révision moteur", "Engine service"), .service, hours: 320)
        for fill in [(60, 300.0, 82.0), (28, 312.5, 96.0)] {
            let f = Fuel(vehicleUID: boat.uid, date: ago(fill.0), liters: fill.2, isFull: true, currency: currency)
            f.amountMinor = amount(Int(fill.2 * 185)); f.createdAt = ago(fill.0)
            context.insert(f)
            reading(boat, .hours, fill.0, fill.1, source: .fuel, sourceUID: f.uid)
        }

        // Remorque sans compteur.
        service(trailer, 150, .bearings, garage, 9_800, summary: t("Graissage des roulements", "Bearing greasing"))
        reminder(trailer, t("Contrôle des feux", "Light check"), .lights, inDays: 60)

        // Inspection d'occasion en cours.
        let inspection = Inspection(title: t("Annonce scooter 300", "Scooter 300 listing"), kind: .scooter, currency: currency)
        inspection.brand = "Citadin"; inspection.model = "S300"; inspection.year = 2020
        inspection.askingPriceMinor = amount(520_000); inspection.meterKm = 18_400
        context.insert(inspection)
        for (index, item) in InspectionTemplate.items(for: .scooter).enumerated() {
            let it = InspectionItem(inspectionUID: inspection.uid, section: item.section, templateKey: item.key, position: index)
            if index < 9 { it.state = .observed }
            if index == 3 { it.state = .notApplicable }
            if index == 6 { it.note = t("Pneu arrière à remplacer bientôt", "Rear tire to replace soon") }
            context.insert(it)
        }
        for (index, repair) in [(t("Pneu arrière", "Rear tire"), 14_000), (t("Révision", "Service"), 18_000)].enumerated() {
            let r = InspectionRepair(inspectionUID: inspection.uid, label: repair.0, currency: currency, position: index)
            r.amountMinor = amount(repair.1)
            context.insert(r)
        }

        environment.dataDidChange()
    }
}
#endif
