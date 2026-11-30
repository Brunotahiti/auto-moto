import XCTest
@testable import CarnetCore

final class FuelAndLedgerTests: XCTestCase {
    func testPleinsCompletsAvecPartielIntermediaire() throws {
        let fills = [
            FuelFill(date: day(2026, 1, 1), meter: 10_000, liters: 40, isFull: true),
            FuelFill(date: day(2026, 1, 10), meter: 10_300, liters: 15, isFull: false),
            FuelFill(date: day(2026, 1, 20), meter: 10_600, liters: 27, isFull: true),
        ]
        let result = try Consumption.fuel(fills).get()
        // 15 + 27 litres sur 600 km : le plein de départ n'est pas compté.
        XCTAssertEqual(result.totalQuantity, 42)
        XCTAssertEqual(result.totalSpan, 600)
        XCTAssertEqual(result.per100, 7.0, accuracy: 0.0001)
        XCTAssertEqual(result.segments.count, 1)
    }

    func testPartielSansReleveCompteQuandMeme() throws {
        let fills = [
            FuelFill(date: day(2026, 1, 1), meter: 1_000, liters: 30, isFull: true),
            FuelFill(date: day(2026, 1, 5), meter: nil, liters: 10, isFull: false),
            FuelFill(date: day(2026, 1, 9), meter: 1_500, liters: 20, isFull: true),
            FuelFill(date: day(2026, 1, 20), meter: 2_000, liters: 35, isFull: true),
        ]
        let result = try Consumption.fuel(fills).get()
        XCTAssertEqual(result.segments.count, 2)
        XCTAssertEqual(result.totalQuantity, 65)
        XCTAssertEqual(result.per100, 6.5, accuracy: 0.0001)
    }

    func testDonneesInsuffisantes() {
        XCTAssertEqual(Consumption.fuel([]), .failure(.needTwoComparable))
        let onlyPartials = [
            FuelFill(date: day(2026, 1, 1), meter: 100, liters: 10, isFull: false),
            FuelFill(date: day(2026, 1, 5), meter: 300, liters: 10, isFull: false),
        ]
        XCTAssertEqual(Consumption.fuel(onlyPartials), .failure(.needTwoComparable))
        let noMeter = [
            FuelFill(date: day(2026, 1, 1), meter: nil, liters: 10, isFull: true),
            FuelFill(date: day(2026, 1, 5), meter: nil, liters: 10, isFull: true),
        ]
        XCTAssertEqual(Consumption.fuel(noMeter), .failure(.needTwoComparable))
    }

    func testReleveIncoherentRefuse() {
        let fills = [
            FuelFill(date: day(2026, 1, 1), meter: 5_000, liters: 30, isFull: true),
            FuelFill(date: day(2026, 1, 9), meter: 4_800, liters: 20, isFull: true),
        ]
        XCTAssertEqual(Consumption.fuel(fills), .failure(.inconsistentReadings))
    }

    func testLitresParHeurePourUnBateau() throws {
        let fills = [
            FuelFill(date: day(2026, 2, 1), meter: 310, liters: 80, isFull: true),
            FuelFill(date: day(2026, 2, 15), meter: 322, liters: 96, isFull: true),
        ]
        let result = try Consumption.fuel(fills).get()
        XCTAssertEqual(result.perUnit, 8.0, accuracy: 0.0001)
    }

    func testEnergieRechargeeAvecRechargeGratuite() throws {
        let sessions = [
            ChargeSession(date: day(2026, 3, 1), meter: 20_000, kWh: 30),
            ChargeSession(date: day(2026, 3, 5), meter: nil, kWh: 12),
            ChargeSession(date: day(2026, 3, 9), meter: 20_400, kWh: 48),
        ]
        let result = try Consumption.charging(sessions).get()
        XCTAssertEqual(result.totalQuantity, 60)
        XCTAssertEqual(result.per100, 15.0, accuracy: 0.0001)
        XCTAssertEqual(Consumption.charging([sessions[0]]), .failure(.needTwoComparable))
    }

    // MARK: - Bilan

    private let car = UUID()
    private let scooter = UUID()

    private func entries() -> [LedgerEntry] {
        [
            LedgerEntry(id: UUID(), vehicleID: car, date: day(2026, 1, 15), category: .maintenance, money: Money(minor: 25_000, currency: "XPF")),
            LedgerEntry(id: UUID(), vehicleID: car, date: day(2026, 1, 20), category: .fuel, money: Money(minor: 8_000, currency: "XPF")),
            LedgerEntry(id: UUID(), vehicleID: car, date: day(2026, 3, 2), category: .expense(.insurance), money: Money(minor: 45_000, currency: "EUR")),
            LedgerEntry(id: UUID(), vehicleID: scooter, date: day(2026, 3, 9), category: .maintenance, money: Money(minor: 12_000, currency: "XPF")),
            LedgerEntry(id: UUID(), vehicleID: scooter, date: day(2026, 3, 10), category: .charging, money: Money(minor: 0, currency: "USD")),
            LedgerEntry(id: UUID(), vehicleID: scooter, date: day(2026, 3, 11), category: .expense(.parking), money: nil),
        ]
    }

