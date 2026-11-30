import Foundation

/// Ce que l'app transmet au widget. Volontairement minimal : ni immatriculation, ni numéro
/// de série, ni facture, ni prix d'achat.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public struct Vehicle: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID
        public var name: String
        /// Type de véhicule (`VehicleKind.rawValue`), pour choisir le symbole.
        public var kind: String
        /// Dernier relevé, déjà mis en forme (« 52 480 km »), ou `nil`.
        public var lastReading: String?
        public var lastReadingDate: Date?
        public var hasMeter: Bool
        public var nextDue: Due?

        public init(id: UUID, name: String, kind: String, lastReading: String?, lastReadingDate: Date?, hasMeter: Bool, nextDue: Due?) {
            self.id = id; self.name = name; self.kind = kind; self.lastReading = lastReading
            self.lastReadingDate = lastReadingDate; self.hasMeter = hasMeter; self.nextDue = nextDue
        }
    }

    public struct Due: Codable, Equatable, Sendable {
        public var title: String
        /// Date d'échéance, si le rappel en a une : le widget recalcule les jours restants.
        public var date: Date?
        /// Seuil de compteur déjà mis en forme (« 60 000 km »), si le rappel en a un.
        public var threshold: String?
        /// État au moment de l'écriture : 0 à venir, 1 proche, 2 dépassée.
        public var state: Int

        public init(title: String, date: Date?, threshold: String?, state: Int) {
            self.title = title; self.date = date; self.threshold = threshold; self.state = state
        }

        /// État à l'instant `now` : la date peut avoir été atteinte depuis l'écriture.
        public func currentState(now: Date, calendar: Calendar = .current, thresholds: DueThresholds = .standard) -> DueState {
            var state: DueState = DueState(rawValue: self.state) ?? .ok
            if let days = remainingDays(now: now, calendar: calendar) {
                let byDate: DueState = days <= 0 ? .due : (days <= thresholds.days ? .soon : .ok)
                state = max(state, byDate)
            }
            return state
        }

        public func remainingDays(now: Date, calendar: Calendar = .current) -> Int? {
            guard let date else { return nil }
            return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day
        }
    }

    public var vehicles: [Vehicle]
    /// Véhicule affiché par défaut (celui sélectionné dans l'app).
    public var defaultVehicleID: UUID?
    public var updatedAt: Date

    public init(vehicles: [Vehicle], defaultVehicleID: UUID?, updatedAt: Date) {
        self.vehicles = vehicles
        self.defaultVehicleID = defaultVehicleID
        self.updatedAt = updatedAt
    }

    public static let appGroup = "group.com.manaprocess.garago"
    public static let fileName = "widget.json"
    public static let widgetKind = "ProchaineEcheance"

    public func vehicle(_ id: UUID?) -> Vehicle? {
        vehicles.first { $0.id == id } ?? vehicles.first { $0.id == defaultVehicleID } ?? vehicles.first
    }

    public static func fileURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent(fileName)
    }

    public static func load(from url: URL? = fileURL()) -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    public func save(to url: URL? = fileURL()) {
        guard let url, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: [.atomic])
    }
}
