import Foundation

/// Échéance d'un rappel : une date, un seuil de distance, un seuil d'heures, ou une combinaison.
public struct ReminderDue: Equatable, Sendable {
    public var date: Date?
    public var distanceKm: Double?
    public var hours: Double?

    public init(date: Date? = nil, distanceKm: Double? = nil, hours: Double? = nil) {
        self.date = date
        self.distanceKm = distanceKm
        self.hours = hours
    }

    public var isEmpty: Bool { date == nil && distanceKm == nil && hours == nil }
}

public enum DueState: Int, Comparable, Sendable {
    case ok = 0
    case soon = 1
    case due = 2

    public static func < (a: DueState, b: DueState) -> Bool { a.rawValue < b.rawValue }
}

public enum DueTrigger: String, Sendable {
    case date
    case distance
    case hours
}

/// Seuils à partir desquels une échéance est dite « proche ».
public struct DueThresholds: Sendable {
    public var days: Int
    public var kilometers: Double
    public var hours: Double

    public init(days: Int = 30, kilometers: Double = 500, hours: Double = 10) {
        self.days = days
        self.kilometers = kilometers
        self.hours = hours
    }

    public static let standard = DueThresholds()
}

/// État d'un rappel : il devient dû à la première échéance atteinte.
public struct ReminderStatus: Equatable, Sendable {
    public var state: DueState
    /// Critère le plus avancé, celui qu'il faut afficher.
    public var trigger: DueTrigger?
    /// Jours restants (négatif si dépassé), si le rappel a une date.
    public var remainingDays: Int?
    /// Kilomètres restants, si le rappel a un seuil et qu'un relevé existe.
    public var remainingKm: Double?
    /// Heures restantes, si le rappel a un seuil et qu'un relevé existe.
    public var remainingHours: Double?
    /// Un seuil de compteur existe mais aucun relevé ne permet de l'évaluer.
    public var missingReading: Bool
}

public enum ReminderEvaluator {
    public static func status(
        due: ReminderDue, currentKm: Double?, currentHours: Double?, now: Date,
        calendar: Calendar = .current, thresholds: DueThresholds = .standard
    ) -> ReminderStatus {
        var candidates: [(trigger: DueTrigger, state: DueState, urgency: Double)] = []
        var remainingDays: Int?
        var remainingKm: Double?
        var remainingHours: Double?
        var missing = false

        if let date = due.date {
            let days: Int = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
            remainingDays = days
            let state: DueState = days <= 0 ? .due : (days <= thresholds.days ? .soon : .ok)
            candidates.append((.date, state, Double(days) / Double(max(1, thresholds.days))))
        }
        if let threshold = due.distanceKm {
            if let currentKm {
                let remaining: Double = threshold - currentKm
                remainingKm = remaining
                let state: DueState = remaining <= 0 ? .due : (remaining <= thresholds.kilometers ? .soon : .ok)
                candidates.append((.distance, state, remaining / max(1, thresholds.kilometers)))
            } else {
                missing = true
            }
        }
        if let threshold = due.hours {
            if let currentHours {
                let remaining: Double = threshold - currentHours
                remainingHours = remaining
                let state: DueState = remaining <= 0 ? .due : (remaining <= thresholds.hours ? .soon : .ok)
                candidates.append((.hours, state, remaining / max(1, thresholds.hours)))
            } else {
                missing = true
            }
        }

        let best = candidates.min { a, b in
            if a.state != b.state { return a.state > b.state }
            return a.urgency < b.urgency
        }
        return ReminderStatus(
            state: best?.state ?? .ok, trigger: best?.trigger, remainingDays: remainingDays,
            remainingKm: remainingKm, remainingHours: remainingHours, missingReading: missing)
    }

    /// Ordre d'affichage : les plus urgents d'abord.
    public static func moreUrgent(_ a: ReminderStatus, _ b: ReminderStatus, thresholds: DueThresholds = .standard) -> Bool {
        if a.state != b.state { return a.state > b.state }
        return urgency(a, thresholds) < urgency(b, thresholds)
    }

