import CarnetCore
import SwiftData
import XCTest
@testable import Garago

/// Deuxième lot : budget, CSV, scénario de revente, prévisions, widget et raccourcis.
@MainActor
final class SecondLotTests: XCTestCase {
    private var bed: TestBed!

    override func setUp() async throws { bed = TestBed() }
    override func tearDown() async throws { bed.cleanup() }

    private func text(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

    func testExportCSVDesDepenses() throws {
        let car = bed.vehicle("Berline ; \"famille\"", .car)
        let other = bed.vehicle("Scooter", .scooter)
        let service = bed.service(car, on: date(2026, 3, 1), category: .brakes, minor: 27_800, currency: "XPF")
        service.provider = "Garage du Lagon"
        let fuel = Fuel(vehicleUID: car.uid, date: date(2026, 3, 5), liters: 37.5, isFull: true, currency: "EUR")
        fuel.amountMinor = 6_590
        let charge = Charge(vehicleUID: car.uid, date: date(2026, 3, 6), kWh: 9.8, currency: "USD")
        charge.amountMinor = 0
        let expense = Expense(vehicleUID: car.uid, date: date(2026, 3, 7), category: .toll, currency: "XPF")
        for model in [fuel, charge, expense] as [any PersistentModel] { bed.logbook.context.insert(model) }
        bed.service(other, on: date(2026, 3, 2), minor: 5_000)
        bed.environment.dataDidChange()

        let csv = text(CSVExport.expenses(bed.logbook, vehicleUIDs: [car.uid]))
        let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}date;vehicule;poste_code;poste;libelle;prestataire;montant;devise;quantite;unite_quantite;fiche_id"))
        XCTAssertEqual(lines.count, 5, "en-tête + 4 fiches du véhicule choisi")
        // Nom avec séparateur et guillemets correctement protégé.
        XCTAssertTrue(lines[1].hasPrefix("2026-03-01;\"Berline ; \"\"famille\"\"\";maintenance;"))
        XCTAssertTrue(lines[1].contains(";Garage du Lagon;27800;XPF;;;"))
        XCTAssertTrue(lines[2].contains(";65.90;EUR;37.50;L;"))
        // Recharge gratuite : montant 0, pas vide.
        XCTAssertTrue(lines[3].contains(";0.00;USD;9.80;kWh;"))
        // Montant absent : colonnes montant et devise vides.
        XCTAssertTrue(lines[4].contains(";expense.toll;"))
        XCTAssertTrue(lines[4].contains(";;;;;"))
        XCTAssertFalse(csv.contains("Scooter"))

        let all = text(CSVExport.expenses(bed.logbook, vehicleUIDs: [car.uid, other.uid]))
        XCTAssertEqual(all.components(separatedBy: "\r\n").filter { !$0.isEmpty }.count, 6)
    }

