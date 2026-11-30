import CarnetCore
import SwiftData
import SwiftUI

/// Confirmation d'un relevé qui crée une baisse dans la chronologie.
struct DropConfirmation: Identifiable {
    let id = UUID()
    var message: String
    var proceed: () -> Void
}

enum ReadingText {
    /// Message de confirmation quand un relevé recule par rapport à la chronologie.
    static func dropMessage(_ consistency: ReadingConsistency, kind: MeterKind, unit: DistanceUnit) -> String? {
        switch consistency {
        case .consistent:
            return nil
        case .belowEarlier(let other):
            return String(localized: "Ce relevé est inférieur à celui du \(Fmt.shortDay(other.date)) (\(Fmt.meter(other.value, kind: kind, unit: unit))). Voulez-vous l’enregistrer quand même ?")
        case .aboveLater(let other):
            return String(localized: "Ce relevé est supérieur à un relevé plus récent, celui du \(Fmt.shortDay(other.date)) (\(Fmt.meter(other.value, kind: kind, unit: unit))). Voulez-vous l’enregistrer quand même ?")
        }
    }

    static func source(_ source: ReadingSource) -> String {
        switch source {
        case .manual: return String(localized: "Relevé manuel")
        case .service: return String(localized: "Saisi avec un entretien")
        case .fuel: return String(localized: "Saisi avec un plein")
        case .charge: return String(localized: "Saisi avec une recharge")
        }
    }
}

extension View {
    /// Alerte commune de confirmation d'un relevé incohérent.
    func dropConfirmation(_ item: Binding<DropConfirmation?>) -> some View {
        alert(
            String(localized: "Relevé à confirmer"),
            isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
            presenting: item.wrappedValue
        ) { confirmation in
            Button(String(localized: "Enregistrer quand même")) { confirmation.proceed() }
            Button(String(localized: "Corriger"), role: .cancel) {}
        } message: { confirmation in
            Text(confirmation.message)
        }
    }
}

