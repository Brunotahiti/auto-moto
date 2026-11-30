import Foundation

// Contenu d'une sauvegarde. Ces structures sont le format d'échange stable :
// un champ ajouté plus tard doit être optionnel pour que les anciens fichiers restent lisibles.

public struct VehicleDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: String
    public var customKindLabel: String
    public var brand: String
    public var model: String
    public var year: Int?
    public var energy: String
    public var plate: String
    public var vin: String
    public var purchaseDate: Date?
    public var purchasePriceMinor: Int?
    public var purchaseCurrency: String?
    public var photoFile: String?
    public var meterConfig: String
    public var distanceUnit: String
    public var createdAt: Date
    public var salePriceMinor: Int?
    public var saleCurrency: String?
    public var saleDate: Date?
    public var estimatedResaleMinor: Int?
    public var estimatedResaleCurrency: String?
    public var annualBudgetMinor: Int?
    public var budgetCurrency: String?
    public var notes: String

    public init(id: UUID, name: String, kind: String, customKindLabel: String = "", brand: String = "", model: String = "",
                year: Int? = nil, energy: String, plate: String = "", vin: String = "", purchaseDate: Date? = nil,
                purchasePriceMinor: Int? = nil, purchaseCurrency: String? = nil, photoFile: String? = nil,
                meterConfig: String, distanceUnit: String, createdAt: Date, salePriceMinor: Int? = nil,
                saleCurrency: String? = nil, saleDate: Date? = nil, estimatedResaleMinor: Int? = nil,
                estimatedResaleCurrency: String? = nil, annualBudgetMinor: Int? = nil, budgetCurrency: String? = nil,
                notes: String = "") {
        self.id = id; self.name = name; self.kind = kind; self.customKindLabel = customKindLabel
        self.brand = brand; self.model = model; self.year = year; self.energy = energy
        self.plate = plate; self.vin = vin; self.purchaseDate = purchaseDate
        self.purchasePriceMinor = purchasePriceMinor; self.purchaseCurrency = purchaseCurrency
        self.photoFile = photoFile; self.meterConfig = meterConfig; self.distanceUnit = distanceUnit
        self.createdAt = createdAt; self.salePriceMinor = salePriceMinor; self.saleCurrency = saleCurrency
        self.saleDate = saleDate; self.estimatedResaleMinor = estimatedResaleMinor
        self.estimatedResaleCurrency = estimatedResaleCurrency; self.annualBudgetMinor = annualBudgetMinor
        self.budgetCurrency = budgetCurrency; self.notes = notes
    }
}

public struct ReadingDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var kind: String
    public var date: Date
    public var value: Double
    public var createdAt: Date
    public var note: String
    /// Origine : `manual`, `service`, `fuel` ou `charge`.
    public var sourceKind: String
    public var sourceID: UUID?
    /// L'utilisateur a confirmé ce relevé malgré une baisse dans la chronologie.
    public var confirmedDrop: Bool

    public init(id: UUID, vehicleID: UUID, kind: String, date: Date, value: Double, createdAt: Date, note: String = "",
                sourceKind: String = "manual", sourceID: UUID? = nil, confirmedDrop: Bool = false) {
        self.id = id; self.vehicleID = vehicleID; self.kind = kind; self.date = date; self.value = value
        self.createdAt = createdAt; self.note = note; self.sourceKind = sourceKind; self.sourceID = sourceID
        self.confirmedDrop = confirmedDrop
    }
}

public struct ServiceLineDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var kind: String
    public var label: String
    public var reference: String
    public var quantity: Double
    public var amountMinor: Int?
    public var position: Int

    public init(id: UUID, kind: String, label: String, reference: String = "", quantity: Double = 1, amountMinor: Int? = nil, position: Int) {
        self.id = id; self.kind = kind; self.label = label; self.reference = reference
        self.quantity = quantity; self.amountMinor = amountMinor; self.position = position
    }
}

public struct ServiceDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var date: Date
    public var category: String
    public var customLabel: String
    public var summary: String
    public var provider: String
    public var amountMinor: Int?
    public var currency: String
    public var notes: String
    public var createdAt: Date
    public var lines: [ServiceLineDTO]

    public init(id: UUID, vehicleID: UUID, date: Date, category: String, customLabel: String = "", summary: String = "",
                provider: String = "", amountMinor: Int? = nil, currency: String, notes: String = "", createdAt: Date,
                lines: [ServiceLineDTO] = []) {
        self.id = id; self.vehicleID = vehicleID; self.date = date; self.category = category
        self.customLabel = customLabel; self.summary = summary; self.provider = provider
        self.amountMinor = amountMinor; self.currency = currency; self.notes = notes
        self.createdAt = createdAt; self.lines = lines
    }
}

