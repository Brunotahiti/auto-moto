import CarnetCore
import Foundation
import SwiftData

/// Conversion entre le carnet SwiftData et le format de sauvegarde.
extension Logbook {
    func exportData(settings: LogbookSettingsDTO?) -> LogbookData {
        var data = LogbookData()
        data.vehicles = vehicles.map { v in
            VehicleDTO(
                id: v.uid, name: v.name, kind: v.kindRaw, customKindLabel: v.customKindLabel, brand: v.brand, model: v.model,
                year: v.year, energy: v.energyRaw, plate: v.plate, vin: v.vin, purchaseDate: v.purchaseDate,
                purchasePriceMinor: v.purchasePriceMinor, purchaseCurrency: v.purchaseCurrency, photoFile: v.photoFile,
                meterConfig: v.meterConfigRaw, distanceUnit: v.distanceUnitRaw, createdAt: v.createdAt,
                salePriceMinor: v.salePriceMinor, saleCurrency: v.saleCurrency, saleDate: v.saleDate,
                estimatedResaleMinor: v.estimatedResaleMinor, estimatedResaleCurrency: v.estimatedResaleCurrency,
                annualBudgetMinor: v.annualBudgetMinor, budgetCurrency: v.budgetCurrency, notes: v.notes)
        }
        data.readings = fetch(Reading.self).map { r in
            ReadingDTO(id: r.uid, vehicleID: r.vehicleUID, kind: r.kindRaw, date: r.date, value: r.value, createdAt: r.createdAt,
                       note: r.note, sourceKind: r.sourceKindRaw, sourceID: r.sourceUID, confirmedDrop: r.confirmedDrop)
        }
        let allLines: [UUID: [ServiceLine]] = Dictionary(grouping: fetch(ServiceLine.self), by: \.serviceUID)
        data.services = fetch(ServiceRecord.self).map { s in
            ServiceDTO(
                id: s.uid, vehicleID: s.vehicleUID, date: s.date, category: s.categoryRaw, customLabel: s.customLabel,
                summary: s.summary, provider: s.provider, amountMinor: s.amountMinor, currency: s.currency, notes: s.notes,
                createdAt: s.createdAt,
                lines: (allLines[s.uid] ?? []).sorted { $0.position < $1.position }.map { l in
                    ServiceLineDTO(id: l.uid, kind: l.kindRaw, label: l.label, reference: l.reference, quantity: l.quantity,
                                   amountMinor: l.amountMinor, position: l.position)
                })
        }
        data.expenses = fetch(Expense.self).map { e in
            ExpenseDTO(id: e.uid, vehicleID: e.vehicleUID, date: e.date, category: e.categoryRaw, label: e.label,
                       amountMinor: e.amountMinor, currency: e.currency, notes: e.notes, createdAt: e.createdAt)
        }
        data.fuels = fetch(Fuel.self).map { f in
            FuelDTO(id: f.uid, vehicleID: f.vehicleUID, date: f.date, liters: f.liters, isFull: f.isFull, amountMinor: f.amountMinor,
                    currency: f.currency, station: f.station, notes: f.notes, createdAt: f.createdAt)
        }
        data.charges = fetch(Charge.self).map { c in
            ChargeDTO(id: c.uid, vehicleID: c.vehicleUID, date: c.date, kWh: c.kWh, amountMinor: c.amountMinor,
                      currency: c.currency, place: c.place, notes: c.notes, createdAt: c.createdAt)
        }
        data.reminders = fetch(Reminder.self).map { r in
            ReminderDTO(id: r.uid, vehicleID: r.vehicleUID, title: r.title, category: r.categoryRaw, dueDate: r.dueDate,
                        dueDistanceKm: r.dueDistanceKm, dueHours: r.dueHours, intervalMonths: r.intervalMonths,
                        intervalKm: r.intervalKm, intervalHours: r.intervalHours, notes: r.notes, completedAt: r.completedAt,
                        createdAt: r.createdAt, documentID: r.documentUID)
        }
        data.documents = fetch(VehicleDocument.self).map { d in
            DocumentDTO(id: d.uid, vehicleID: d.vehicleUID, section: d.sectionRaw, title: d.title, date: d.date, expiry: d.expiry,
                        notes: d.notes, createdAt: d.createdAt)
        }
        let allItems: [UUID: [InspectionItem]] = Dictionary(grouping: fetch(InspectionItem.self), by: \.inspectionUID)
        let allRepairs: [UUID: [InspectionRepair]] = Dictionary(grouping: fetch(InspectionRepair.self), by: \.inspectionUID)
        data.inspections = fetch(Inspection.self).map { i in
            InspectionDTO(
                id: i.uid, title: i.title, kind: i.kindRaw, customKindLabel: i.customKindLabel, brand: i.brand, model: i.model,
                year: i.year, askingPriceMinor: i.askingPriceMinor, currency: i.currency, meterKm: i.meterKm,
                meterHours: i.meterHours, distanceUnit: i.distanceUnitRaw, sellerNotes: i.sellerNotes, notes: i.notes,
                createdAt: i.createdAt, convertedVehicleID: i.convertedVehicleUID,
                items: (allItems[i.uid] ?? []).sorted { $0.position < $1.position }.map { item in
                    InspectionItemDTO(id: item.uid, section: item.sectionRaw, templateKey: item.templateKey, label: item.label,
                                      state: item.stateRaw, note: item.note, position: item.position)
                },
                repairs: (allRepairs[i.uid] ?? []).sorted { $0.position < $1.position }.map { repair in
                    InspectionRepairDTO(id: repair.uid, label: repair.label, amountMinor: repair.amountMinor,
                                        currency: repair.currency, position: repair.position)
                })
        }
        data.attachments = fetch(Attachment.self).map { a in
            AttachmentDTO(id: a.uid, ownerKind: a.ownerKindRaw, ownerID: a.ownerUID, fileName: a.fileName,
                          originalName: a.originalName, mediaType: a.mediaTypeRaw, byteCount: a.byteCount, sha256: a.sha256,
                          createdAt: a.createdAt)
        }
        data.settings = settings
        // Ordre stable : deux exports du même carnet donnent le même fichier.
        data.vehicles.sort { $0.id.uuidString < $1.id.uuidString }
        data.readings.sort { $0.id.uuidString < $1.id.uuidString }
        data.services.sort { $0.id.uuidString < $1.id.uuidString }
        data.expenses.sort { $0.id.uuidString < $1.id.uuidString }
        data.fuels.sort { $0.id.uuidString < $1.id.uuidString }
        data.charges.sort { $0.id.uuidString < $1.id.uuidString }
        data.reminders.sort { $0.id.uuidString < $1.id.uuidString }
        data.documents.sort { $0.id.uuidString < $1.id.uuidString }
        data.inspections.sort { $0.id.uuidString < $1.id.uuidString }
        data.attachments.sort { $0.id.uuidString < $1.id.uuidString }
        return data
    }

