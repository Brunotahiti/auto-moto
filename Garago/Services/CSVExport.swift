import CarnetCore
import Foundation

/// Export CSV des dépenses et des relevés (Pro). Format décrit dans docs/export-csv.md :
/// UTF-8 avec BOM, séparateur « ; », fins de ligne CRLF, dates AAAA-MM-JJ, point décimal.
@MainActor
enum CSVExport {
    static let expenseHeader: [String] = [
        "date", "vehicule", "poste_code", "poste", "libelle", "prestataire", "montant", "devise", "quantite", "unite_quantite", "fiche_id",
    ]
    static let readingHeader: [String] = [
        "date", "vehicule", "compteur", "valeur", "unite", "valeur_normalisee", "unite_normalisee", "origine", "releve_id",
    ]

    static func expenses(_ logbook: Logbook, vehicleUIDs: Set<UUID>) -> Data {
        let names: [UUID: String] = Dictionary(logbook.vehicles.map { ($0.uid, $0.name) }, uniquingKeysWith: { first, _ in first })
        struct Row {
            var date: Date
            var id: UUID
            var fields: [String]
        }
        var rows: [Row] = []
        for s in logbook.fetch(ServiceRecord.self) where vehicleUIDs.contains(s.vehicleUID) {
            rows.append(Row(date: s.date, id: s.uid, fields: [
                CSVWriter.day(s.date), names[s.vehicleUID] ?? "", LedgerCategory.maintenance.key, LedgerCategory.maintenance.label,
                ServiceText.title(s), s.provider, CSVWriter.amount(s.money), s.money == nil ? "" : s.currency, "", "", s.uid.uuidString,
            ]))
        }
        for f in logbook.fetch(Fuel.self) where vehicleUIDs.contains(f.vehicleUID) {
            rows.append(Row(date: f.date, id: f.uid, fields: [
                CSVWriter.day(f.date), names[f.vehicleUID] ?? "", LedgerCategory.fuel.key, LedgerCategory.fuel.label,
                f.isFull ? String(localized: "Plein complet") : String(localized: "Plein partiel"), f.station,
                CSVWriter.amount(f.money), f.money == nil ? "" : f.currency, CSVWriter.number(f.liters, decimals: 2), "L", f.uid.uuidString,
            ]))
        }
        for c in logbook.fetch(Charge.self) where vehicleUIDs.contains(c.vehicleUID) {
            rows.append(Row(date: c.date, id: c.uid, fields: [
                CSVWriter.day(c.date), names[c.vehicleUID] ?? "", LedgerCategory.charging.key, LedgerCategory.charging.label,
                String(localized: "Recharge"), c.place, CSVWriter.amount(c.money), c.money == nil ? "" : c.currency,
                CSVWriter.number(c.kWh, decimals: 2), "kWh", c.uid.uuidString,
            ]))
        }
        for e in logbook.fetch(Expense.self) where vehicleUIDs.contains(e.vehicleUID) {
            let category = LedgerCategory.expense(e.category)
            rows.append(Row(date: e.date, id: e.uid, fields: [
                CSVWriter.day(e.date), names[e.vehicleUID] ?? "", category.key, category.label, e.label, "",
                CSVWriter.amount(e.money), e.money == nil ? "" : e.currency, "", "", e.uid.uuidString,
            ]))
        }
        rows.sort { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
        return CSVWriter.data(header: expenseHeader, rows: rows.map(\.fields))
    }

    static func readings(_ logbook: Logbook, vehicleUIDs: Set<UUID>) -> Data {
        let vehicles: [UUID: Vehicle] = Dictionary(logbook.vehicles.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        let rows: [[String]] = logbook.fetch(Reading.self)
            .filter { vehicleUIDs.contains($0.vehicleUID) }
            .sorted { ($0.date, $0.createdAt, $0.uid.uuidString) < ($1.date, $1.createdAt, $1.uid.uuidString) }
            .map { reading in
                let unit: DistanceUnit = vehicles[reading.vehicleUID]?.distanceUnit ?? .kilometers
                let isDistance: Bool = reading.kind == .distance
                return [
                    CSVWriter.day(reading.date), vehicles[reading.vehicleUID]?.name ?? "", isDistance ? "distance" : "heures",
                    CSVWriter.number(isDistance ? unit.fromKilometers(reading.value) : reading.value, decimals: 1),
                    isDistance ? Fmt.unitLabel(unit) : "h",
                    CSVWriter.number(reading.value, decimals: 3), isDistance ? "km" : "h", reading.sourceKindRaw, reading.uid.uuidString,
                ]
            }
        return CSVWriter.data(header: readingHeader, rows: rows)
    }

    /// Écrit les deux fichiers dans un dossier temporaire, à partager puis à supprimer.
    static func write(_ logbook: Logbook, vehicleUIDs: Set<UUID>, includeExpenses: Bool, includeReadings: Bool, now: Date = Date()) throws -> [URL] {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("csv-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var urls: [URL] = []
        if includeExpenses {
            let url: URL = directory.appendingPathComponent("depenses-\(CSVWriter.day(now)).csv")
            try expenses(logbook, vehicleUIDs: vehicleUIDs).write(to: url, options: [.atomic])
            urls.append(url)
        }
        if includeReadings {
            let url: URL = directory.appendingPathComponent("releves-\(CSVWriter.day(now)).csv")
            try readings(logbook, vehicleUIDs: vehicleUIDs).write(to: url, options: [.atomic])
            urls.append(url)
        }
        return urls
    }
}

extension Logbook {
    /// Fenêtre estimée pour atteindre le seuil de compteur d'un rappel (Pro). `nil` si le
    /// rappel n'a pas de seuil, ou si les relevés ne suffisent pas : aucune estimation n'est inventée.
    func forecast(for reminder: Reminder, now: Date = Date()) -> DueForecast? {
        let readings: [MeterReading] = coreReadings(vehicleUID: reminder.vehicleUID)
        var candidates: [DueForecast] = []
        if let threshold = reminder.dueDistanceKm,
           case .success(let forecast) = Forecaster.estimate(threshold: threshold, readings: readings, kind: .distance, now: now) {
            candidates.append(forecast)
        }
        if let threshold = reminder.dueHours,
           case .success(let forecast) = Forecaster.estimate(threshold: threshold, readings: readings, kind: .hours, now: now) {
            candidates.append(forecast)
        }
        return candidates.min { $0.earliest < $1.earliest }
    }
}