public struct ExpenseDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var date: Date
    public var category: String
    public var label: String
    public var amountMinor: Int?
    public var currency: String
    public var notes: String
    public var createdAt: Date

    public init(id: UUID, vehicleID: UUID, date: Date, category: String, label: String = "", amountMinor: Int? = nil,
                currency: String, notes: String = "", createdAt: Date) {
        self.id = id; self.vehicleID = vehicleID; self.date = date; self.category = category; self.label = label
        self.amountMinor = amountMinor; self.currency = currency; self.notes = notes; self.createdAt = createdAt
    }
}

public struct FuelDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var date: Date
    public var liters: Double
    public var isFull: Bool
    public var amountMinor: Int?
    public var currency: String
    public var station: String
    public var notes: String
    public var createdAt: Date

    public init(id: UUID, vehicleID: UUID, date: Date, liters: Double, isFull: Bool, amountMinor: Int? = nil,
                currency: String, station: String = "", notes: String = "", createdAt: Date) {
        self.id = id; self.vehicleID = vehicleID; self.date = date; self.liters = liters; self.isFull = isFull
        self.amountMinor = amountMinor; self.currency = currency; self.station = station; self.notes = notes
        self.createdAt = createdAt
    }
}

public struct ChargeDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var date: Date
    public var kWh: Double
    public var amountMinor: Int?
    public var currency: String
    public var place: String
    public var notes: String
    public var createdAt: Date

    public init(id: UUID, vehicleID: UUID, date: Date, kWh: Double, amountMinor: Int? = nil, currency: String,
                place: String = "", notes: String = "", createdAt: Date) {
        self.id = id; self.vehicleID = vehicleID; self.date = date; self.kWh = kWh; self.amountMinor = amountMinor
        self.currency = currency; self.place = place; self.notes = notes; self.createdAt = createdAt
    }
}

public struct ReminderDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var title: String
    public var category: String?
    public var dueDate: Date?
    public var dueDistanceKm: Double?
    public var dueHours: Double?
    public var intervalMonths: Int?
    public var intervalKm: Double?
    public var intervalHours: Double?
    public var notes: String
    public var completedAt: Date?
    public var createdAt: Date
    /// Rappel attaché à un document (expiration).
    public var documentID: UUID?

    public init(id: UUID, vehicleID: UUID, title: String, category: String? = nil, dueDate: Date? = nil,
                dueDistanceKm: Double? = nil, dueHours: Double? = nil, intervalMonths: Int? = nil,
                intervalKm: Double? = nil, intervalHours: Double? = nil, notes: String = "", completedAt: Date? = nil,
                createdAt: Date, documentID: UUID? = nil) {
        self.id = id; self.vehicleID = vehicleID; self.title = title; self.category = category
        self.dueDate = dueDate; self.dueDistanceKm = dueDistanceKm; self.dueHours = dueHours
        self.intervalMonths = intervalMonths; self.intervalKm = intervalKm; self.intervalHours = intervalHours
        self.notes = notes; self.completedAt = completedAt; self.createdAt = createdAt; self.documentID = documentID
    }
}

public struct DocumentDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var vehicleID: UUID
    public var section: String
    public var title: String
    public var date: Date?
    public var expiry: Date?
    public var notes: String
    public var createdAt: Date

    public init(id: UUID, vehicleID: UUID, section: String, title: String, date: Date? = nil, expiry: Date? = nil,
                notes: String = "", createdAt: Date) {
        self.id = id; self.vehicleID = vehicleID; self.section = section; self.title = title
        self.date = date; self.expiry = expiry; self.notes = notes; self.createdAt = createdAt
    }
}

public struct InspectionItemDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var section: String
    public var templateKey: String?
    public var label: String
    public var state: String
    public var note: String
    public var position: Int

    public init(id: UUID, section: String, templateKey: String? = nil, label: String = "", state: String, note: String = "", position: Int) {
        self.id = id; self.section = section; self.templateKey = templateKey; self.label = label
        self.state = state; self.note = note; self.position = position
    }
}

public struct InspectionRepairDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var amountMinor: Int?
    public var currency: String
    public var position: Int

    public init(id: UUID, label: String, amountMinor: Int? = nil, currency: String, position: Int) {
        self.id = id; self.label = label; self.amountMinor = amountMinor; self.currency = currency; self.position = position
    }
}

