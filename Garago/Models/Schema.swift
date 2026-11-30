import CarnetCore
import Foundation
import SwiftData

/// Schéma SwiftData, version 1. Toute évolution passe par une nouvelle version
/// (`CarnetSchemaV2`…) et une étape dans `CarnetMigrationPlan`, sans jamais
/// supprimer de donnée existante.
///
/// Les fiches sont reliées par identifiant (`vehicleUID`, `ownerUID`…) plutôt que
/// par relations SwiftData : la sauvegarde et la restauration restent ainsi simples
/// à vérifier, et les suppressions en cascade sont explicites dans `Logbook`.
enum CarnetSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Vehicle.self, Reading.self, ServiceRecord.self, ServiceLine.self, Expense.self, Fuel.self, Charge.self,
         Reminder.self, VehicleDocument.self, Inspection.self, InspectionItem.self, InspectionRepair.self, Attachment.self]
    }

    @Model
    final class Vehicle {
        var uid: UUID = UUID()
        var name: String = ""
        var kindRaw: String = VehicleKind.car.rawValue
        var customKindLabel: String = ""
        var brand: String = ""
        var model: String = ""
        var year: Int?
        var energyRaw: String = EnergyKind.combustion.rawValue
        var plate: String = ""
        var vin: String = ""
        var purchaseDate: Date?
        var purchasePriceMinor: Int?
        var purchaseCurrency: String?
        var photoFile: String?
        var meterConfigRaw: String = MeterConfig.distance.rawValue
        var distanceUnitRaw: String = DistanceUnit.kilometers.rawValue
        var createdAt: Date = Date()
        var salePriceMinor: Int?
        var saleCurrency: String?
        var saleDate: Date?
        var estimatedResaleMinor: Int?
        var estimatedResaleCurrency: String?
        var annualBudgetMinor: Int?
        var budgetCurrency: String?
        var notes: String = ""

        init(name: String, kind: VehicleKind) {
            self.uid = UUID()
            self.name = name
            self.kindRaw = kind.rawValue
            self.energyRaw = kind.suggestedEnergy.rawValue
            self.meterConfigRaw = kind.suggestedMeter.rawValue
            self.createdAt = Date()
        }
    }

    @Model
    final class Reading {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var kindRaw: String = MeterKind.distance.rawValue
        var date: Date = Date()
        /// Valeur normalisée : kilomètres ou heures.
        var value: Double = 0
        var createdAt: Date = Date()
        var note: String = ""
        var sourceKindRaw: String = ReadingSource.manual.rawValue
        var sourceUID: UUID?
        var confirmedDrop: Bool = false

        init(vehicleUID: UUID, kind: MeterKind, date: Date, value: Double, source: ReadingSource = .manual, sourceUID: UUID? = nil) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.kindRaw = kind.rawValue
            self.date = date
            self.value = value
            self.createdAt = Date()
            self.sourceKindRaw = source.rawValue
            self.sourceUID = sourceUID
        }
    }

    @Model
    final class ServiceRecord {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var date: Date = Date()
        var categoryRaw: String = ServiceCategory.service.rawValue
        var customLabel: String = ""
        var summary: String = ""
        var provider: String = ""
        var amountMinor: Int?
        var currency: String = "XPF"
        var notes: String = ""
        var createdAt: Date = Date()

        init(vehicleUID: UUID, date: Date, category: ServiceCategory, currency: String) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.date = date
            self.categoryRaw = category.rawValue
            self.currency = currency
            self.createdAt = Date()
        }
    }

    @Model
    final class ServiceLine {
        var uid: UUID = UUID()
        var serviceUID: UUID = UUID()
        var kindRaw: String = ServiceLineKind.part.rawValue
        var label: String = ""
        var reference: String = ""
        var quantity: Double = 1
        var amountMinor: Int?
        var position: Int = 0

        init(serviceUID: UUID, kind: ServiceLineKind, label: String, position: Int) {
            self.uid = UUID()
            self.serviceUID = serviceUID
            self.kindRaw = kind.rawValue
            self.label = label
            self.position = position
        }
    }

    @Model
    final class Expense {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var date: Date = Date()
        var categoryRaw: String = ExpenseCategory.other.rawValue
        var label: String = ""
        var amountMinor: Int?
        var currency: String = "XPF"
        var notes: String = ""
        var createdAt: Date = Date()

        init(vehicleUID: UUID, date: Date, category: ExpenseCategory, currency: String) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.date = date
            self.categoryRaw = category.rawValue
            self.currency = currency
            self.createdAt = Date()
        }
    }

    @Model
    final class Fuel {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var date: Date = Date()
        var liters: Double = 0
        var isFull: Bool = true
        var amountMinor: Int?
        var currency: String = "XPF"
        var station: String = ""
        var notes: String = ""
        var createdAt: Date = Date()

        init(vehicleUID: UUID, date: Date, liters: Double, isFull: Bool, currency: String) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.date = date
            self.liters = liters
            self.isFull = isFull
            self.currency = currency
            self.createdAt = Date()
        }
    }

    @Model
    final class Charge {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var date: Date = Date()
        var kWh: Double = 0
        var amountMinor: Int?
        var currency: String = "XPF"
        var place: String = ""
        var notes: String = ""
        var createdAt: Date = Date()

        init(vehicleUID: UUID, date: Date, kWh: Double, currency: String) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.date = date
            self.kWh = kWh
            self.currency = currency
            self.createdAt = Date()
        }
    }

    @Model
    final class Reminder {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var title: String = ""
        var categoryRaw: String?
        var dueDate: Date?
        var dueDistanceKm: Double?
        var dueHours: Double?
        var intervalMonths: Int?
        var intervalKm: Double?
        var intervalHours: Double?
        var notes: String = ""
        var completedAt: Date?
        var createdAt: Date = Date()
        var documentUID: UUID?

        init(vehicleUID: UUID, title: String) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.title = title
            self.createdAt = Date()
        }
    }

    @Model
    final class VehicleDocument {
        var uid: UUID = UUID()
        var vehicleUID: UUID = UUID()
        var sectionRaw: String = DocumentSection.other.rawValue
        var title: String = ""
        var date: Date?
        var expiry: Date?
        var notes: String = ""
        var createdAt: Date = Date()

        init(vehicleUID: UUID, section: DocumentSection, title: String) {
            self.uid = UUID()
            self.vehicleUID = vehicleUID
            self.sectionRaw = section.rawValue
            self.title = title
            self.createdAt = Date()
        }
    }

    @Model
    final class Inspection {
        var uid: UUID = UUID()
        var title: String = ""
        var kindRaw: String = VehicleKind.car.rawValue
        var customKindLabel: String = ""
        var brand: String = ""
        var model: String = ""
        var year: Int?
        var askingPriceMinor: Int?
        var currency: String = "XPF"
        var meterKm: Double?
        var meterHours: Double?
        var distanceUnitRaw: String = DistanceUnit.kilometers.rawValue
        var sellerNotes: String = ""
        var notes: String = ""
        var createdAt: Date = Date()
        var convertedVehicleUID: UUID?

        init(title: String, kind: VehicleKind, currency: String) {
            self.uid = UUID()
            self.title = title
            self.kindRaw = kind.rawValue
            self.currency = currency
            self.createdAt = Date()
        }
    }

    @Model
    final class InspectionItem {
        var uid: UUID = UUID()
        var inspectionUID: UUID = UUID()
        var sectionRaw: String = InspectionSection.specific.rawValue
        var templateKey: String?
        var label: String = ""
        var stateRaw: String = InspectionItemState.toCheck.rawValue
        var note: String = ""
        var position: Int = 0

        init(inspectionUID: UUID, section: InspectionSection, templateKey: String?, label: String = "", position: Int) {
            self.uid = UUID()
            self.inspectionUID = inspectionUID
            self.sectionRaw = section.rawValue
            self.templateKey = templateKey
            self.label = label
            self.position = position
        }
    }

    @Model
    final class InspectionRepair {
        var uid: UUID = UUID()
        var inspectionUID: UUID = UUID()
        var label: String = ""
        var amountMinor: Int?
        var currency: String = "XPF"
        var position: Int = 0

        init(inspectionUID: UUID, label: String, currency: String, position: Int) {
            self.uid = UUID()
            self.inspectionUID = inspectionUID
            self.label = label
            self.currency = currency
            self.position = position
        }
    }

    @Model
    final class Attachment {
        var uid: UUID = UUID()
        var ownerKindRaw: String = AttachmentOwner.service.rawValue
        var ownerUID: UUID = UUID()
        var fileName: String = ""
        var originalName: String = ""
        var mediaTypeRaw: String = MediaType.image.rawValue
        var byteCount: Int = 0
        var sha256: String = ""
        var createdAt: Date = Date()

        init(owner: AttachmentOwner, ownerUID: UUID, fileName: String, originalName: String, mediaType: MediaType, byteCount: Int, sha256: String) {
            self.uid = UUID()
            self.ownerKindRaw = owner.rawValue
            self.ownerUID = ownerUID
            self.fileName = fileName
            self.originalName = originalName
            self.mediaTypeRaw = mediaType.rawValue
            self.byteCount = byteCount
            self.sha256 = sha256
            self.createdAt = Date()
        }
    }
}

