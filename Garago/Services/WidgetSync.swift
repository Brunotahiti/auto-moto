import CarnetCore
import Foundation
import WidgetKit

/// Écrit l'instantané lu par le widget, à chaque modification du carnet.
@MainActor
enum WidgetSync {
    /// Construit l'instantané : prochaine échéance et dernier relevé de chaque véhicule.
    /// Aucune immatriculation, aucun numéro de série, aucune facture, aucun prix.
    static func snapshot(_ logbook: Logbook, selected: UUID?, now: Date = Date()) -> WidgetSnapshot {
        let vehicles: [WidgetSnapshot.Vehicle] = logbook.vehicles.map { vehicle in
            let readings: [MeterReading] = logbook.coreReadings(vehicleUID: vehicle.uid)
            let latest: MeterReading? = vehicle.meterConfig.kinds
                .compactMap { Readings.current(readings, kind: $0) }
                .max { $0.date < $1.date }
            let next = logbook.openReminders(vehicleUID: vehicle.uid, now: now).first
            return WidgetSnapshot.Vehicle(
                id: vehicle.uid, name: vehicle.name, kind: vehicle.kindRaw,
                lastReading: latest.map { Fmt.meter($0.value, kind: $0.kind, unit: vehicle.distanceUnit) },
                lastReadingDate: latest?.date, hasMeter: vehicle.meterConfig != .none,
                nextDue: next.map { item in
                    var parts: [String] = []
                    if let km = item.reminder.dueDistanceKm { parts.append(Fmt.distance(km: km, unit: vehicle.distanceUnit)) }
                    if let hours = item.reminder.dueHours { parts.append(Fmt.hours(hours)) }
                    return WidgetSnapshot.Due(
                        title: item.reminder.title, date: item.reminder.dueDate,
                        threshold: parts.isEmpty ? nil : parts.joined(separator: " · "), state: item.status.state.rawValue)
                })
        }
        return WidgetSnapshot(vehicles: vehicles, defaultVehicleID: selected, updatedAt: now)
    }

    static func update(_ environment: AppEnvironment) {
        guard let logbook = environment.logbook else { return }
        let fresh: WidgetSnapshot = snapshot(logbook, selected: environment.settings.selectedVehicleUID)
        // Sans groupe d'apps disponible (signature non configurée), l'app fonctionne sans widget.
        guard let url = WidgetSnapshot.fileURL() else { return }
        let previous: WidgetSnapshot? = WidgetSnapshot.load(from: url)
        guard previous?.vehicles != fresh.vehicles || previous?.defaultVehicleID != fresh.defaultVehicleID else { return }
        fresh.save(to: url)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.widgetKind)
    }
}