public struct InspectionDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var kind: String
    public var customKindLabel: String
    public var brand: String
    public var model: String
    public var year: Int?
    public var askingPriceMinor: Int?
    public var currency: String
    public var meterKm: Double?
    public var meterHours: Double?
    public var distanceUnit: String
    public var sellerNotes: String
    public var notes: String
    public var createdAt: Date
    public var convertedVehicleID: UUID?
    public var items: [InspectionItemDTO]
    public var repairs: [InspectionRepairDTO]

    public init(id: UUID, title: String, kind: String, customKindLabel: String = "", brand: String = "", model: String = "",
                year: Int? = nil, askingPriceMinor: Int? = nil, currency: String, meterKm: Double? = nil,
                meterHours: Double? = nil, distanceUnit: String = "kilometers", sellerNotes: String = "", notes: String = "",
                createdAt: Date, convertedVehicleID: UUID? = nil, items: [InspectionItemDTO] = [],
                repairs: [InspectionRepairDTO] = []) {
        self.id = id; self.title = title; self.kind = kind; self.customKindLabel = customKindLabel
        self.brand = brand; self.model = model; self.year = year; self.askingPriceMinor = askingPriceMinor
        self.currency = currency; self.meterKm = meterKm; self.meterHours = meterHours
        self.distanceUnit = distanceUnit; self.sellerNotes = sellerNotes; self.notes = notes
        self.createdAt = createdAt; self.convertedVehicleID = convertedVehicleID; self.items = items; self.repairs = repairs
    }
}

/// Propriétaire d'une pièce jointe.
public enum AttachmentOwner: String, Codable, CaseIterable, Sendable {
    case service
    case expense
    case fuel
    case charge
    case document
    case inspection
}

public struct AttachmentDTO: Codable, Equatable, Sendable {
    public var id: UUID
    public var ownerKind: String
    public var ownerID: UUID
    /// Nom du fichier dans le dossier des pièces (jamais un chemin).
    public var fileName: String
    public var originalName: String
    /// `image` ou `pdf`.
    public var mediaType: String
    public var byteCount: Int
    public var sha256: String
    public var createdAt: Date

    public init(id: UUID, ownerKind: String, ownerID: UUID, fileName: String, originalName: String, mediaType: String,
                byteCount: Int, sha256: String, createdAt: Date) {
        self.id = id; self.ownerKind = ownerKind; self.ownerID = ownerID; self.fileName = fileName
        self.originalName = originalName; self.mediaType = mediaType; self.byteCount = byteCount
        self.sha256 = sha256; self.createdAt = createdAt
    }
}

public struct LogbookSettingsDTO: Codable, Equatable, Sendable {
    public var defaultCurrency: String
    public var selectedVehicleID: UUID?
    public var freeActiveVehicleID: UUID?

    public init(defaultCurrency: String, selectedVehicleID: UUID? = nil, freeActiveVehicleID: UUID? = nil) {
        self.defaultCurrency = defaultCurrency
        self.selectedVehicleID = selectedVehicleID
        self.freeActiveVehicleID = freeActiveVehicleID
    }
}

/// Tout le carnet. Les droits d'achat n'y figurent pas : ils restent gérés par StoreKit.
public struct LogbookData: Codable, Equatable, Sendable {
    public var vehicles: [VehicleDTO] = []
    public var readings: [ReadingDTO] = []
    public var services: [ServiceDTO] = []
    public var expenses: [ExpenseDTO] = []
    public var fuels: [FuelDTO] = []
    public var charges: [ChargeDTO] = []
    public var reminders: [ReminderDTO] = []
    public var documents: [DocumentDTO] = []
    public var inspections: [InspectionDTO] = []
    public var attachments: [AttachmentDTO] = []
    public var settings: LogbookSettingsDTO?

    public init() {}

    public var counts: [String: Int] {
        [
            "vehicles": vehicles.count, "readings": readings.count, "services": services.count,
            "expenses": expenses.count, "fuels": fuels.count, "charges": charges.count,
            "reminders": reminders.count, "documents": documents.count, "inspections": inspections.count,
            "attachments": attachments.count,
        ]
    }

    /// Noms de tous les fichiers référencés : pièces jointes et photos de véhicule.
    public var referencedFiles: Set<String> {
        Set(attachments.map(\.fileName)).union(vehicles.compactMap(\.photoFile))
    }
}
