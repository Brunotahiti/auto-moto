import CarnetCore
import SwiftData
import SwiftUI

/// Dépense indépendante d'un entretien : assurance, parking, péage…
struct ExpenseEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle
    let expense: Expense?

    @State private var category: ExpenseCategory
    @State private var label: String
    @State private var date: Date
    @State private var amount: String
    @State private var currency: String
    @State private var notes: String
    @State private var attachments = AttachmentDraft()
    @State private var loaded = false
    @State private var confirmDelete = false

    init(vehicle: Vehicle, expense: Expense?) {
        self.vehicle = vehicle
        self.expense = expense
        _category = State(initialValue: expense?.category ?? .insurance)
        _label = State(initialValue: expense?.label ?? "")
        _date = State(initialValue: expense?.date ?? Date())
        let code: String = expense?.currency ?? ""
        _currency = State(initialValue: code)
        _amount = State(initialValue: expense?.amountMinor.map { AmountInput.text(minor: $0, currency: code) } ?? "")
        _notes = State(initialValue: expense?.notes ?? "")
    }

    private var effectiveCurrency: String { currency.isEmpty ? settings.defaultCurrency : currency }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(String(localized: "Poste"), selection: $category) {
                        ForEach(ExpenseCategory.allCases, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    TextField(String(localized: "Libellé (facultatif)"), text: $label)
                    DatePicker(String(localized: "Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                }
                Section {
                    AmountField(title: String(localized: "Montant"), text: $amount, currency: Binding(get: { effectiveCurrency }, set: { currency = $0 }))
                } footer: {
                    Text("Laissez vide si vous ne connaissez pas le montant : ce n’est pas la même chose que zéro.")
                }
                Section(String(localized: "Justificatifs")) { AttachmentStrip(draft: attachments) }
                Section(String(localized: "Notes")) {
                    TextField(String(localized: "Notes"), text: $notes, axis: .vertical).lineLimit(1...5)
                }
                if expense != nil {
                    Section { Button(String(localized: "Supprimer cette dépense"), role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(expense == nil ? String(localized: "Nouvelle dépense") : String(localized: "Modifier la dépense"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler")) {
                        attachments.discard(files: environment.files)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Enregistrer")) { save() } }
            }
            .onAppear {
                guard !loaded, let expense, let logbook = environment.logbook else { return }
                loaded = true
                attachments = AttachmentDraft(existing: logbook.attachments(owner: .expense, ownerUID: expense.uid))
            }
            .confirmationDialog(String(localized: "Supprimer cette dépense ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(String(localized: "Supprimer"), role: .destructive) {
                    if let expense { environment.logbook?.delete(expense) }
                    environment.dataDidChange()
                    dismiss()
                }
                Button(String(localized: "Annuler"), role: .cancel) {}
            }
        }
    }

    private func save() {
        guard let logbook = environment.logbook else { return }
        let target: Expense = expense ?? Expense(vehicleUID: vehicle.uid, date: date, category: category, currency: effectiveCurrency)
        if expense == nil { logbook.context.insert(target) }
        target.category = category
        target.label = label.trimmed
        target.date = date
        target.currency = effectiveCurrency
        target.amountMinor = AmountInput.minor(from: amount, currency: effectiveCurrency)
        target.notes = notes.trimmed
        attachments.commit(logbook, owner: .expense, ownerUID: target.uid)
        environment.dataDidChange()
        toasts.show(String(localized: "Dépense enregistrée"))
        dismiss()
    }
}

/// Plein de carburant : volume, prix, plein complet ou partiel, relevé facultatif.
struct FuelEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle
    let fuel: Fuel?

    @State private var date: Date
    @State private var liters: String
    @State private var initialVolume = ""
    @State private var isFull: Bool
    @State private var amount: String
    @State private var currency: String
    @State private var station: String
    @State private var notes: String
    @State private var kmText = ""
    @State private var hoursText = ""
    @State private var attachments = AttachmentDraft()
    @State private var loaded = false
    @State private var confirmation: DropConfirmation?
    @State private var confirmDelete = false

    init(vehicle: Vehicle, fuel: Fuel?) {
        self.vehicle = vehicle
        self.fuel = fuel
        _date = State(initialValue: fuel?.date ?? Date())
        // Rempli à l'ouverture, dans l'unité du réglage (litres ou gallons).
        _liters = State(initialValue: "")
        _isFull = State(initialValue: fuel?.isFull ?? true)
        let code: String = fuel?.currency ?? ""
        _currency = State(initialValue: code)
        _amount = State(initialValue: fuel?.amountMinor.map { AmountInput.text(minor: $0, currency: code) } ?? "")
        _station = State(initialValue: fuel?.station ?? "")
        _notes = State(initialValue: fuel?.notes ?? "")
    }

    private var effectiveCurrency: String { currency.isEmpty ? settings.defaultCurrency : currency }
    /// Volume saisi (litres ou gallons selon le réglage), converti en litres pour l'enregistrement.
    /// Un volume laissé tel quel garde sa valeur enregistrée : l'afficher en gallons ne doit pas l'arrondir.
    private var parsedLiters: Double? {
        if let fuel, liters == initialVolume { return fuel.liters }
        return NumberInput.double(liters).map(settings.fuelUnits.volumeToLiters)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(String(localized: "Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                    HStack {
                        TextField(String(localized: "Volume"), text: $liters).keyboardType(.decimalPad).numeric()
                        Text(Fmt.volumeLabel(settings.fuelUnits)).foregroundStyle(Theme.textSecondary)
                    }
                    Toggle(String(localized: "Plein complet"), isOn: $isFull)
                } footer: {
                    Text("La consommation se calcule entre deux pleins complets. Un plein partiel est compté dans le calcul, mais ne sert pas de borne.")
                }
                Section(String(localized: "Prix payé")) {
                    AmountField(title: String(localized: "Montant"), text: $amount, currency: Binding(get: { effectiveCurrency }, set: { currency = $0 }))
                }
                if vehicle.meterConfig != .none {
                    Section {
                        if vehicle.meterConfig.tracksDistance {
                            MeterField(kind: .distance, unit: vehicle.distanceUnit, text: $kmText,
                                       current: environment.logbook?.current(.distance, vehicleUID: vehicle.uid)?.value)
                        }
                        if vehicle.meterConfig.tracksHours {
                            MeterField(kind: .hours, unit: vehicle.distanceUnit, text: $hoursText,
                                       current: environment.logbook?.current(.hours, vehicleUID: vehicle.uid)?.value)
                        }
                    } header: {
                        Text("Compteur (facultatif)")
                    } footer: {
                        Text("Sans relevé, ce plein ne peut pas servir de borne au calcul de consommation.")
                    }
                }
                Section(String(localized: "Détails")) {
                    TextField(String(localized: "Station (facultatif)"), text: $station)
                    TextField(String(localized: "Notes"), text: $notes, axis: .vertical).lineLimit(1...4)
                }
                Section(String(localized: "Justificatifs")) { AttachmentStrip(draft: attachments) }
                if fuel != nil {
                    Section { Button(String(localized: "Supprimer ce plein"), role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(fuel == nil ? String(localized: "Nouveau plein") : String(localized: "Modifier le plein"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler")) {
                        attachments.discard(files: environment.files)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer")) { attemptSave() }.disabled(parsedLiters == nil)
                }
            }
            .onAppear(perform: load)
            .dropConfirmation($confirmation)
            .confirmationDialog(String(localized: "Supprimer ce plein ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(String(localized: "Supprimer"), role: .destructive) {
                    if let fuel { environment.logbook?.delete(fuel) }
                    environment.dataDidChange()
                    dismiss()
                }
                Button(String(localized: "Annuler"), role: .cancel) {}
            }
        }
    }

    private func load() {
        guard !loaded, let fuel, let logbook = environment.logbook else { return }
        loaded = true
        let units: FuelUnits = settings.fuelUnits
        initialVolume = NumberInput.text(units.volumeFromLiters(fuel.liters), decimals: units.showsGallons ? 3 : 2)
        liters = initialVolume
        kmText = MeterField.text(logbook.linkedReading(sourceUID: fuel.uid, kind: .distance)?.value, kind: .distance, unit: vehicle.distanceUnit)
        hoursText = MeterField.text(logbook.linkedReading(sourceUID: fuel.uid, kind: .hours)?.value, kind: .hours, unit: vehicle.distanceUnit)
        attachments = AttachmentDraft(existing: logbook.attachments(owner: .fuel, ownerUID: fuel.uid))
    }

    private var meters: [(kind: MeterKind, value: Double)] {
        var values: [(MeterKind, Double)] = []
        if vehicle.meterConfig.tracksDistance, let km = MeterField.value(kmText, kind: .distance, unit: vehicle.distanceUnit) { values.append((.distance, km)) }
        if vehicle.meterConfig.tracksHours, let hours = MeterField.value(hoursText, kind: .hours, unit: vehicle.distanceUnit) { values.append((.hours, hours)) }
        return values
    }

    private func attemptSave() {
        guard let logbook = environment.logbook else { return }
        for meter in meters {
            let existing: UUID? = fuel.flatMap { logbook.linkedReading(sourceUID: $0.uid, kind: meter.kind)?.uid }
            let consistency = logbook.consistency(vehicleUID: vehicle.uid, kind: meter.kind, date: date, value: meter.value, replacing: existing)
            if let message = ReadingText.dropMessage(consistency, kind: meter.kind, unit: vehicle.distanceUnit) {
                confirmation = DropConfirmation(message: message) { save(confirmedDrop: true) }
                return
            }
        }
        save(confirmedDrop: false)
    }

    private func save(confirmedDrop: Bool) {
        guard let logbook = environment.logbook, let parsedLiters else { return }
        let target: Fuel = fuel ?? Fuel(vehicleUID: vehicle.uid, date: date, liters: parsedLiters, isFull: isFull, currency: effectiveCurrency)
        if fuel == nil { logbook.context.insert(target) }
        target.date = date
        target.liters = parsedLiters
        target.isFull = isFull
        target.currency = effectiveCurrency
        target.amountMinor = AmountInput.minor(from: amount, currency: effectiveCurrency)
        target.station = station.trimmed
        target.notes = notes.trimmed
        let values: [MeterKind: Double] = Dictionary(meters.map { ($0.kind, $0.value) }, uniquingKeysWith: { first, _ in first })
        for kind in MeterKind.allCases {
            logbook.setLinkedReading(vehicleUID: vehicle.uid, source: .fuel, sourceUID: target.uid, date: date, kind: kind, value: values[kind], confirmedDrop: confirmedDrop)
        }
        attachments.commit(logbook, owner: .fuel, ownerUID: target.uid)
        environment.dataDidChange()
        toasts.show(String(localized: "Plein enregistré"), symbol: "fuelpump.fill")
        dismiss()
    }
}

/// Recharge électrique : énergie, montant (zéro accepté), lieu, distance facultative.
struct ChargeEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle
    let charge: Charge?

    @State private var date: Date
    @State private var energy: String
    @State private var amount: String
    @State private var currency: String
    @State private var place: String
    @State private var notes: String
    @State private var kmText = ""
    @State private var loaded = false
    @State private var confirmation: DropConfirmation?
    @State private var confirmDelete = false

    init(vehicle: Vehicle, charge: Charge?) {
        self.vehicle = vehicle
        self.charge = charge
        _date = State(initialValue: charge?.date ?? Date())
        _energy = State(initialValue: NumberInput.text(charge?.kWh, decimals: 2))
        let code: String = charge?.currency ?? ""
        _currency = State(initialValue: code)
        _amount = State(initialValue: charge?.amountMinor.map { AmountInput.text(minor: $0, currency: code) } ?? "")
        _place = State(initialValue: charge?.place ?? "")
        _notes = State(initialValue: charge?.notes ?? "")
    }

    private var effectiveCurrency: String { currency.isEmpty ? settings.defaultCurrency : currency }
    private var parsedEnergy: Double? { NumberInput.double(energy) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(String(localized: "Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                    HStack {
                        TextField(String(localized: "Énergie rechargée"), text: $energy).keyboardType(.decimalPad).numeric()
                        Text("kWh").foregroundStyle(Theme.textSecondary)
                    }
                }
                Section {
                    AmountField(title: String(localized: "Montant"), text: $amount, currency: Binding(get: { effectiveCurrency }, set: { currency = $0 }))
                } header: {
                    Text("Prix payé")
                } footer: {
                    Text("Saisissez 0 pour une recharge gratuite. Laissez vide si vous ne connaissez pas le montant.")
                }
                if vehicle.meterConfig.tracksDistance {
                    Section(String(localized: "Compteur (facultatif)")) {
                        MeterField(kind: .distance, unit: vehicle.distanceUnit, text: $kmText,
                                   current: environment.logbook?.current(.distance, vehicleUID: vehicle.uid)?.value)
                    }
                }
                Section(String(localized: "Détails")) {
                    TextField(String(localized: "Lieu (facultatif)"), text: $place)
                    TextField(String(localized: "Notes"), text: $notes, axis: .vertical).lineLimit(1...4)
                }
                if charge != nil {
                    Section { Button(String(localized: "Supprimer cette recharge"), role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(charge == nil ? String(localized: "Nouvelle recharge") : String(localized: "Modifier la recharge"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer")) { attemptSave() }.disabled(parsedEnergy == nil)
                }
            }
            .onAppear {
                guard !loaded, let charge, let logbook = environment.logbook else { return }
                loaded = true
                kmText = MeterField.text(logbook.linkedReading(sourceUID: charge.uid, kind: .distance)?.value, kind: .distance, unit: vehicle.distanceUnit)
            }
            .dropConfirmation($confirmation)
            .confirmationDialog(String(localized: "Supprimer cette recharge ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(String(localized: "Supprimer"), role: .destructive) {
                    if let charge { environment.logbook?.delete(charge) }
                    environment.dataDidChange()
                    dismiss()
                }
                Button(String(localized: "Annuler"), role: .cancel) {}
            }
        }
    }

    private var km: Double? {
        vehicle.meterConfig.tracksDistance ? MeterField.value(kmText, kind: .distance, unit: vehicle.distanceUnit) : nil
    }

    private func attemptSave() {
        guard let logbook = environment.logbook else { return }
        if let km {
            let existing: UUID? = charge.flatMap { logbook.linkedReading(sourceUID: $0.uid, kind: .distance)?.uid }
            let consistency = logbook.consistency(vehicleUID: vehicle.uid, kind: .distance, date: date, value: km, replacing: existing)
            if let message = ReadingText.dropMessage(consistency, kind: .distance, unit: vehicle.distanceUnit) {
                confirmation = DropConfirmation(message: message) { save(confirmedDrop: true) }
                return
            }
        }
        save(confirmedDrop: false)
    }

    private func save(confirmedDrop: Bool) {
        guard let logbook = environment.logbook, let parsedEnergy else { return }
        let target: Charge = charge ?? Charge(vehicleUID: vehicle.uid, date: date, kWh: parsedEnergy, currency: effectiveCurrency)
        if charge == nil { logbook.context.insert(target) }
        target.date = date
        target.kWh = parsedEnergy
        target.currency = effectiveCurrency
        target.amountMinor = AmountInput.minor(from: amount, currency: effectiveCurrency)
        target.place = place.trimmed
        target.notes = notes.trimmed
        logbook.setLinkedReading(vehicleUID: vehicle.uid, source: .charge, sourceUID: target.uid, date: date, kind: .distance, value: km, confirmedDrop: confirmedDrop)
        environment.dataDidChange()
        toasts.show(String(localized: "Recharge enregistrée"), symbol: "bolt.fill")
        dismiss()
    }
}
