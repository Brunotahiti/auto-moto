import XCTest
@testable import CarnetCore

final class MoneyAndUnitsTests: XCTestCase {
    func testMinorDigitsParDevise() {
        XCTAssertEqual(Currency.minorDigits("XPF"), 0)
        XCTAssertEqual(Currency.minorDigits("EUR"), 2)
        XCTAssertEqual(Currency.minorDigits("usd"), 2)
    }

    func testSaisieXPFSansDecimales() {
        XCTAssertEqual(AmountInput.minor(from: "1 990", currency: "XPF"), 1990)
        XCTAssertEqual(AmountInput.minor(from: "12\u{202F}500", currency: "XPF"), 12500)
        XCTAssertEqual(AmountInput.minor(from: "1990,4", currency: "XPF"), 1990)
    }

    func testSaisieEURetUSD() {
        XCTAssertEqual(AmountInput.minor(from: "12,50", currency: "EUR"), 1250)
        XCTAssertEqual(AmountInput.minor(from: "12.5", currency: "USD"), 1250)
        XCTAssertEqual(AmountInput.minor(from: "89", currency: "EUR"), 8900)
    }

    func testZeroEstUnMontantEtVideEstAbsent() {
        XCTAssertEqual(AmountInput.minor(from: "0", currency: "EUR"), 0)
        XCTAssertNil(AmountInput.minor(from: "", currency: "EUR"))
        XCTAssertNil(AmountInput.minor(from: "   ", currency: "XPF"))
        XCTAssertNil(AmountInput.minor(from: "abc", currency: "XPF"))
        XCTAssertNil(AmountInput.minor(from: "1,2,3", currency: "EUR"))
        XCTAssertNil(AmountInput.minor(from: "-5", currency: "EUR"))
    }

    func testTexteEditable() {
        XCTAssertEqual(AmountInput.text(minor: 1990, currency: "XPF"), "1990")
        XCTAssertEqual(AmountInput.text(minor: 1205, currency: "EUR"), "12,05")
        XCTAssertEqual(AmountInput.text(minor: 0, currency: "USD", decimalSeparator: "."), "0.00")
    }

    func testTotauxSeparesParDevise() {
        var totals = MoneyTotals()
        totals.add(Money(minor: 12_500, currency: "XPF"))
        totals.add(Money(minor: 8_950, currency: "EUR"))
        totals.add(Money(minor: 4_200, currency: "USD"))
        totals.add(Money(minor: 2_500, currency: "XPF"))
        totals.add(nil)
        XCTAssertEqual(totals.amount("XPF"), 15_000)
        XCTAssertEqual(totals.amount("EUR"), 8_950)
        XCTAssertEqual(totals.amount("USD"), 4_200)
        XCTAssertEqual(totals.sorted.map(\.currency), ["EUR", "USD", "XPF"])
    }

    func testGallonsEtMilesParGallon() {
        // 10 gallons américains saisis, stockés en litres, relus à l'identique.
        let litres: Double = FuelUnits.us.volumeToLiters(10)
        XCTAssertEqual(litres, 37.85411784, accuracy: 1e-9)
        XCTAssertEqual(FuelUnits.us.volumeFromLiters(litres), 10, accuracy: 1e-12)
        // En métrique et au Royaume-Uni, le volume reste en litres.
        XCTAssertEqual(FuelUnits.metric.volumeToLiters(42.5), 42.5)
        XCTAssertEqual(FuelUnits.uk.volumeFromLiters(42.5), 42.5)
        XCTAssertFalse(FuelUnits.uk.showsGallons)

        // 300 miles avec 10 gallons américains : 30 mpg.
        let km: Double = DistanceUnit.miles.toKilometers(300)
        XCTAssertEqual(FuelUnits.us.milesPerGallon(kilometers: km, liters: litres)!, 30, accuracy: 1e-9)
        // Le même trajet vaut plus en gallons impériaux (gallon plus grand).
        XCTAssertEqual(FuelUnits.uk.milesPerGallon(kilometers: km, liters: litres)!, 30 * 4.54609 / 3.785411784, accuracy: 1e-9)
        // Repère connu : 5 L/100 km ≈ 47,04 mpg US ≈ 56,50 mpg UK.
        XCTAssertEqual(FuelUnits.us.milesPerGallon(kilometers: 100, liters: 5)!, 47.04, accuracy: 0.01)
        XCTAssertEqual(FuelUnits.uk.milesPerGallon(kilometers: 100, liters: 5)!, 56.50, accuracy: 0.01)

        // Pas de valeur inventée : métrique, volume nul ou distance nulle.
        XCTAssertNil(FuelUnits.metric.milesPerGallon(kilometers: 100, liters: 5))
        XCTAssertNil(FuelUnits.us.milesPerGallon(kilometers: 100, liters: 0))
        XCTAssertNil(FuelUnits.us.milesPerGallon(kilometers: 0, liters: 5))
    }