    func testTotauxParDeviseSansConversion() {
        let totals = Ledger.totals(entries())
        XCTAssertEqual(totals.amount("XPF"), 45_000)
        XCTAssertEqual(totals.amount("EUR"), 45_000)
        XCTAssertEqual(totals.amount("USD"), 0)
    }

    func testPasDeDoubleComptage() {
        let all = entries()
        // La même fiche présentée deux fois (ex. entretien vu côté dépenses) ne compte qu'une fois.
        let doubled = all + [all[0], all[1]]
        XCTAssertEqual(Ledger.totals(doubled), Ledger.totals(all))
        XCTAssertEqual(Ledger.byCategory(doubled).first { $0.category == .maintenance }?.totals.amount("XPF"), 37_000)
    }

    func testParMoisAvecMoisVide() {
        let months = Ledger.byMonth(entries(), calendar: tahiti)
        XCTAssertEqual(months.count, 3)
        XCTAssertEqual(months[0].totals.amount("XPF"), 33_000)
        XCTAssertTrue(months[1].totals.isEmpty)
        XCTAssertEqual(months[2].totals.amount("XPF"), 12_000)
        XCTAssertEqual(months[2].totals.amount("EUR"), 45_000)
    }

    func testPeriodeVide() {
        let interval = DateInterval(start: day(2025, 1, 1), end: day(2025, 12, 31))
        let filtered = Ledger.filter(entries(), interval: interval)
        XCTAssertTrue(filtered.isEmpty)
        XCTAssertTrue(Ledger.totals(filtered).isEmpty)
        XCTAssertTrue(Ledger.byMonth(filtered, calendar: tahiti).isEmpty)
        XCTAssertNil(Ledger.monthlyAverage(entries(), interval: interval, calendar: tahiti))
    }

    func testParVehiculeEtParCategorie() {
        let byVehicle = Ledger.byVehicle(entries())
        XCTAssertEqual(byVehicle[car]?.amount("XPF"), 33_000)
        XCTAssertEqual(byVehicle[scooter]?.amount("XPF"), 12_000)
        let onlyCar = Ledger.filter(entries(), vehicleID: car, categories: [.fuel])
        XCTAssertEqual(Ledger.totals(onlyCar).amount("XPF"), 8_000)
        let categories = Ledger.byCategory(entries()).map(\.category)
        XCTAssertEqual(categories, [.maintenance, .fuel, .charging, .expense(.insurance)])
    }

    func testMoyenneMensuelleAvecPeriode() throws {
        let average = try XCTUnwrap(Ledger.monthlyAverage(entries(), calendar: tahiti))
        XCTAssertEqual(average.months, 3)
        XCTAssertEqual(average.perMonth.first { $0.currency == "XPF" }?.minor, 15_000)
        XCTAssertEqual(average.perMonth.first { $0.currency == "EUR" }?.minor, 15_000)
    }

    func testCoutDUsageParKilometreEtParHeure() throws {
        let readings = [
            reading(.distance, day(2026, 1, 1), 10_000), reading(.distance, day(2026, 3, 31), 12_000),
            reading(.hours, day(2026, 1, 1), 100), reading(.hours, day(2026, 3, 31), 140),
        ]
        let cost = try UsageCostCalculator.compute(entries: entries(), readings: readings, kind: .distance).get()
        XCTAssertEqual(cost.span, 2_000)
        // 45 000 XPF sur 2 000 km = 22,5 XPF par km.
        XCTAssertEqual(try XCTUnwrap(cost.perUnit("XPF")), 22.5, accuracy: 0.0001)
        // 450,00 EUR sur 2 000 km.
        XCTAssertEqual(try XCTUnwrap(cost.perUnit("EUR")), 0.225, accuracy: 0.0001)
        let hourly = try UsageCostCalculator.compute(entries: entries(), readings: readings, kind: .hours).get()
        XCTAssertEqual(try XCTUnwrap(hourly.perUnit("XPF")), 1_125, accuracy: 0.0001)
    }

    func testCoutDUsageDonneesInsuffisantes() {
        let one = [reading(.distance, day(2026, 1, 1), 10_000)]
        XCTAssertEqual(UsageCostCalculator.compute(entries: entries(), readings: one, kind: .distance), .failure(.needTwoReadings))
        let flat = [reading(.distance, day(2026, 1, 1), 10_000), reading(.distance, day(2026, 2, 1), 10_000)]
        XCTAssertEqual(UsageCostCalculator.compute(entries: entries(), readings: flat, kind: .distance), .failure(.inconsistentReadings))
        let far = [reading(.distance, day(2020, 1, 1), 10), reading(.distance, day(2020, 2, 1), 90)]
        XCTAssertEqual(UsageCostCalculator.compute(entries: entries(), readings: far, kind: .distance), .failure(.noExpense))
    }

