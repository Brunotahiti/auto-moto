import Foundation
@testable import CarnetCore

/// Calendrier fixe (heure de Tahiti) pour des tests indépendants de la machine.
let tahiti: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Pacific/Tahiti") ?? .gmt
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    components.hour = hour
    return tahiti.date(from: components) ?? Date(timeIntervalSince1970: 0)
}

func reading(_ kind: MeterKind, _ date: Date, _ value: Double, created: Date? = nil) -> MeterReading {
    MeterReading(kind: kind, date: date, value: value, createdAt: created ?? date)
}
