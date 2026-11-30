import CarnetCore
import Foundation
import SwiftData

/// Opérations sur le carnet : lectures croisées, suppressions en cascade, relevés liés,
/// bilan des dépenses. Toutes les écritures de l'app passent par ici.
@MainActor
struct Logbook {
    let context: ModelContext
    let files: AttachmentStore

    func fetch<T: PersistentModel>(_ type: T.Type = T.self) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    func save() throws {
        if context.hasChanges { try context.save() }
    }

    var vehicles: [Vehicle] {
        fetch(Vehicle.self).sorted { ($0.createdAt, $0.uid.uuidString) < ($1.createdAt, $1.uid.uuidString) }
    }

    func vehicle(_ uid: UUID?) -> Vehicle? {
        guard let uid else { return nil }
        return fetch(Vehicle.self).first { $0.uid == uid }
    }

    // MARK: - Relevés

    func readings(vehicleUID: UUID) -> [Reading] {
        fetch(Reading.self).filter { $0.vehicleUID == vehicleUID }
    }

    func coreReadings(vehicleUID: UUID) -> [MeterReading] {
        readings(vehicleUID: vehicleUID).map(\.core)
    }

    /// Valeur courante d'un compteur : le dernier relevé de la chronologie.
    func current(_ kind: MeterKind, vehicleUID: UUID) -> MeterReading? {
        Readings.current(coreReadings(vehicleUID: vehicleUID), kind: kind)
    }

    func linkedReading(sourceUID: UUID, kind: MeterKind) -> Reading? {
        fetch(Reading.self).first { $0.sourceUID == sourceUID && $0.kind == kind }
    }

    /// Cohérence d'un relevé (nouveau ou modifié) avec la chronologie du véhicule.
    func consistency(vehicleUID: UUID, kind: MeterKind, date: Date, value: Double, replacing existingUID: UUID?) -> ReadingConsistency {
        let candidate = MeterReading(id: existingUID ?? UUID(), kind: kind, date: date, value: value, createdAt: Date())
        return Readings.check(candidate, against: coreReadings(vehicleUID: vehicleUID))
    }

    /// Crée, met à jour ou retire le relevé attaché à une fiche (entretien, plein, recharge).
    func setLinkedReading(vehicleUID: UUID, source: ReadingSource, sourceUID: UUID, date: Date, kind: MeterKind, value: Double?, confirmedDrop: Bool) {
        let existing: Reading? = linkedReading(sourceUID: sourceUID, kind: kind)
        guard let value else {
            if let existing { context.delete(existing) }
            return
        }
        if let existing {
            existing.vehicleUID = vehicleUID
            existing.date = date
            existing.value = value
            existing.confirmedDrop = confirmedDrop
        } else {
            let reading = Reading(vehicleUID: vehicleUID, kind: kind, date: date, value: value, source: source, sourceUID: sourceUID)
            reading.confirmedDrop = confirmedDrop
            context.insert(reading)
        }
    }

    private func deleteLinkedReadings(sourceUID: UUID) {
        for reading in fetch(Reading.self) where reading.sourceUID == sourceUID { context.delete(reading) }
    }

    // MARK: - Pièces jointes

    func attachments(owner: AttachmentOwner, ownerUID: UUID) -> [Attachment] {
        fetch(Attachment.self)
            .filter { $0.owner == owner && $0.ownerUID == ownerUID }
            .sorted { ($0.createdAt, $0.uid.uuidString) < ($1.createdAt, $1.uid.uuidString) }
    }

    @discardableResult
    func addAttachment(_ stored: StoredFile, owner: AttachmentOwner, ownerUID: UUID) -> Attachment {
        let attachment = Attachment(
            owner: owner, ownerUID: ownerUID, fileName: stored.fileName, originalName: stored.originalName,
            mediaType: stored.mediaType, byteCount: stored.byteCount, sha256: stored.sha256)
        context.insert(attachment)
        return attachment
    }

    func delete(_ attachment: Attachment) {
        files.delete(attachment.fileName)
        context.delete(attachment)
    }

    private func deleteAttachments(owner: AttachmentOwner, ownerUID: UUID) {
        for attachment in attachments(owner: owner, ownerUID: ownerUID) { delete(attachment) }
    }

    // MARK: - Suppressions

    func lines(serviceUID: UUID) -> [ServiceLine] {
        fetch(ServiceLine.self).filter { $0.serviceUID == serviceUID }.sorted { $0.position < $1.position }
    }