    // MARK: - Deuxième lot

    func testBudgetAnnuel() {
        let status = BudgetCalculator.status(budget: Money(minor: 100_000, currency: "XPF"), year: 2026, entries: entries(), calendar: tahiti)
        XCTAssertEqual(status.spentMinor, 45_000)
        XCTAssertEqual(status.remainingMinor, 55_000)
        XCTAssertEqual(status.months[0].minor, 33_000)
        XCTAssertEqual(status.months[2].minor, 12_000)
        XCTAssertEqual(status.otherCurrencies.map(\.currency), ["EUR", "USD"])
        XCTAssertEqual(status.fraction, 0.45, accuracy: 0.0001)
    }

    func testCoutDePossessionEtScenario() {
        let purchase = Money(minor: 1_500_000, currency: "XPF")
        let real = OwnershipCalculator.compute(purchase: purchase, expenses: entries(), resale: Money(minor: 1_000_000, currency: "XPF"), isScenario: false)
        XCTAssertEqual(real.net.amount("XPF"), 545_000)
        XCTAssertEqual(real.net.amount("EUR"), 45_000)
        XCTAssertFalse(real.isScenario)
        let scenario = OwnershipCalculator.compute(purchase: purchase, expenses: entries(), resale: Money(minor: 900_000, currency: "XPF"), isScenario: true)
        XCTAssertEqual(scenario.net.amount("XPF"), 645_000)
        XCTAssertTrue(scenario.isScenario)
        let none = OwnershipCalculator.compute(purchase: nil, expenses: entries(), resale: nil, isScenario: false)
        XCTAssertEqual(none.net.amount("XPF"), 45_000)
    }

    func testPrevisionEtRecalcul() throws {
        var readings = [
            reading(.distance, day(2026, 1, 1), 10_000),
            reading(.distance, day(2026, 2, 1), 11_000),
            reading(.distance, day(2026, 3, 1), 12_000),
        ]
        let now = day(2026, 3, 2)
        let forecast = try Forecaster.estimate(threshold: 15_000, readings: readings, kind: .distance, now: now).get()
        XCTAssertEqual(forecast.lastReadingDate, day(2026, 3, 1))
        XCTAssertLessThan(forecast.earliest, forecast.latest)
        XCTAssertGreaterThan(forecast.earliest, now)
        // Environ 1 000 km par mois : 3 000 km restants, soit autour de trois mois.
        XCTAssertTrue(forecast.earliest < day(2026, 6, 10) && forecast.latest > day(2026, 5, 20))

        // Correction d'un relevé : la prévision change.
        readings[2] = reading(.distance, day(2026, 3, 1), 14_000)
        let corrected = try Forecaster.estimate(threshold: 15_000, readings: readings, kind: .distance, now: now).get()
        XCTAssertLessThan(corrected.latest, forecast.latest)

        // Plus assez de données : la prévision est retirée.
        XCTAssertEqual(Forecaster.estimate(threshold: 15_000, readings: Array(readings.prefix(2)), kind: .distance, now: now), .failure(.notEnoughReadings))
        XCTAssertEqual(Forecaster.estimate(threshold: 9_000, readings: readings, kind: .distance, now: now), .failure(.alreadyReached))
        readings[1] = reading(.distance, day(2026, 2, 1), 9_000)
        XCTAssertEqual(Forecaster.estimate(threshold: 15_000, readings: readings, kind: .distance, now: now), .failure(.inconsistentReadings))
    }

    func testCSV() {
        let text = CSVWriter.document(
            header: ["date", "libellé", "montant", "devise"],
            rows: [[CSVWriter.day(day(2026, 11, 15), calendar: tahiti), "Révision ; \"complète\"", CSVWriter.amount(Money(minor: 12_500, currency: "XPF")), "XPF"],
                   ["2026-11-16", "Péage", CSVWriter.amount(Money(minor: 1_205, currency: "EUR")), "EUR"],
                   ["2026-11-17", "Sans montant", CSVWriter.amount(nil), ""]])
        XCTAssertTrue(text.hasPrefix("\u{FEFF}date;libellé;montant;devise\r\n"))
        XCTAssertTrue(text.contains("2026-11-15;\"Révision ; \"\"complète\"\"\";12500;XPF\r\n"))
        XCTAssertTrue(text.contains("2026-11-16;Péage;12.05;EUR\r\n"))
        XCTAssertTrue(text.contains("2026-11-17;Sans montant;;\r\n"))
        XCTAssertEqual(CSVWriter.number(1234.56), "1234.6")
        XCTAssertEqual(CSVWriter.number(nil), "")
        XCTAssertEqual(Array(CSVWriter.data(header: ["a"], rows: []).prefix(3)), [0xEF, 0xBB, 0xBF])
    }
}