/// Ajout ou modification d'un relevé manuel.
struct ReadingEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle
    let reading: Reading?

    @State private var kind: MeterKind
    @State private var date: Date
    @State private var value: String
    @State private var note: String
    @State private var confirmation: DropConfirmation?

    init(vehicle: Vehicle, reading: Reading?) {
        self.vehicle = vehicle
        self.reading = reading
        let kind: MeterKind = reading?.kind ?? vehicle.meterConfig.kinds.first ?? .distance
        _kind = State(initialValue: kind)
        _date = State(initialValue: reading?.date ?? Date())
        _value = State(initialValue: MeterField.text(reading?.value, kind: kind, unit: vehicle.distanceUnit))
        _note = State(initialValue: reading?.note ?? "")
    }

    private var parsed: Double? { MeterField.value(value, kind: kind, unit: vehicle.distanceUnit) }

    var body: some View {
        NavigationStack {
            Form {
                if vehicle.meterConfig == .both, reading == nil {
                    Picker(String(localized: "Compteur"), selection: $kind) {
                        ForEach(MeterKind.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    MeterField(
                        kind: kind, unit: vehicle.distanceUnit, text: $value,
                        current: environment.logbook?.current(kind, vehicleUID: vehicle.uid)?.value)
                    DatePicker(String(localized: "Date du relevé"), selection: $date, in: ...Date(), displayedComponents: .date)
                }
                Section(String(localized: "Note")) {
                    TextField(String(localized: "Note (facultatif)"), text: $note, axis: .vertical).lineLimit(1...4)
                }
            }
            .navigationTitle(reading == nil ? String(localized: "Nouveau relevé") : String(localized: "Modifier le relevé"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer")) { attemptSave() }.disabled(parsed == nil)
                }
            }
            .dropConfirmation($confirmation)
        }
    }

    private func attemptSave() {
        guard let logbook = environment.logbook, let parsed else { return }
        let consistency = logbook.consistency(vehicleUID: vehicle.uid, kind: kind, date: date, value: parsed, replacing: reading?.uid)
        if let message = ReadingText.dropMessage(consistency, kind: kind, unit: vehicle.distanceUnit) {
            confirmation = DropConfirmation(message: message) { save(confirmedDrop: true) }
        } else {
            save(confirmedDrop: false)
        }
    }

    private func save(confirmedDrop: Bool) {
        guard let logbook = environment.logbook, let parsed else { return }
        if let reading {
            reading.date = date
            reading.value = parsed
            reading.note = note.trimmed
            reading.confirmedDrop = confirmedDrop
        } else {
            let created = Reading(vehicleUID: vehicle.uid, kind: kind, date: date, value: parsed)
            created.note = note.trimmed
            created.confirmedDrop = confirmedDrop
            logbook.context.insert(created)
        }
        environment.dataDidChange()
        toasts.show(String(localized: "Relevé enregistré"))
        dismiss()
    }
}

/// Historique des relevés d'un véhicule.
struct ReadingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Query private var allReadings: [Reading]
    let vehicle: Vehicle
    let canEdit: Bool
    @State private var editing: Reading?
    @State private var adding = false

    private func readings(_ kind: MeterKind) -> [Reading] {
        let own: [Reading] = allReadings.filter { $0.vehicleUID == vehicle.uid && $0.kind == kind }
        let order: [UUID] = Readings.chronological(own.map(\.core)).reversed().map(\.id)
        let byID: [UUID: Reading] = Dictionary(own.map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        return order.compactMap { byID[$0] }
    }

    var body: some View {
        List {
            if allReadings.contains(where: { $0.vehicleUID == vehicle.uid }) {
                ForEach(vehicle.meterConfig.kinds, id: \.self) { kind in
                    let list: [Reading] = readings(kind)
                    if !list.isEmpty {
                        Section(kind.label) {
                            ForEach(list, id: \.uid) { reading in row(reading, isCurrent: reading.uid == list.first?.uid) }
                        }
                    }
                }
                Section {} footer: {
                    Text("La valeur courante est le relevé le plus récent par date. Un relevé saisi avec un entretien, un plein ou une recharge se modifie depuis cette fiche.")
                }
            } else {
                EmptyState(
                    symbol: "gauge.with.needle.fill", illustration: Illustration.logbook, title: String(localized: "Aucun relevé"),
                    message: String(localized: "Notez votre compteur de temps en temps : les rappels par distance ou par heures en dépendent."),
                    actionTitle: canEdit ? String(localized: "Ajouter un relevé") : nil, action: canEdit ? { adding = true } : nil)
                    .listRowBackground(Color.clear)
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Relevés"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button { adding = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel(String(localized: "Ajouter un relevé"))
                }
            }
        }
        .sheet(isPresented: $adding) { ReadingEditor(vehicle: vehicle, reading: nil) }
        .sheet(item: $editing) { ReadingEditor(vehicle: vehicle, reading: $0) }
    }

    @ViewBuilder
    private func row(_ reading: Reading, isCurrent: Bool) -> some View {
        let content = HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.meter(reading.value, kind: reading.kind, unit: vehicle.distanceUnit))
                    .font(.body.weight(.semibold)).numeric()
                Text(ReadingText.source(reading.source) + (reading.note.isEmpty ? "" : " · \(reading.note)"))
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.shortDay(reading.date)).font(.subheadline).numeric().foregroundStyle(Theme.textSecondary)
                if isCurrent {
                    Text("Valeur courante").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
        }
        .accessibilityElement(children: .combine)
        if canEdit, reading.source == .manual {
            Button { editing = reading } label: { content }
                .buttonStyle(.plain)
                .swipeActions {
                    Button(String(localized: "Supprimer"), role: .destructive) {
                        environment.logbook?.context.delete(reading)
                        environment.dataDidChange()
                    }
                }
        } else {
            content
        }
    }
}