    private static func urgency(_ status: ReminderStatus, _ thresholds: DueThresholds) -> Double {
        var values: [Double] = []
        if let days = status.remainingDays { values.append(Double(days) / Double(max(1, thresholds.days))) }
        if let km = status.remainingKm { values.append(km / max(1, thresholds.kilometers)) }
        if let hours = status.remainingHours { values.append(hours / max(1, thresholds.hours)) }
        return values.min() ?? .greatestFiniteMagnitude
    }
}

/// Périodicité saisie ou confirmée par l'utilisateur.
public struct ReminderRecurrence: Equatable, Sendable {
    public var months: Int?
    public var kilometers: Double?
    public var hours: Double?

    public init(months: Int? = nil, kilometers: Double? = nil, hours: Double? = nil) {
        self.months = months
        self.kilometers = kilometers
        self.hours = hours
    }

    public var isEmpty: Bool { (months ?? 0) <= 0 && (kilometers ?? 0) <= 0 && (hours ?? 0) <= 0 }

    /// Prochaine échéance, comptée depuis la réalisation.
    public func next(from date: Date, km: Double?, hours currentHours: Double?, calendar: Calendar = .current) -> ReminderDue {
        var due = ReminderDue()
        if let months, months > 0 { due.date = calendar.date(byAdding: .month, value: months, to: date) }
        if let kilometers, kilometers > 0, let km { due.distanceKm = km + kilometers }
        if let hours, hours > 0, let currentHours { due.hours = currentHours + hours }
        return due
    }
}

/// Une notification locale à programmer.
public struct PlannedNotification: Equatable, Sendable {
    public enum Moment: String, Sendable { case ahead, dueDay }
    public var identifier: String
    public var reminderID: UUID
    public var moment: Moment
    public var fireDate: Date
}

/// Rappel daté, vu par le planificateur de notifications.
public struct DatedReminder: Sendable {
    public var id: UUID
    public var dueDate: Date
    public var isCompleted: Bool

    public init(id: UUID, dueDate: Date, isCompleted: Bool) {
        self.id = id
        self.dueDate = dueDate
        self.isCompleted = isCompleted
    }
}

/// Calcule l'ensemble exact des notifications à programmer : les notifications
/// ne concernent que les rappels datés ; les seuils de compteur s'évaluent dans l'app.
public enum NotificationPlanner {
    public static let prefix = "rappel-"
    /// iOS garde au plus 64 notifications locales en attente.
    public static let limit = 60
    public static let daysAhead = 7
    public static let hourOfDay = 9

    public static func identifier(_ id: UUID, _ moment: PlannedNotification.Moment) -> String {
        "\(prefix)\(id.uuidString)-\(moment.rawValue)"
    }

    public static func plan(_ reminders: [DatedReminder], now: Date, calendar: Calendar = .current) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []
        for reminder in reminders where !reminder.isCompleted {
            let day: Date = calendar.startOfDay(for: reminder.dueDate)
            guard let dueFire = calendar.date(bySettingHour: hourOfDay, minute: 0, second: 0, of: day) else { continue }
            if dueFire > now {
                planned.append(PlannedNotification(
                    identifier: identifier(reminder.id, .dueDay), reminderID: reminder.id, moment: .dueDay, fireDate: dueFire))
            }
            if let ahead = calendar.date(byAdding: .day, value: -daysAhead, to: dueFire), ahead > now {
                planned.append(PlannedNotification(
                    identifier: identifier(reminder.id, .ahead), reminderID: reminder.id, moment: .ahead, fireDate: ahead))
            }
        }
        planned.sort { a, b in
            a.fireDate != b.fireDate ? a.fireDate < b.fireDate : a.identifier < b.identifier
        }
        return Array(planned.prefix(limit))
    }
}