    func testUnitesDeCarburantSelonLaRegion() {
        XCTAssertEqual(FuelUnits.suggested(regionCode: "US"), .us)
        XCTAssertEqual(FuelUnits.suggested(regionCode: "GB"), .uk)
        XCTAssertEqual(FuelUnits.suggested(regionCode: "PF"), .metric)
        XCTAssertEqual(FuelUnits.suggested(regionCode: "FR"), .metric)
        XCTAssertEqual(FuelUnits.suggested(regionCode: nil), .metric)
    }

    func testChangementDUniteSansPerte() {
        // Un véhicule suivi en miles : la valeur stockée (km) ne change jamais.
        let storedKm: Double = DistanceUnit.miles.toKilometers(12_000)
        XCTAssertEqual(storedKm, 19_312.128, accuracy: 0.0001)
        XCTAssertEqual(DistanceUnit.miles.fromKilometers(storedKm), 12_000, accuracy: 0.000_001)
        XCTAssertEqual(DistanceUnit.kilometers.fromKilometers(storedKm), storedKm)
        // Aller-retour répété : pas de dérive.
        var value: Double = storedKm
        for _ in 0..<50 { value = DistanceUnit.miles.toKilometers(DistanceUnit.miles.fromKilometers(value)) }
        XCTAssertEqual(value, storedKm, accuracy: 0.000_001)
    }

    func testCompteursSuggeres() {
        XCTAssertEqual(VehicleKind.car.suggestedMeter, .distance)
        XCTAssertEqual(VehicleKind.boat.suggestedMeter, .hours)
        XCTAssertEqual(VehicleKind.trailer.suggestedMeter, MeterConfig.none)
        XCTAssertEqual(VehicleKind.quad.suggestedMeter, .both)
        XCTAssertEqual(VehicleKind.trailer.suggestedEnergy, EnergyKind.none)
        XCTAssertEqual(MeterConfig.both.kinds, [.distance, .hours])
        XCTAssertTrue(EnergyKind.plugInHybrid.usesFuel && EnergyKind.plugInHybrid.usesCharging)
        XCTAssertFalse(EnergyKind.electric.usesFuel)
    }

    func testCategoriesSuggereesEtToutesAccessibles() {
        XCTAssertTrue(ServiceCategory.suggested(for: .scooter).contains(.variator))
        XCTAssertTrue(ServiceCategory.suggested(for: .trailer).contains(.bearings))
        XCTAssertTrue(ServiceCategory.suggested(for: .motorhome).contains(.sealing))
        XCTAssertTrue(ServiceCategory.suggested(for: .boat).contains(.impeller))
        XCTAssertTrue(ServiceCategory.suggested(for: .boat).contains(.anodes))
        for kind in VehicleKind.allCases {
            XCTAssertEqual(Set(ServiceCategory.ordered(for: kind)), Set(ServiceCategory.allCases))
            XCTAssertEqual(ServiceCategory.ordered(for: kind).count, ServiceCategory.allCases.count)
        }
    }

    func testAccesGratuitEtPro() {
        let a = UUID(), b = UUID(), c = UUID()
        XCTAssertEqual(AccessPolicy.activeVehicles(all: [a, b, c], chosenFree: nil, isPro: true), [a, b, c])
        XCTAssertEqual(AccessPolicy.activeVehicles(all: [a, b, c], chosenFree: b, isPro: false), [b])
        XCTAssertEqual(AccessPolicy.activeVehicles(all: [a, b, c], chosenFree: UUID(), isPro: false), [a])
        XCTAssertTrue(AccessPolicy.canAddVehicle(existingCount: 0, isPro: false))
        XCTAssertFalse(AccessPolicy.canAddVehicle(existingCount: 1, isPro: false))
        XCTAssertTrue(AccessPolicy.canAddVehicle(existingCount: 7, isPro: true))
        // Après une révocation : il faut choisir le véhicule actif gratuit.
        XCTAssertTrue(AccessPolicy.mustChooseActiveVehicle(all: [a, b], chosenFree: nil, isPro: false))
        XCTAssertFalse(AccessPolicy.mustChooseActiveVehicle(all: [a, b], chosenFree: b, isPro: false))
        XCTAssertFalse(AccessPolicy.mustChooseActiveVehicle(all: [a], chosenFree: nil, isPro: false))
        XCTAssertFalse(AccessPolicy.mustChooseActiveVehicle(all: [a, b], chosenFree: nil, isPro: true))
    }

    func testRechercheSansAccentsNiCasse() {
        XCTAssertTrue(TextSearch.matches(query: "revision", fields: ["Révision annuelle", nil]))
        XCTAssertTrue(TextSearch.matches(query: "REF-8841 garage", fields: ["Plaquettes", "Garage du Port", "ref-8841"]))
        XCTAssertFalse(TextSearch.matches(query: "courroie", fields: ["Vidange", "Garage du Port"]))
        XCTAssertTrue(TextSearch.matches(query: "  ", fields: ["x"]))
    }

