import AppIntents
import CarnetCore
import SwiftUI
import WidgetKit

/// Véhicule proposé dans la configuration du widget.
struct VehicleEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Véhicule"
    static let defaultQuery = VehicleQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct VehicleQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [VehicleEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [VehicleEntity] {
        (WidgetSnapshot.load()?.vehicles ?? []).map { VehicleEntity(id: $0.id.uuidString, name: $0.name) }
    }
}

struct SelectVehicleIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Véhicule"
    static let description = IntentDescription("Choisissez le véhicule affiché par le widget.")

    @Parameter(title: "Véhicule")
    var vehicle: VehicleEntity?
}

struct NextDueEntry: TimelineEntry {
    let date: Date
    let vehicle: WidgetSnapshot.Vehicle?
    /// Vrai si l'app n'a encore jamais transmis de données.
    let isEmpty: Bool
}

struct NextDueProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NextDueEntry {
        NextDueEntry(date: Date(), vehicle: Self.sample, isEmpty: false)
    }

    func snapshot(for configuration: SelectVehicleIntent, in context: Context) async -> NextDueEntry {
        context.isPreview ? placeholder(in: context) : entry(for: configuration, at: Date())
    }

    func timeline(for configuration: SelectVehicleIntent, in context: Context) async -> Timeline<NextDueEntry> {
        // Une entrée par jour pendant une semaine : le nombre de jours restants reste juste.
        let calendar: Calendar = .current
        let start: Date = Date()
        var entries: [NextDueEntry] = [entry(for: configuration, at: start)]
        for offset in 1...7 {
            if let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: start)) {
                entries.append(entry(for: configuration, at: day))
            }
        }
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func entry(for configuration: SelectVehicleIntent, at date: Date) -> NextDueEntry {
        guard let snapshot = WidgetSnapshot.load() else { return NextDueEntry(date: date, vehicle: nil, isEmpty: true) }
        let chosen: UUID? = configuration.vehicle.flatMap { UUID(uuidString: $0.id) }
        return NextDueEntry(date: date, vehicle: snapshot.vehicle(chosen), isEmpty: snapshot.vehicles.isEmpty)
    }

    static var sample: WidgetSnapshot.Vehicle {
        WidgetSnapshot.Vehicle(
            id: UUID(), name: String(localized: "Mon véhicule"), kind: "car", lastReading: "52 480 km",
            lastReadingDate: Date(), hasMeter: true,
            nextDue: .init(title: String(localized: "Contrôle technique"), date: Calendar.current.date(byAdding: .day, value: 18, to: Date()), threshold: nil, state: 1))
    }
}

enum WidgetTheme {
    static let accent = Color(red: 0x09 / 255, green: 0x6A / 255, blue: 0x70 / 255)
    static let accentOnDark = Color(red: 0x58 / 255, green: 0xC6 / 255, blue: 0xCE / 255)

    static func color(_ state: DueState, scheme: ColorScheme) -> Color {
        switch state {
        case .ok: return scheme == .dark ? Color(red: 0x5A / 255, green: 0xD0 / 255, blue: 0x8A / 255) : Color(red: 0x1B / 255, green: 0x7F / 255, blue: 0x45 / 255)
        case .soon: return scheme == .dark ? Color(red: 0xF2 / 255, green: 0xB5 / 255, blue: 0x44 / 255) : Color(red: 0x8F / 255, green: 0x54 / 255, blue: 0x00 / 255)
        case .due: return scheme == .dark ? Color(red: 0xFF / 255, green: 0x8A / 255, blue: 0x80 / 255) : Color(red: 0xB3 / 255, green: 0x26 / 255, blue: 0x1E / 255)
        }
    }

    static func symbol(_ state: DueState) -> String {
        switch state {
        case .ok: return "checkmark.circle.fill"
        case .soon: return "clock.fill"
        case .due: return "exclamationmark.circle.fill"
        }
    }

    static func symbol(kind: String) -> String {
        switch kind {
        case "motorcycle": return "bicycle"
        case "scooter": return "scooter"
        case "boat": return "sailboat.fill"
        case "trailer": return "shippingbox.fill"
        case "van", "truck", "motorhome": return "bus.fill"
        default: return "car.fill"
        }
    }
}