    func testExportCSVDesReleves() throws {
        let pickup = bed.vehicle("Pickup", .truck, unit: .miles)
        let boat = bed.vehicle("Bateau", .boat)
        bed.logbook.context.insert(Reading(vehicleUID: pickup.uid, kind: .distance, date: date(2026, 4, 1), value: DistanceUnit.miles.toKilometers(12_000)))
        bed.logbook.context.insert(Reading(vehicleUID: boat.uid, kind: .hours, date: date(2026, 4, 2), value: 312.5))
        bed.environment.dataDidChange()
        let lines = text(CSVExport.readings(bed.logbook, vehicleUIDs: [pickup.uid, boat.uid])).components(separatedBy: "\r\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 3)
        // Valeur affichée (miles) et valeur normalisée (km).
        XCTAssertTrue(lines[1].hasPrefix("2026-04-01;Pickup;distance;12000.0;mi;19312.128;km;manual;"))
        XCTAssertTrue(lines[2].hasPrefix("2026-04-02;Bateau;heures;312.5;h;312.500;h;manual;"))

        let urls = try CSVExport.write(bed.logbook, vehicleUIDs: [pickup.uid], includeExpenses: true, includeReadings: true)
        defer { try? FileManager.default.removeItem(at: urls[0].deletingLastPathComponent()) }
        XCTAssertEqual(urls.count, 2)
        XCTAssertTrue(urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) && $0.pathExtension == "csv" })
    }

    func testBudgetEtComparaison() {
        let car = bed.vehicle("Voiture", .car)
        bed.service(car, on: date(2026, 1, 15), minor: 25_000)
        bed.service(car, on: date(2026, 3, 9), minor: 12_000)
        bed.service(car, on: date(2025, 6, 1), minor: 40_000)
        bed.service(car, on: date(2026, 4, 1), minor: 9_000, currency: "EUR")
        bed.environment.dataDidChange()
        let entries = bed.logbook.ledgerEntries().filter { $0.vehicleID == car.uid }
        let status = BudgetCalculator.status(budget: Money(minor: 30_000, currency: "XPF"), year: 2026, entries: entries)
        XCTAssertEqual(status.spentMinor, 37_000)
        XCTAssertEqual(status.remainingMinor, -7_000, "budget dépassé")
        XCTAssertEqual(status.months.map(\.minor).prefix(3), [25_000, 0, 12_000])
        XCTAssertEqual(status.otherCurrencies, [Money(minor: 9_000, currency: "EUR")])
        let previous = BudgetCalculator.status(budget: Money(minor: 30_000, currency: "XPF"), year: 2025, entries: entries)
        XCTAssertEqual(previous.spentMinor, 40_000)
    }

    func testCoutDePossessionReelEtScenarioDistinct() {
        let car = bed.vehicle("Voiture", .car)
        car.purchasePriceMinor = 3_200_000; car.purchaseCurrency = "XPF"
        bed.service(car, on: date(2026, 1, 15), minor: 100_000)
        let fuel = Fuel(vehicleUID: car.uid, date: date(2026, 2, 1), liters: 40, isFull: true, currency: "XPF")
        fuel.amountMinor = 7_000
        bed.logbook.context.insert(fuel)
        bed.environment.dataDidChange()
        let entries = bed.logbook.ledgerEntries()

        let toDate = OwnershipCalculator.compute(purchase: car.purchasePrice, expenses: entries, resale: nil, isScenario: false)
        XCTAssertEqual(toDate.net.amount("XPF"), 3_307_000)
        // Postes retenus : entretien seulement.
        let maintenanceOnly = entries.filter { ChartGroup($0.category) == .maintenance }
        XCTAssertEqual(OwnershipCalculator.compute(purchase: car.purchasePrice, expenses: maintenanceOnly, resale: nil, isScenario: false).net.amount("XPF"), 3_300_000)
        // Prix de revente réel.
        car.salePriceMinor = 2_500_000; car.saleCurrency = "XPF"
        let real = OwnershipCalculator.compute(purchase: car.purchasePrice, expenses: entries, resale: car.salePrice, isScenario: false)
        XCTAssertEqual(real.net.amount("XPF"), 807_000)
        XCTAssertFalse(real.isScenario)
        // Valeur estimée : un scénario distinct, jamais confondu avec le réel.
        car.estimatedResaleMinor = 2_300_000; car.estimatedResaleCurrency = "XPF"
        let scenario = OwnershipCalculator.compute(purchase: car.purchasePrice, expenses: entries, resale: car.estimatedResale, isScenario: true)
        XCTAssertEqual(scenario.net.amount("XPF"), 1_007_000)
        XCTAssertTrue(scenario.isScenario)
    }

    func testPrevisionRecalculeeEtRetiree() throws {
        let car = bed.vehicle("Voiture", .car)
        let now = date(2026, 3, 2)
        var readings: [Reading] = []
        for (month, km) in [(1, 10_000.0), (2, 11_000.0), (3, 12_000.0)] {
            let reading = Reading(vehicleUID: car.uid, kind: .distance, date: date(2026, month, 1), value: km)
            bed.logbook.context.insert(reading)
            readings.append(reading)
        }
        let reminder = Reminder(vehicleUID: car.uid, title: "Révision")
        reminder.dueDistanceKm = 15_000
        bed.logbook.context.insert(reminder)
        bed.environment.dataDidChange()

        let first = try XCTUnwrap(bed.logbook.forecast(for: reminder, now: now))
        XCTAssertEqual(first.lastReadingDate, date(2026, 3, 1))
        XCTAssertLessThan(first.earliest, first.latest)
        // Correction du dernier relevé : la prévision est recalculée.
        readings[2].value = 14_000
        bed.environment.dataDidChange()
        let corrected = try XCTUnwrap(bed.logbook.forecast(for: reminder, now: now))
        XCTAssertLessThan(corrected.latest, first.latest)
        // Suppression d'un relevé : plus assez de données, la prévision est retirée.
        bed.logbook.context.delete(readings[0])
        bed.environment.dataDidChange()
        XCTAssertNil(bed.logbook.forecast(for: reminder, now: now))
        // Un rappel sans seuil de compteur n'a pas de prévision.
        let dated = Reminder(vehicleUID: car.uid, title: "Assurance")
        dated.dueDate = date(2026, 12, 1)
        bed.logbook.context.insert(dated)
        XCTAssertNil(bed.logbook.forecast(for: dated, now: now))
    }

    func testInstantaneDuWidgetSansDonneesPrivees() throws {
        let car = bed.vehicle("Berline", .car)
        car.plate = "AB-123-CD"; car.vin = "VF0SECRET0000000A"
        car.purchasePriceMinor = 3_200_000; car.purchaseCurrency = "XPF"
        let service = bed.service(car, on: date(2026, 10, 1), minor: 18_900, km: 52_480)
        service.provider = "Garage Secret"
        let reminder = Reminder(vehicleUID: car.uid, title: "Contrôle technique")
        reminder.dueDate = Calendar.current.date(byAdding: .day, value: 18, to: Date())
        bed.logbook.context.insert(reminder)
        let trailer = bed.vehicle("Remorque", .trailer)
        trailer.createdAt = car.createdAt.addingTimeInterval(5)
        bed.environment.dataDidChange()

        let snapshot = WidgetSync.snapshot(bed.logbook, selected: car.uid)
        let json = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
        for secret in ["AB-123-CD", "VF0SECRET0000000A", "3200000", "18900", "Garage Secret"] {
            XCTAssertFalse(json.contains(secret), "le widget ne doit pas recevoir « \(secret) »")
        }
        let shown = try XCTUnwrap(snapshot.vehicle(car.uid))
        XCTAssertEqual(shown.nextDue?.title, "Contrôle technique")
        XCTAssertEqual(shown.nextDue?.currentState(now: Date()), .soon)
        XCTAssertNotNil(shown.lastReading)
        XCTAssertEqual(shown.lastReadingDate, date(2026, 10, 1))
        // États sans données : remorque sans compteur ni rappel.
        let empty = try XCTUnwrap(snapshot.vehicle(trailer.uid))
        XCTAssertFalse(empty.hasMeter)
        XCTAssertNil(empty.lastReading)
        XCTAssertNil(empty.nextDue)
        let blank = TestBed()
        defer { blank.cleanup() }
        XCTAssertTrue(WidgetSync.snapshot(blank.logbook, selected: nil).vehicles.isEmpty)
    }

    func testRaccourcisOuvrentLeBonFormulaire() async throws {
        Router.shared.pendingAction = nil
        _ = try await AddFuelIntent().perform()
        XCTAssertEqual(Router.shared.pendingAction, .addFuel)
        _ = try await AddChargeIntent().perform()
        XCTAssertEqual(Router.shared.pendingAction, .addCharge)
        _ = try await AddReadingIntent().perform()
        XCTAssertEqual(Router.shared.pendingAction, .addReading)
        _ = try await AddServiceIntent().perform()
        XCTAssertEqual(Router.shared.pendingAction, .addService)
        // Le raccourci n'enregistre rien : il ne fait qu'ouvrir le formulaire.
        XCTAssertTrue(bed.logbook.fetch(Fuel.self).isEmpty)
        XCTAssertTrue(bed.logbook.fetch(ServiceRecord.self).isEmpty)
        XCTAssertTrue(AddFuelIntent.openAppWhenRun)
        Router.shared.pendingAction = nil
    }
}