    func delete(_ service: ServiceRecord) {
        for line in lines(serviceUID: service.uid) { context.delete(line) }
        deleteAttachments(owner: .service, ownerUID: service.uid)
        deleteLinkedReadings(sourceUID: service.uid)
        context.delete(service)
    }

    func delete(_ expense: Expense) {
        deleteAttachments(owner: .expense, ownerUID: expense.uid)
        context.delete(expense)
    }

    func delete(_ fuel: Fuel) {
        deleteAttachments(owner: .fuel, ownerUID: fuel.uid)
        deleteLinkedReadings(sourceUID: fuel.uid)
        context.delete(fuel)
    }

    func delete(_ charge: Charge) {
        deleteAttachments(owner: .charge, ownerUID: charge.uid)
        deleteLinkedReadings(sourceUID: charge.uid)
        context.delete(charge)
    }

    func delete(_ document: VehicleDocument) {
        deleteAttachments(owner: .document, ownerUID: document.uid)
        for reminder in fetch(Reminder.self) where reminder.documentUID == document.uid { context.delete(reminder) }
        context.delete(document)
    }

    func items(inspectionUID: UUID) -> [InspectionItem] {
        fetch(InspectionItem.self).filter { $0.inspectionUID == inspectionUID }.sorted { $0.position < $1.position }
    }

    func repairs(inspectionUID: UUID) -> [InspectionRepair] {
        fetch(InspectionRepair.self).filter { $0.inspectionUID == inspectionUID }.sorted { $0.position < $1.position }
    }

    func delete(_ inspection: Inspection) {
        for item in items(inspectionUID: inspection.uid) { context.delete(item) }
        for repair in repairs(inspectionUID: inspection.uid) { context.delete(repair) }
        deleteAttachments(owner: .inspection, ownerUID: inspection.uid)
        context.delete(inspection)
    }

    /// Supprime un véhicule et tout ce qui lui est rattaché, pièces comprises.
    func delete(_ vehicle: Vehicle) {
        let uid: UUID = vehicle.uid
        for service in fetch(ServiceRecord.self) where service.vehicleUID == uid { delete(service) }
        for expense in fetch(Expense.self) where expense.vehicleUID == uid { delete(expense) }
        for fuel in fetch(Fuel.self) where fuel.vehicleUID == uid { delete(fuel) }
        for charge in fetch(Charge.self) where charge.vehicleUID == uid { delete(charge) }
        for document in fetch(VehicleDocument.self) where document.vehicleUID == uid { delete(document) }
        for reminder in fetch(Reminder.self) where reminder.vehicleUID == uid { context.delete(reminder) }
        for reading in fetch(Reading.self) where reading.vehicleUID == uid { context.delete(reading) }
        if let photo = vehicle.photoFile { files.delete(photo) }
        context.delete(vehicle)
    }

    // MARK: - Rappels

    func status(of reminder: Reminder, now: Date = Date()) -> ReminderStatus {
        let readings: [MeterReading] = coreReadings(vehicleUID: reminder.vehicleUID)
        return ReminderEvaluator.status(
            due: reminder.due, currentKm: Readings.current(readings, kind: .distance)?.value,
            currentHours: Readings.current(readings, kind: .hours)?.value, now: now)
    }

    /// Rappels en cours d'un véhicule, les plus urgents d'abord.
    func openReminders(vehicleUID: UUID, now: Date = Date()) -> [(reminder: Reminder, status: ReminderStatus)] {
        fetch(Reminder.self)
            .filter { $0.vehicleUID == vehicleUID && !$0.isCompleted }
            .map { (reminder: $0, status: status(of: $0, now: now)) }
            .sorted { a, b in
                if a.status != b.status { return ReminderEvaluator.moreUrgent(a.status, b.status) }
                return a.reminder.createdAt < b.reminder.createdAt
            }
    }

    /// Rappels datés à annoncer par notification.
    func notices() -> [ReminderNotice] {
        let names: [UUID: String] = Dictionary(fetch(Vehicle.self).map { ($0.uid, $0.name) }, uniquingKeysWith: { first, _ in first })
        return fetch(Reminder.self).compactMap { reminder in
            guard let date = reminder.dueDate else { return nil }
            return ReminderNotice(
                id: reminder.uid, title: reminder.title, vehicleName: names[reminder.vehicleUID] ?? "",
                dueDate: date, isCompleted: reminder.isCompleted)
        }
    }

