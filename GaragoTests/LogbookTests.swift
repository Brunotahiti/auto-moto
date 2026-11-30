import CarnetCore
import SwiftData
import XCTest
@testable import Garago

@MainActor
final class LogbookTests: XCTestCase {
    private var bed: TestBed!

    override func setUp() async throws { bed = TestBed() }
    override func tearDown() async throws { bed.cleanup() }

    func testCarnetVideAuPremierDemarrage() {
        XCTAssertEqual(bed.environment.phase, .ready)
        XCTAssertTrue(bed.logbook.vehicles.isEmpty)
        XCTAssertTrue(bed.logbook.exportData(settings: nil).counts.values.allSatisfy { $0 == 0 })
    }

    func testTypesDeVehiculesEtCompteurs() {
        let car = bed.vehicle("Voiture", .car)
        let scooter = bed.vehicle("Scooter", .scooter)
        let boat = bed.vehicle("Bateau", .boat)
        let trailer = bed.vehicle("Remorque", .trailer)
        let pickup = bed.vehicle("Pickup", .truck, unit: .miles)
        XCTAssertEqual(car.meterConfig, .distance)
        XCTAssertEqual(scooter.meterConfig, .distance)
        XCTAssertEqual(boat.meterConfig, .hours)
        XCTAssertEqual(trailer.meterConfig, MeterConfig.none)
        XCTAssertEqual(trailer.energy, EnergyKind.none)

        bed.logbook.context.insert(Reading(vehicleUID: car.uid, kind: .distance, date: date(2026, 11, 1), value: 52_480))
        bed.logbook.context.insert(Reading(vehicleUID: boat.uid, kind: .hours, date: date(2026, 11, 1), value: 312.5))
        // Saisie en miles : stockée en kilomètres.
        let stored: Double = try! XCTUnwrap(MeterField.value("12000", kind: .distance, unit: pickup.distanceUnit))
        bed.logbook.context.insert(Reading(vehicleUID: pickup.uid, kind: .distance, date: date(2026, 11, 1), value: stored))
        bed.environment.dataDidChange()

        XCTAssertEqual(bed.logbook.current(.distance, vehicleUID: car.uid)?.value, 52_480)
        XCTAssertEqual(bed.logbook.current(.hours, vehicleUID: boat.uid)?.value, 312.5)
        XCTAssertNil(bed.logbook.current(.distance, vehicleUID: boat.uid))
        XCTAssertNil(bed.logbook.current(.distance, vehicleUID: trailer.uid))
        XCTAssertEqual(stored, 19_312.128, accuracy: 0.001)
        XCTAssertEqual(MeterField.text(stored, kind: .distance, unit: .miles), "12000")
    }

    func testChangementDUniteSansPerte() throws {
        let pickup = bed.vehicle("Pickup", .truck, unit: .miles)
        let stored: Double = try XCTUnwrap(MeterField.value("12000", kind: .distance, unit: .miles))
        let reading = Reading(vehicleUID: pickup.uid, kind: .distance, date: date(2026, 11, 1), value: stored)
        bed.logbook.context.insert(reading)
        pickup.distanceUnit = .kilometers
        bed.environment.dataDidChange()
        // L'unité d'affichage change, la donnée enregistrée non.
        XCTAssertEqual(reading.value, stored)
        XCTAssertEqual(Fmt.distance(km: reading.value, unit: pickup.distanceUnit, locale: Locale(identifier: "en_US")), "19,312 km")
        pickup.distanceUnit = .miles
        XCTAssertEqual(reading.value, stored)
        XCTAssertEqual(Fmt.distance(km: reading.value, unit: pickup.distanceUnit, locale: Locale(identifier: "en_US")), "12,000 mi")
    }

    func testPersistanceCreationModificationSuppression() throws {
        let scooter = bed.vehicle("Scooter 125", .scooter)
        let service = bed.service(scooter, on: date(2026, 11, 15), category: .variator, minor: 27_572, km: 12_480)
        service.provider = "Garage du Lagon Fictif"
        bed.environment.dataDidChange()
        bed.relaunch()

        var reloaded: ServiceRecord = try XCTUnwrap(bed.logbook.fetch(ServiceRecord.self).first)
        XCTAssertEqual(reloaded.provider, "Garage du Lagon Fictif")
        XCTAssertEqual(reloaded.money, Money(minor: 27_572, currency: "XPF"))
        XCTAssertEqual(bed.logbook.vehicles.first?.name, "Scooter 125")
        XCTAssertEqual(bed.logbook.current(.distance, vehicleUID: reloaded.vehicleUID)?.value, 12_480)

        reloaded.amountMinor = 30_000
        bed.environment.dataDidChange()
        bed.relaunch()
        reloaded = try XCTUnwrap(bed.logbook.fetch(ServiceRecord.self).first)
        XCTAssertEqual(reloaded.amountMinor, 30_000)

        bed.logbook.delete(reloaded)
        bed.environment.dataDidChange()
        bed.relaunch()
        XCTAssertTrue(bed.logbook.fetch(ServiceRecord.self).isEmpty)
        // Le relevé lié à l'entretien disparaît avec lui.
        XCTAssertTrue(bed.logbook.fetch(Reading.self).isEmpty)
    }