    func testProgressionInspectionSansObjetRetire() {
        let progress = InspectionProgress.compute([.observed, .observed, .toCheck, .notApplicable, .notApplicable])
        XCTAssertEqual(progress.observed, 2)
        XCTAssertEqual(progress.applicable, 3)
        XCTAssertEqual(progress.fraction, 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertFalse(progress.isComplete)
        XCTAssertTrue(InspectionProgress.compute([.observed, .notApplicable]).isComplete)
        XCTAssertEqual(InspectionProgress.compute([.notApplicable]).fraction, 0)
    }

    func testModeleInspectionAdapteAuType() {
        let boat = InspectionTemplate.items(for: .boat).map(\.key)
        XCTAssertTrue(boat.contains("boat.hull") && boat.contains("boat.engineHours") && boat.contains("boat.engineStart"))
        let trailer = InspectionTemplate.items(for: .trailer).map(\.key)
        XCTAssertTrue(trailer.contains("trailer.bearings"))
        XCTAssertFalse(trailer.contains("mech.coldStart"))
        XCTAssertTrue(InspectionTemplate.items(for: .scooter).map(\.key).contains("mech.variator"))
        XCTAssertTrue(InspectionTemplate.items(for: .car).map(\.key).contains("doc.technicalInspection"))
        for kind in VehicleKind.allCases {
            let keys = InspectionTemplate.items(for: kind).map(\.key)
            XCTAssertEqual(Set(keys).count, keys.count, "clés en double pour \(kind)")
        }
    }
}

final class WidgetSnapshotTests: XCTestCase {
    func testInstantaneSansDonneesPrivees() throws {
        let id = UUID()
        let snapshot = WidgetSnapshot(vehicles: [
            .init(id: id, name: "Berline", kind: "car", lastReading: "52 480 km", lastReadingDate: day(2026, 11, 26), hasMeter: true,
                  nextDue: .init(title: "Contrôle technique", date: day(2026, 12, 17), threshold: nil, state: 1)),
        ], defaultVehicleID: id, updatedAt: day(2026, 11, 29))
        let json = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
        // Seuls ces champs existent : rien sur l'immatriculation, le numéro de série, les prix ou les factures.
        for forbidden in ["plate", "vin", "price", "amount", "invoice", "attachment", "purchase"] {
            XCTAssertFalse(json.lowercased().contains(forbidden), forbidden)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widget-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        snapshot.save(to: url)
        XCTAssertEqual(WidgetSnapshot.load(from: url), snapshot)
        XCTAssertNil(WidgetSnapshot.load(from: FileManager.default.temporaryDirectory.appendingPathComponent("absent.json")))
    }

    func testEtatRecalculeAvecLaDate() {
        let due = WidgetSnapshot.Due(title: "Assurance", date: day(2026, 12, 17), threshold: nil, state: 0)
        XCTAssertEqual(due.currentState(now: day(2026, 10, 1), calendar: tahiti), .ok)
        XCTAssertEqual(due.currentState(now: day(2026, 12, 1), calendar: tahiti), .soon)
        XCTAssertEqual(due.remainingDays(now: day(2026, 12, 1), calendar: tahiti), 16)
        XCTAssertEqual(due.currentState(now: day(2026, 12, 20), calendar: tahiti), .due)
        // Seuil de compteur dépassé à l'écriture : reste dépassé quelle que soit la date.
        let byMeter = WidgetSnapshot.Due(title: "Vidange", date: nil, threshold: "13 000 km", state: 2)
        XCTAssertEqual(byMeter.currentState(now: day(2026, 1, 1), calendar: tahiti), .due)
        XCTAssertNil(byMeter.remainingDays(now: day(2026, 1, 1), calendar: tahiti))
    }

    func testChoixDuVehicule() {
        let a = UUID(), b = UUID()
        let snapshot = WidgetSnapshot(vehicles: [
            .init(id: a, name: "A", kind: "car", lastReading: nil, lastReadingDate: nil, hasMeter: true, nextDue: nil),
            .init(id: b, name: "B", kind: "boat", lastReading: nil, lastReadingDate: nil, hasMeter: true, nextDue: nil),
        ], defaultVehicleID: b, updatedAt: day(2026, 1, 1))
        XCTAssertEqual(snapshot.vehicle(a)?.name, "A")
        XCTAssertEqual(snapshot.vehicle(nil)?.name, "B")
        XCTAssertEqual(snapshot.vehicle(UUID())?.name, "B")
        XCTAssertNil(WidgetSnapshot(vehicles: [], defaultVehicleID: nil, updatedAt: day(2026, 1, 1)).vehicle(nil))
    }
}