    /// Convertit une inspection d'occasion en fiche véhicule (après confirmation de l'utilisateur).
    /// L'inspection est conservée et marquée comme convertie.
    @discardableResult
    func convert(_ inspection: Inspection, now: Date = Date()) -> Vehicle {
        let vehicle = Vehicle(name: inspection.title, kind: inspection.kind)
        vehicle.customKindLabel = inspection.customKindLabel
        vehicle.brand = inspection.brand
        vehicle.model = inspection.model
        vehicle.year = inspection.year
        vehicle.distanceUnit = inspection.distanceUnit
        vehicle.purchasePriceMinor = inspection.askingPriceMinor
        vehicle.purchaseCurrency = inspection.askingPriceMinor == nil ? nil : inspection.currency
        vehicle.purchaseDate = now
        vehicle.createdAt = now
        context.insert(vehicle)
        if let km = inspection.meterKm, vehicle.meterConfig.tracksDistance {
            context.insert(Reading(vehicleUID: vehicle.uid, kind: .distance, date: now, value: km))
        }
        if let hours = inspection.meterHours, vehicle.meterConfig.tracksHours {
            context.insert(Reading(vehicleUID: vehicle.uid, kind: .hours, date: now, value: hours))
        }
        inspection.convertedVehicleUID = vehicle.uid
        return vehicle
    }

    // MARK: - Bilan

    /// Toutes les dépenses du carnet. Chaque fiche (entretien, plein, recharge, dépense)
    /// y figure une seule fois, sous son propre identifiant.
    func ledgerEntries() -> [LedgerEntry] {
        var entries: [LedgerEntry] = []
        for service in fetch(ServiceRecord.self) {
            entries.append(LedgerEntry(id: service.uid, vehicleID: service.vehicleUID, date: service.date, category: .maintenance, money: service.money))
        }
        for fuel in fetch(Fuel.self) {
            entries.append(LedgerEntry(id: fuel.uid, vehicleID: fuel.vehicleUID, date: fuel.date, category: .fuel, money: fuel.money))
        }
        for charge in fetch(Charge.self) {
            entries.append(LedgerEntry(id: charge.uid, vehicleID: charge.vehicleUID, date: charge.date, category: .charging, money: charge.money))
        }
        for expense in fetch(Expense.self) {
            entries.append(LedgerEntry(id: expense.uid, vehicleID: expense.vehicleUID, date: expense.date, category: .expense(expense.category), money: expense.money))
        }
        return Ledger.unique(entries)
    }

    /// Pleins d'un véhicule avec leur relevé, pour le calcul de consommation.
    func fuelFills(vehicleUID: UUID, kind: MeterKind) -> [FuelFill] {
        let readings: [Reading] = fetch(Reading.self).filter { $0.kind == kind && $0.source == .fuel }
        let bySource: [UUID: Double] = Dictionary(readings.compactMap { reading in
            reading.sourceUID.map { ($0, reading.value) }
        }, uniquingKeysWith: { first, _ in first })
        return fetch(Fuel.self).filter { $0.vehicleUID == vehicleUID }.map {
            FuelFill(date: $0.date, meter: bySource[$0.uid], liters: $0.liters, isFull: $0.isFull)
        }
    }

    func chargeSessions(vehicleUID: UUID) -> [ChargeSession] {
        let readings: [Reading] = fetch(Reading.self).filter { $0.kind == .distance && $0.source == .charge }
        let bySource: [UUID: Double] = Dictionary(readings.compactMap { reading in
            reading.sourceUID.map { ($0, reading.value) }
        }, uniquingKeysWith: { first, _ in first })
        return fetch(Charge.self).filter { $0.vehicleUID == vehicleUID }.map {
            ChargeSession(date: $0.date, meter: bySource[$0.uid], kWh: $0.kWh)
        }
    }

    /// Empreintes des entretiens existants, pour détecter un doublon avant enregistrement.
    func invoiceFingerprints(excluding serviceUID: UUID? = nil) -> [InvoiceFingerprint] {
        let attachments: [Attachment] = fetch(Attachment.self).filter { $0.owner == .service }
        let hashes: [UUID: Set<String>] = Dictionary(grouping: attachments, by: \.ownerUID).mapValues { Set($0.map(\.sha256)) }
        return fetch(ServiceRecord.self).filter { $0.uid != serviceUID }.map {
            InvoiceFingerprint(vehicleID: $0.vehicleUID, date: $0.date, money: $0.money, contentHashes: hashes[$0.uid] ?? [])
        }
    }
}