    func testAncienEntretienImporteSansReculDuCompteur() {
        let car = bed.vehicle("Voiture", .car)
        bed.logbook.context.insert(Reading(vehicleUID: car.uid, kind: .distance, date: date(2026, 11, 15), value: 52_480))
        // Facture de 2024 saisie après coup.
        XCTAssertEqual(bed.logbook.consistency(vehicleUID: car.uid, kind: .distance, date: date(2024, 3, 2), value: 21_000, replacing: nil), .consistent)
        bed.service(car, on: date(2024, 3, 2), km: 21_000)
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.current(.distance, vehicleUID: car.uid)?.value, 52_480)
        // Une baisse dans la chronologie est signalée pour confirmation.
        let drop = bed.logbook.consistency(vehicleUID: car.uid, kind: .distance, date: date(2026, 11, 20), value: 50_000, replacing: nil)
        XCTAssertNotNil(ReadingText.dropMessage(drop, kind: .distance, unit: .kilometers))
    }

    func testModificationEtSuppressionRecalculentLesEcheances() throws {
        let car = bed.vehicle("Voiture", .car)
        let reminder = Reminder(vehicleUID: car.uid, title: "Révision")
        reminder.dueDistanceKm = 60_000
        bed.logbook.context.insert(reminder)
        let reading = Reading(vehicleUID: car.uid, kind: .distance, date: date(2026, 11, 1), value: 60_200)
        bed.logbook.context.insert(reading)
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.status(of: reminder).state, .due)
        // Correction du relevé : l'échéance est recalculée.
        reading.value = 59_700
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.status(of: reminder).state, .soon)
        // Suppression du relevé : plus de valeur courante, le seuil ne peut plus être évalué.
        bed.logbook.context.delete(reading)
        bed.environment.dataDidChange()
        let status = bed.logbook.status(of: reminder)
        XCTAssertEqual(status.state, .ok)
        XCTAssertTrue(status.missingReading)
    }

    func testRappelsParDateDistanceEtHeures() {
        let boat = bed.vehicle("Bateau", .boat)
        boat.meterConfig = .both
        bed.logbook.context.insert(Reading(vehicleUID: boat.uid, kind: .hours, date: date(2026, 11, 1), value: 318))
        bed.logbook.context.insert(Reading(vehicleUID: boat.uid, kind: .distance, date: date(2026, 11, 1), value: 900))
        let byHours = Reminder(vehicleUID: boat.uid, title: "Révision moteur")
        byHours.dueHours = 320
        let byDate = Reminder(vehicleUID: boat.uid, title: "Assurance")
        byDate.dueDate = Calendar.current.date(byAdding: .day, value: -3, to: Date())
        let byDistance = Reminder(vehicleUID: boat.uid, title: "Embase")
        byDistance.dueDistanceKm = 5_000
        for reminder in [byHours, byDate, byDistance] { bed.logbook.context.insert(reminder) }
        bed.environment.dataDidChange()
        let open = bed.logbook.openReminders(vehicleUID: boat.uid)
        XCTAssertEqual(open.map(\.reminder.title), ["Assurance", "Révision moteur", "Embase"])
        XCTAssertEqual(open.map(\.status.state), [.due, .soon, .ok])
    }

    func testTotauxSansDoubleComptage() {
        let car = bed.vehicle("Voiture", .car)
        bed.service(car, on: date(2026, 3, 1), minor: 25_000, currency: "XPF")
        bed.service(car, on: date(2026, 4, 1), minor: 8_990, currency: "EUR")
        let fuel = Fuel(vehicleUID: car.uid, date: date(2026, 4, 2), liters: 40, isFull: true, currency: "XPF")
        fuel.amountMinor = 7_000
        let charge = Charge(vehicleUID: car.uid, date: date(2026, 4, 3), kWh: 9, currency: "USD")
        charge.amountMinor = 0
        let expense = Expense(vehicleUID: car.uid, date: date(2026, 4, 4), category: .parking, currency: "USD")
        expense.amountMinor = 1_250
        let unknown = Expense(vehicleUID: car.uid, date: date(2026, 4, 5), category: .toll, currency: "XPF")
        for model in [fuel, charge, expense, unknown] as [any PersistentModel] { bed.logbook.context.insert(model) }
        bed.environment.dataDidChange()

        let entries = bed.logbook.ledgerEntries()
        XCTAssertEqual(entries.count, 6)
        XCTAssertEqual(Set(entries.map(\.id)).count, 6)
        let totals = Ledger.totals(entries)
        XCTAssertEqual(totals.amount("XPF"), 32_000)
        XCTAssertEqual(totals.amount("EUR"), 8_990)
        XCTAssertEqual(totals.amount("USD"), 1_250)
        // Montant absent ≠ zéro : la recharge gratuite compte pour 0, le péage sans montant n'est pas compté.
        XCTAssertEqual(entries.first { $0.id == charge.uid }?.money, Money(minor: 0, currency: "USD"))
        XCTAssertNil(entries.first { $0.id == unknown.uid }?.money)
        XCTAssertTrue(Ledger.filter(entries, interval: DateInterval(start: date(2020, 1, 1), end: date(2020, 12, 31))).isEmpty)
    }

    func testPleinsEtRechargesPourUnHybrideRechargeable() throws {
        let car = bed.vehicle("Hybride", .car)
        car.energy = .plugInHybrid
        XCTAssertTrue(car.energy.usesFuel && car.energy.usesCharging)
        for (day, km, liters, full) in [(1, 10_000.0, 40.0, true), (10, 10_300.0, 15.0, false), (20, 10_600.0, 27.0, true)] {
            let fuel = Fuel(vehicleUID: car.uid, date: date(2026, 1, day), liters: liters, isFull: full, currency: "XPF")
            bed.logbook.context.insert(fuel)
            bed.logbook.setLinkedReading(vehicleUID: car.uid, source: .fuel, sourceUID: fuel.uid, date: fuel.date, kind: .distance, value: km, confirmedDrop: false)
        }
        for (day, km, kWh) in [(2, 10_050.0, 9.0), (21, 10_650.0, 30.0)] {
            let charge = Charge(vehicleUID: car.uid, date: date(2026, 1, day), kWh: kWh, currency: "XPF")
            charge.amountMinor = 0
            bed.logbook.context.insert(charge)
            bed.logbook.setLinkedReading(vehicleUID: car.uid, source: .charge, sourceUID: charge.uid, date: charge.date, kind: .distance, value: km, confirmedDrop: false)
        }
        bed.environment.dataDidChange()
        let fuelResult = try Consumption.fuel(bed.logbook.fuelFills(vehicleUID: car.uid, kind: .distance)).get()
        XCTAssertEqual(fuelResult.per100, 7.0, accuracy: 0.001)
        let chargeResult = try Consumption.charging(bed.logbook.chargeSessions(vehicleUID: car.uid)).get()
        XCTAssertEqual(chargeResult.per100, 5.0, accuracy: 0.001)
    }

    func testRechercheParReference() {
        let car = bed.vehicle("Voiture", .car)
        let service = bed.service(car, on: date(2026, 6, 2), category: .brakes)
        let line = ServiceLine(serviceUID: service.uid, kind: .part, label: "Jeu de plaquettes avant", position: 0)
        line.reference = "PL-AV-8841"
        bed.logbook.context.insert(line)
        bed.environment.dataDidChange()
        let lines = bed.logbook.lines(serviceUID: service.uid)
        XCTAssertTrue(TextSearch.matches(query: "pl-av-8841", fields: [ServiceText.title(service)] + lines.map(\.reference)))
        XCTAssertFalse(TextSearch.matches(query: "courroie", fields: [ServiceText.title(service)] + lines.map(\.reference) + lines.map(\.label)))
    }

    func testSuppressionDUnVehiculeEnCascadeAvecPieces() throws {
        let car = bed.vehicle("Voiture", .car)
        let other = bed.vehicle("Scooter", .scooter)
        let service = bed.service(car, on: date(2026, 6, 2), km: 1_000)
        let stored = try bed.environment.files.importData(try XCTUnwrap(Fixtures.image(Fixtures.xpfLines).jpegData(compressionQuality: 0.8)), originalName: "facture.jpg")
        bed.logbook.addAttachment(stored, owner: .service, ownerUID: service.uid)
        let document = VehicleDocument(vehicleUID: car.uid, section: .insurance, title: "Assurance")
        bed.logbook.context.insert(document)
        let reminder = Reminder(vehicleUID: car.uid, title: "Assurance")
        reminder.documentUID = document.uid
        bed.logbook.context.insert(reminder)
        bed.service(other, on: date(2026, 6, 3))
        bed.environment.dataDidChange()
        XCTAssertTrue(bed.environment.files.exists(stored.fileName))

        bed.logbook.delete(car)
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.vehicles.map(\.name), ["Scooter"])
        XCTAssertEqual(bed.logbook.fetch(ServiceRecord.self).count, 1)
        XCTAssertTrue(bed.logbook.fetch(Attachment.self).isEmpty)
        XCTAssertTrue(bed.logbook.fetch(Reminder.self).isEmpty)
        XCTAssertTrue(bed.logbook.fetch(VehicleDocument.self).isEmpty)
        XCTAssertTrue(bed.logbook.fetch(Reading.self).isEmpty)
        XCTAssertFalse(bed.environment.files.exists(stored.fileName))
    }

    func testInspectionConvertieEnVehicule() throws {
        let inspection = Inspection(title: "Annonce bateau", kind: .boat, currency: "XPF")
        inspection.brand = "Lagon"; inspection.year = 2019; inspection.askingPriceMinor = 1_800_000; inspection.meterHours = 240
        bed.logbook.context.insert(inspection)
        for (index, item) in InspectionTemplate.items(for: .boat).enumerated() {
            bed.logbook.context.insert(InspectionItem(inspectionUID: inspection.uid, section: item.section, templateKey: item.key, position: index))
        }
        bed.environment.dataDidChange()
        // Les inspections ne comptent pas dans les véhicules.
        XCTAssertTrue(bed.logbook.vehicles.isEmpty)

        let vehicle = bed.logbook.convert(inspection)
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.vehicles.count, 1)
        XCTAssertEqual(vehicle.kind, .boat)
        XCTAssertEqual(vehicle.purchasePrice, Money(minor: 1_800_000, currency: "XPF"))
        XCTAssertEqual(bed.logbook.current(.hours, vehicleUID: vehicle.uid)?.value, 240)
        XCTAssertEqual(inspection.convertedVehicleUID, vehicle.uid)
        XCTAssertEqual(bed.logbook.fetch(Inspection.self).count, 1)
        XCTAssertFalse(bed.logbook.items(inspectionUID: inspection.uid).isEmpty)
    }

    func testAccesGratuitApresRevocation() {
        let free = TestBed(pro: false)
        defer { free.cleanup() }
        let first = free.vehicle("Voiture", .car)
        let second = free.vehicle("Bateau", .boat)
        second.createdAt = first.createdAt.addingTimeInterval(10)
        free.service(second, on: date(2026, 1, 1), hours: 100)
        free.environment.dataDidChange()
        let vehicles = free.logbook.vehicles
        // Sans Pro et avec deux véhicules : l'utilisateur doit choisir.
        XCTAssertTrue(free.environment.mustChooseActiveVehicle(vehicles))
        free.environment.settings.freeActiveVehicleUID = second.uid
        XCTAssertFalse(free.environment.mustChooseActiveVehicle(vehicles))
        XCTAssertTrue(free.environment.canEdit(second, among: vehicles))
        XCTAssertFalse(free.environment.canEdit(first, among: vehicles))
        // Toutes les données restent là et restent sauvegardables.
        XCTAssertEqual(free.logbook.exportData(settings: nil).vehicles.count, 2)
        XCTAssertEqual(free.logbook.fetch(ServiceRecord.self).count, 1)
        // L'utilisateur peut choisir un autre véhicule actif.
        free.environment.settings.freeActiveVehicleUID = first.uid
        XCTAssertTrue(free.environment.canEdit(first, among: vehicles))
    }

    func testDocumentExpire() {
        let car = bed.vehicle("Voiture", .car)
        let document = VehicleDocument(vehicleUID: car.uid, section: .warranty, title: "Garantie")
        document.expiry = Calendar.current.date(byAdding: .day, value: -10, to: Date())
        bed.logbook.context.insert(document)
        let reminder = Reminder(vehicleUID: car.uid, title: "Expiration : Garantie")
        reminder.documentUID = document.uid
        reminder.dueDate = document.expiry
        bed.logbook.context.insert(reminder)
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.status(of: reminder).state, .due)
        XCTAssertEqual(bed.logbook.notices().count, 1)
        bed.logbook.delete(document)
        bed.environment.dataDidChange()
        XCTAssertTrue(bed.logbook.fetch(Reminder.self).isEmpty)
    }
}