    /// Insère le contenu d'une sauvegarde dans un carnet vide.
    func insert(_ data: LogbookData) {
        for dto in data.vehicles {
            let v = Vehicle(name: dto.name, kind: VehicleKind(rawValue: dto.kind) ?? .other)
            v.uid = dto.id; v.customKindLabel = dto.customKindLabel; v.brand = dto.brand; v.model = dto.model
            v.year = dto.year; v.energyRaw = dto.energy; v.plate = dto.plate; v.vin = dto.vin
            v.purchaseDate = dto.purchaseDate; v.purchasePriceMinor = dto.purchasePriceMinor
            v.purchaseCurrency = dto.purchaseCurrency; v.photoFile = dto.photoFile
            v.meterConfigRaw = dto.meterConfig; v.distanceUnitRaw = dto.distanceUnit; v.createdAt = dto.createdAt
            v.salePriceMinor = dto.salePriceMinor; v.saleCurrency = dto.saleCurrency; v.saleDate = dto.saleDate
            v.estimatedResaleMinor = dto.estimatedResaleMinor; v.estimatedResaleCurrency = dto.estimatedResaleCurrency
            v.annualBudgetMinor = dto.annualBudgetMinor; v.budgetCurrency = dto.budgetCurrency; v.notes = dto.notes
            context.insert(v)
        }
        for dto in data.readings {
            let r = Reading(vehicleUID: dto.vehicleID, kind: MeterKind(rawValue: dto.kind) ?? .distance, date: dto.date, value: dto.value)
            r.uid = dto.id; r.createdAt = dto.createdAt; r.note = dto.note; r.sourceKindRaw = dto.sourceKind
            r.sourceUID = dto.sourceID; r.confirmedDrop = dto.confirmedDrop
            context.insert(r)
        }
        for dto in data.services {
            let s = ServiceRecord(vehicleUID: dto.vehicleID, date: dto.date, category: .custom, currency: dto.currency)
            s.uid = dto.id; s.categoryRaw = dto.category; s.customLabel = dto.customLabel; s.summary = dto.summary
            s.provider = dto.provider; s.amountMinor = dto.amountMinor; s.notes = dto.notes; s.createdAt = dto.createdAt
            context.insert(s)
            for line in dto.lines {
                let l = ServiceLine(serviceUID: dto.id, kind: .other, label: line.label, position: line.position)
                l.uid = line.id; l.kindRaw = line.kind; l.reference = line.reference; l.quantity = line.quantity
                l.amountMinor = line.amountMinor
                context.insert(l)
            }
        }
        for dto in data.expenses {
            let e = Expense(vehicleUID: dto.vehicleID, date: dto.date, category: .other, currency: dto.currency)
            e.uid = dto.id; e.categoryRaw = dto.category; e.label = dto.label; e.amountMinor = dto.amountMinor
            e.notes = dto.notes; e.createdAt = dto.createdAt
            context.insert(e)
        }
        for dto in data.fuels {
            let f = Fuel(vehicleUID: dto.vehicleID, date: dto.date, liters: dto.liters, isFull: dto.isFull, currency: dto.currency)
            f.uid = dto.id; f.amountMinor = dto.amountMinor; f.station = dto.station; f.notes = dto.notes; f.createdAt = dto.createdAt
            context.insert(f)
        }
        for dto in data.charges {
            let c = Charge(vehicleUID: dto.vehicleID, date: dto.date, kWh: dto.kWh, currency: dto.currency)
            c.uid = dto.id; c.amountMinor = dto.amountMinor; c.place = dto.place; c.notes = dto.notes; c.createdAt = dto.createdAt
            context.insert(c)
        }
        for dto in data.reminders {
            let r = Reminder(vehicleUID: dto.vehicleID, title: dto.title)
            r.uid = dto.id; r.categoryRaw = dto.category; r.dueDate = dto.dueDate; r.dueDistanceKm = dto.dueDistanceKm
            r.dueHours = dto.dueHours; r.intervalMonths = dto.intervalMonths; r.intervalKm = dto.intervalKm
            r.intervalHours = dto.intervalHours; r.notes = dto.notes; r.completedAt = dto.completedAt
            r.createdAt = dto.createdAt; r.documentUID = dto.documentID
            context.insert(r)
        }
        for dto in data.documents {
            let d = VehicleDocument(vehicleUID: dto.vehicleID, section: .other, title: dto.title)
            d.uid = dto.id; d.sectionRaw = dto.section; d.date = dto.date; d.expiry = dto.expiry; d.notes = dto.notes
            d.createdAt = dto.createdAt
            context.insert(d)
        }
        for dto in data.inspections {
            let i = Inspection(title: dto.title, kind: VehicleKind(rawValue: dto.kind) ?? .other, currency: dto.currency)
            i.uid = dto.id; i.customKindLabel = dto.customKindLabel; i.brand = dto.brand; i.model = dto.model; i.year = dto.year
            i.askingPriceMinor = dto.askingPriceMinor; i.meterKm = dto.meterKm; i.meterHours = dto.meterHours
            i.distanceUnitRaw = dto.distanceUnit; i.sellerNotes = dto.sellerNotes; i.notes = dto.notes
            i.createdAt = dto.createdAt; i.convertedVehicleUID = dto.convertedVehicleID
            context.insert(i)
            for item in dto.items {
                let it = InspectionItem(inspectionUID: dto.id, section: .specific, templateKey: item.templateKey, label: item.label, position: item.position)
                it.uid = item.id; it.sectionRaw = item.section; it.stateRaw = item.state; it.note = item.note
                context.insert(it)
            }
            for repair in dto.repairs {
                let rp = InspectionRepair(inspectionUID: dto.id, label: repair.label, currency: repair.currency, position: repair.position)
                rp.uid = repair.id; rp.amountMinor = repair.amountMinor
                context.insert(rp)
            }
        }
        for dto in data.attachments {
            let a = Attachment(
                owner: AttachmentOwner(rawValue: dto.ownerKind) ?? .service, ownerUID: dto.ownerID, fileName: dto.fileName,
                originalName: dto.originalName, mediaType: MediaType(rawValue: dto.mediaType) ?? .image,
                byteCount: dto.byteCount, sha256: dto.sha256)
            a.uid = dto.id; a.createdAt = dto.createdAt
            context.insert(a)
        }
    }
}
