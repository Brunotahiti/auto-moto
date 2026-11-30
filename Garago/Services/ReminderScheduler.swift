import CarnetCore
import Foundation
import UserNotifications

/// Un rappel daté à annoncer.
struct ReminderNotice: Equatable {
    var id: UUID
    var title: String
    var vehicleName: String
    var dueDate: Date
    var isCompleted: Bool
}

enum NotificationPermission: Equatable {
    case notDetermined
    case granted
    case denied
}

/// Accès au centre de notifications, abstrait pour les tests.
protocol NotificationClient: Sendable {
    func permission() async -> NotificationPermission
    func requestPermission() async -> Bool
    func pendingIdentifiers() async -> [String]
    func add(identifier: String, title: String, body: String, date: DateComponents) async throws
    func remove(identifiers: [String]) async
}

struct SystemNotificationClient: NotificationClient {
    func permission() async -> NotificationPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .granted
        }
    }

    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func pendingIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    func add(identifier: String, title: String, body: String, date: DateComponents) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    func remove(identifiers: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}

/// Programme les notifications des rappels datés. Les seuils de compteur ne produisent
/// pas de notification : ils sont évalués dans l'app, à l'ouverture et après chaque relevé.
struct ReminderScheduler {
    var client: NotificationClient = SystemNotificationClient()
    var calendar: Calendar = .current

    /// Met les notifications en attente en accord exact avec les rappels : ajoute, met à
    /// jour et retire. Programmer deux fois de suite ne crée aucun doublon (mêmes identifiants).
    func sync(_ notices: [ReminderNotice], now: Date = Date()) async {
        let pending: [String] = await client.pendingIdentifiers().filter { $0.hasPrefix(NotificationPlanner.prefix) }
        guard await client.permission() == .granted else {
            await client.remove(identifiers: pending)
            return
        }
        let plan: [PlannedNotification] = NotificationPlanner.plan(
            notices.map { DatedReminder(id: $0.id, dueDate: $0.dueDate, isCompleted: $0.isCompleted) }, now: now, calendar: calendar)
        let wanted = Set(plan.map(\.identifier))
        await client.remove(identifiers: pending.filter { !wanted.contains($0) })
        let byID: [UUID: ReminderNotice] = Dictionary(notices.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in plan {
            guard let notice = byID[item.reminderID] else { continue }
            let body: String
            switch item.moment {
            case .dueDay: body = String(localized: "Échéance aujourd’hui · \(notice.vehicleName)")
            case .ahead: body = String(localized: "Échéance dans \(NotificationPlanner.daysAhead) jours · \(notice.vehicleName)")
            }
            let components: DateComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: item.fireDate)
            try? await client.add(identifier: item.identifier, title: notice.title, body: body, date: components)
        }
    }
}
