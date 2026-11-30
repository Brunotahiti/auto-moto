import CarnetCore
import SwiftData
import SwiftUI

/// Feuille d'ajout ou de modification d'un rappel.
struct ReminderEditor: View {
    @Environment(\.dismiss) private var dismiss
    let vehicle: Vehicle
    let reminder: Reminder?

    var body: some View {
        NavigationStack {
            ReminderForm(vehicle: vehicle, reminder: reminder, onDone: { dismiss() })
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { dismiss() } }
                }
        }
    }
}

/// Formulaire de rappel : par date, par distance, par heures, ou une combinaison.
/// Le rappel devient dû à la première échéance atteinte.
struct ReminderForm: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ToastCenter.self) private var toasts

    let vehicle: Vehicle
    let reminder: Reminder?
    var onDone: () -> Void

    @State private var title: String
    @State private var category: ServiceCategory?
    @State private var hasDate: Bool
    @State private var date: Date
    @State private var hasDistance: Bool
    @State private var distance: String
    @State private var hasHours: Bool
    @State private var hours: String
    @State private var intervalMonths: String
    @State private var intervalDistance: String
    @State private var intervalHours: String
    @State private var notes: String
    @State private var permission: NotificationPermission = .notDetermined
    @State private var confirmDelete = false

    init(vehicle: Vehicle, reminder: Reminder?, suggestedCategory: ServiceCategory? = nil, suggestedTitle: String? = nil, onDone: @escaping () -> Void) {
        self.vehicle = vehicle
        self.reminder = reminder
        self.onDone = onDone
        let unit: DistanceUnit = vehicle.distanceUnit
        _title = State(initialValue: reminder?.title ?? suggestedTitle ?? "")
        _category = State(initialValue: reminder?.category ?? suggestedCategory)
        _hasDate = State(initialValue: reminder?.dueDate != nil || (reminder == nil && vehicle.meterConfig == .none))
        _date = State(initialValue: reminder?.dueDate ?? Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date())
        _hasDistance = State(initialValue: reminder?.dueDistanceKm != nil)
        _distance = State(initialValue: MeterField.text(reminder?.dueDistanceKm, kind: .distance, unit: unit))
        _hasHours = State(initialValue: reminder?.dueHours != nil)
        _hours = State(initialValue: NumberInput.text(reminder?.dueHours, decimals: 1))
        _intervalMonths = State(initialValue: reminder?.intervalMonths.map(String.init) ?? "")
        _intervalDistance = State(initialValue: MeterField.text(reminder?.intervalKm, kind: .distance, unit: unit))
        _intervalHours = State(initialValue: NumberInput.text(reminder?.intervalHours, decimals: 1))
        _notes = State(initialValue: reminder?.notes ?? "")
    }

    private var dueDistanceKm: Double? {
        hasDistance && vehicle.meterConfig.tracksDistance ? MeterField.value(distance, kind: .distance, unit: vehicle.distanceUnit) : nil
    }
    private var dueHours: Double? {
        hasHours && vehicle.meterConfig.tracksHours ? NumberInput.double(hours) : nil
    }
    private var canSave: Bool {
        !title.trimmed.isEmpty && (hasDate || dueDistanceKm != nil || dueHours != nil)
    }

    var body: some View {
        Form {
            Section {
                TextField(String(localized: "Titre du rappel"), text: $title)
                Picker(String(localized: "Catégorie"), selection: $category) {
                    Text("Aucune").tag(ServiceCategory?.none)
                    ForEach(ServiceCategory.ordered(for: vehicle.kind), id: \.self) { item in
                        Text(item.label).tag(ServiceCategory?.some(item))
                    }
                }
                .onChange(of: category) { _, newValue in
                    if title.trimmed.isEmpty, let newValue { title = newValue.label }
                }
            }

            Section {
                Toggle(String(localized: "À une date"), isOn: $hasDate)
                if hasDate {
                    DatePicker(String(localized: "Date d’échéance"), selection: $date, displayedComponents: .date)
                }
                if vehicle.meterConfig.tracksDistance {
                    Toggle(String(localized: "À un seuil de distance"), isOn: $hasDistance)
                    if hasDistance {
                        MeterField(kind: .distance, unit: vehicle.distanceUnit, text: $distance,
                                   current: environment.logbook?.current(.distance, vehicleUID: vehicle.uid)?.value)
                    }
                }
                if vehicle.meterConfig.tracksHours {
                    Toggle(String(localized: "À un seuil d’heures"), isOn: $hasHours)
                    if hasHours {
                        MeterField(kind: .hours, unit: vehicle.distanceUnit, text: $hours,
                                   current: environment.logbook?.current(.hours, vehicleUID: vehicle.uid)?.value)
                    }
                }
            } header: {
                Text("Échéance")
            } footer: {
                Text(dueFooter)
            }

            Section {
                HStack {
                    Text("Tous les")
                    TextField("0", text: $intervalMonths).keyboardType(.numberPad).numeric().multilineTextAlignment(.trailing)
                    Text("mois").foregroundStyle(Theme.textSecondary)
                }
                if vehicle.meterConfig.tracksDistance {
                    HStack {
                        Text("Tous les")
                        TextField("0", text: $intervalDistance).keyboardType(.numberPad).numeric().multilineTextAlignment(.trailing)
                        Text(Fmt.unitLabel(vehicle.distanceUnit)).foregroundStyle(Theme.textSecondary)
                    }
                }
                if vehicle.meterConfig.tracksHours {
                    HStack {
                        Text("Toutes les")
                        TextField("0", text: $intervalHours).keyboardType(.decimalPad).numeric().multilineTextAlignment(.trailing)
                        Text("h").foregroundStyle(Theme.textSecondary)
                    }
                }
            } header: {
                Text("Périodicité (facultatif)")
            } footer: {
                Text("Indiquez la périodicité de votre carnet constructeur ou de votre garagiste : l’app ne l’invente pas. Elle sert à proposer le rappel suivant quand celui-ci est fait.")
            }

            Section(String(localized: "Notes")) {
                TextField(String(localized: "Notes"), text: $notes, axis: .vertical).lineLimit(1...5)
            }

            if reminder != nil {
                Section {
                    Button(String(localized: "Supprimer ce rappel"), role: .destructive) { confirmDelete = true }
                }
            }
        }
        .navigationTitle(reminder == nil ? String(localized: "Nouveau rappel") : String(localized: "Modifier le rappel"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Enregistrer")) { save() }.disabled(!canSave)
            }
        }
        .task { permission = await environment.scheduler.client.permission() }
        .confirmationDialog(String(localized: "Supprimer ce rappel ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(String(localized: "Supprimer"), role: .destructive) { delete() }
            Button(String(localized: "Annuler"), role: .cancel) {}
        }
    }

    private var dueFooter: String {
        var parts: [String] = [String(localized: "Le rappel devient dû à la première échéance atteinte.")]
        if hasDate {
            switch permission {
            case .denied:
                parts.append(String(localized: "Les notifications sont désactivées pour cette app : le rappel reste visible ici. Vous pouvez les activer dans Réglages > Notifications."))
            case .granted:
                parts.append(String(localized: "Une notification est prévue 7 jours avant et le jour même, à 9 h."))
            case .notDetermined:
                parts.append(String(localized: "À l’enregistrement, l’app demandera l’autorisation d’envoyer une notification pour cette date."))
            }
        }
        if hasDistance || hasHours {
            parts.append(String(localized: "Les seuils de compteur dépendent des relevés que vous saisissez : ils sont vérifiés à chaque relevé et à l’ouverture de l’app, sans notification."))
        }
        return parts.joined(separator: " ")
    }

    private func save() {
        guard let logbook = environment.logbook else { return }
        let target: Reminder = reminder ?? Reminder(vehicleUID: vehicle.uid, title: title.trimmed)
        if reminder == nil { logbook.context.insert(target) }
        target.title = title.trimmed
        target.categoryRaw = category?.rawValue
        target.dueDate = hasDate ? Calendar.current.startOfDay(for: date) : nil
        target.dueDistanceKm = dueDistanceKm
        target.dueHours = dueHours
        target.intervalMonths = Int(intervalMonths.trimmed).flatMap { $0 > 0 ? $0 : nil }
        target.intervalKm = vehicle.meterConfig.tracksDistance
            ? MeterField.value(intervalDistance, kind: .distance, unit: vehicle.distanceUnit).flatMap { $0 > 0 ? $0 : nil } : nil
        target.intervalHours = vehicle.meterConfig.tracksHours ? NumberInput.double(intervalHours).flatMap { $0 > 0 ? $0 : nil } : nil
        target.notes = notes.trimmed
        let needsPermission: Bool = hasDate && permission == .notDetermined
        Task {
            // Demande d'autorisation dans son contexte : à la création du premier rappel daté.
            if needsPermission {
                _ = await environment.scheduler.client.requestPermission()
                settings.hasRequestedNotifications = true
            }
            environment.dataDidChange()
        }
        toasts.show(String(localized: "Rappel enregistré"), symbol: "bell.fill")
        onDone()
    }

    private func delete() {
        guard let reminder, let logbook = environment.logbook else { return }
        logbook.context.delete(reminder)
        environment.dataDidChange()
        onDone()
    }
}