enum CarnetMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [CarnetSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Origine d'un relevé de compteur.
enum ReadingSource: String, Codable {
    case manual
    case service
    case fuel
    case charge
}

enum MediaType: String, Codable {
    case image
    case pdf
}

typealias Vehicle = CarnetSchemaV1.Vehicle
typealias Reading = CarnetSchemaV1.Reading
typealias ServiceRecord = CarnetSchemaV1.ServiceRecord
typealias ServiceLine = CarnetSchemaV1.ServiceLine
typealias Expense = CarnetSchemaV1.Expense
typealias Fuel = CarnetSchemaV1.Fuel
typealias Charge = CarnetSchemaV1.Charge
typealias Reminder = CarnetSchemaV1.Reminder
typealias VehicleDocument = CarnetSchemaV1.VehicleDocument
typealias Inspection = CarnetSchemaV1.Inspection
typealias InspectionItem = CarnetSchemaV1.InspectionItem
typealias InspectionRepair = CarnetSchemaV1.InspectionRepair
typealias Attachment = CarnetSchemaV1.Attachment

// MARK: - Accès typés

extension Vehicle {
    var kind: VehicleKind {
        get { VehicleKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
    var energy: EnergyKind {
        get { EnergyKind(rawValue: energyRaw) ?? .combustion }
        set { energyRaw = newValue.rawValue }
    }
    var meterConfig: MeterConfig {
        get { MeterConfig(rawValue: meterConfigRaw) ?? .distance }
        set { meterConfigRaw = newValue.rawValue }
    }
    var distanceUnit: DistanceUnit {
        get { DistanceUnit(rawValue: distanceUnitRaw) ?? .kilometers }
        set { distanceUnitRaw = newValue.rawValue }
    }
    var purchasePrice: Money? {
        guard let purchasePriceMinor, let purchaseCurrency else { return nil }
        return Money(minor: purchasePriceMinor, currency: purchaseCurrency)
    }
    var salePrice: Money? {
        guard let salePriceMinor, let saleCurrency else { return nil }
        return Money(minor: salePriceMinor, currency: saleCurrency)
    }
    var estimatedResale: Money? {
        guard let estimatedResaleMinor, let estimatedResaleCurrency else { return nil }
        return Money(minor: estimatedResaleMinor, currency: estimatedResaleCurrency)
    }
    var annualBudget: Money? {
        guard let annualBudgetMinor, let budgetCurrency else { return nil }
        return Money(minor: annualBudgetMinor, currency: budgetCurrency)
    }
    /// Marque et modèle, s'ils sont renseignés.
    var makeAndModel: String {
        [brand, model].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

extension Reading {
    var kind: MeterKind { MeterKind(rawValue: kindRaw) ?? .distance }
    var source: ReadingSource { ReadingSource(rawValue: sourceKindRaw) ?? .manual }
    var core: MeterReading { MeterReading(id: uid, kind: kind, date: date, value: value, createdAt: createdAt) }
}

extension ServiceRecord {
    var category: ServiceCategory {
        get { ServiceCategory(rawValue: categoryRaw) ?? .custom }
        set { categoryRaw = newValue.rawValue }
    }
    var money: Money? { amountMinor.map { Money(minor: $0, currency: currency) } }
}

extension ServiceLine {
    var kind: ServiceLineKind {
        get { ServiceLineKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
}

extension Expense {
    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
    var money: Money? { amountMinor.map { Money(minor: $0, currency: currency) } }
}

extension Fuel {
    var money: Money? { amountMinor.map { Money(minor: $0, currency: currency) } }
}

extension Charge {
    var money: Money? { amountMinor.map { Money(minor: $0, currency: currency) } }
}

extension Reminder {
    var due: ReminderDue { ReminderDue(date: dueDate, distanceKm: dueDistanceKm, hours: dueHours) }
    var recurrence: ReminderRecurrence { ReminderRecurrence(months: intervalMonths, kilometers: intervalKm, hours: intervalHours) }
    var isCompleted: Bool { completedAt != nil }
    var category: ServiceCategory? { categoryRaw.flatMap(ServiceCategory.init(rawValue:)) }
}

extension VehicleDocument {
    var section: DocumentSection {
        get { DocumentSection(rawValue: sectionRaw) ?? .other }
        set { sectionRaw = newValue.rawValue }
    }
}

extension Inspection {
    var kind: VehicleKind {
        get { VehicleKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
    var distanceUnit: DistanceUnit {
        get { DistanceUnit(rawValue: distanceUnitRaw) ?? .kilometers }
        set { distanceUnitRaw = newValue.rawValue }
    }
    var askingPrice: Money? { askingPriceMinor.map { Money(minor: $0, currency: currency) } }
}

extension InspectionItem {
    var section: InspectionSection { InspectionSection(rawValue: sectionRaw) ?? .specific }
    var state: InspectionItemState {
        get { InspectionItemState(rawValue: stateRaw) ?? .toCheck }
        set { stateRaw = newValue.rawValue }
    }
}

extension InspectionRepair {
    var money: Money? { amountMinor.map { Money(minor: $0, currency: currency) } }
}

extension Attachment {
    var owner: AttachmentOwner { AttachmentOwner(rawValue: ownerKindRaw) ?? .service }
    var mediaType: MediaType { MediaType(rawValue: mediaTypeRaw) ?? .image }
}