struct NextDueView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: NextDueEntry

    var body: some View {
        Group {
            if let vehicle = entry.vehicle {
                switch family {
                case .accessoryRectangular: accessory(vehicle)
                case .systemMedium: medium(vehicle)
                default: small(vehicle)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "car.fill").font(.title2).foregroundStyle(scheme == .dark ? WidgetTheme.accentOnDark : WidgetTheme.accent)
                    Text(entry.isEmpty ? "Ajoutez un véhicule dans l’app" : "Ouvrez l’app pour actualiser")
                        .font(.footnote.weight(.medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .widgetURL(entry.vehicle.flatMap { URL(string: "garago://vehicule/\($0.id.uuidString)") })
    }

    private func dueText(_ due: WidgetSnapshot.Due) -> String {
        if let days = due.remainingDays(now: entry.date) {
            if days < 0 { return String(localized: "Dépassée depuis \(-days) j") }
            if days == 0 { return String(localized: "Aujourd’hui") }
            if days <= 60 { return String(localized: "Dans \(days) j") }
            if let date = due.date { return date.formatted(.dateTime.day().month(.abbreviated).year()) }
        }
        if let threshold = due.threshold {
            return due.currentState(now: entry.date) == .due ? String(localized: "Seuil dépassé : \(threshold)") : String(localized: "À \(threshold)")
        }
        return ""
    }

    private func header(_ vehicle: WidgetSnapshot.Vehicle) -> some View {
        HStack(spacing: 6) {
            Image(systemName: WidgetTheme.symbol(kind: vehicle.kind)).font(.caption.weight(.semibold))
            Text(vehicle.name).font(.caption.weight(.semibold)).lineLimit(1)
        }
        .foregroundStyle(scheme == .dark ? WidgetTheme.accentOnDark : WidgetTheme.accent)
    }

    @ViewBuilder
    private func dueBlock(_ vehicle: WidgetSnapshot.Vehicle) -> some View {
        if let due = vehicle.nextDue {
            let state: DueState = due.currentState(now: entry.date)
            VStack(alignment: .leading, spacing: 3) {
                Text(due.title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                Label(dueText(due), systemImage: WidgetTheme.symbol(state))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(WidgetTheme.color(state, scheme: scheme))
                    .lineLimit(2)
            }
        } else {
            Text("Aucun rappel").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func readingBlock(_ vehicle: WidgetSnapshot.Vehicle) -> some View {
        if !vehicle.hasMeter {
            Text("Sans compteur").font(.caption).foregroundStyle(.secondary)
        } else if let reading = vehicle.lastReading, let date = vehicle.lastReadingDate {
            VStack(alignment: .leading, spacing: 1) {
                Text(reading).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text("Relevé du \(date.formatted(.dateTime.day().month(.abbreviated)))").font(.caption2).foregroundStyle(.secondary)
            }
        } else {
            Text("Aucun relevé").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func small(_ vehicle: WidgetSnapshot.Vehicle) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header(vehicle)
            dueBlock(vehicle)
            Spacer(minLength: 0)
            readingBlock(vehicle)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium(_ vehicle: WidgetSnapshot.Vehicle) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                header(vehicle)
                Text("Prochaine échéance").font(.caption2).foregroundStyle(.secondary).textCase(.uppercase)
                dueBlock(vehicle)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                Text("Dernier relevé").font(.caption2).foregroundStyle(.secondary).textCase(.uppercase)
                readingBlock(vehicle)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: 130, alignment: .leading)
            .padding(.top, 20)
        }
    }

    private func accessory(_ vehicle: WidgetSnapshot.Vehicle) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(vehicle.name).font(.caption.weight(.semibold)).lineLimit(1)
            if let due = vehicle.nextDue {
                Text(due.title).font(.caption).lineLimit(1)
                Label(dueText(due), systemImage: WidgetTheme.symbol(due.currentState(now: entry.date))).font(.caption2).lineLimit(1)
            } else {
                Text("Aucun rappel").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NextDueWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetSnapshot.widgetKind, intent: SelectVehicleIntent.self, provider: NextDueProvider()) { entry in
            NextDueView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
        }
        .configurationDisplayName("Prochaine échéance")
        .description("La prochaine échéance et le dernier relevé du véhicule choisi.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

@main
struct GaragoWidgets: WidgetBundle {
    var body: some Widget {
        NextDueWidget()
    }
}
