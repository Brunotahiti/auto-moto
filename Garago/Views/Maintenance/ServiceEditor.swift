import CarnetCore
import SwiftData
import SwiftUI

/// Valeurs proposées par la lecture d'une facture. Rien n'est enregistré sans confirmation.
struct ScanPrefill {
    enum Field: Hashable {
        case date
        case provider
        case amount
        case currency
        case meter
    }

    var date: Date?
    var provider: String?
    var amountMinor: Int?
    var currency: String?
    var meterValue: Double?
    var meterUnit: ParsedMeterUnit?
    /// Champs détectés, et parmi eux ceux à vérifier.
    var detected: Set<Field> = []
    var review: Set<Field> = []

    init(_ parsed: ParsedInvoice) {
        date = parsed.date
        provider = parsed.vendor
        amountMinor = parsed.totalMinor
        currency = parsed.currency
        meterValue = parsed.meterValue
        meterUnit = parsed.meterUnit
        if parsed.date != nil { detected.insert(.date) }
        if parsed.vendor != nil { detected.insert(.provider) }
        if parsed.totalMinor != nil { detected.insert(.amount) }
        if parsed.currency != nil { detected.insert(.currency) }
        if parsed.meterValue != nil { detected.insert(.meter) }
        if parsed.dateNeedsReview { review.insert(.date) }
        if parsed.vendorNeedsReview { review.insert(.provider) }
        if parsed.totalNeedsReview { review.insert(.amount) }
        if parsed.currencyNeedsReview { review.insert(.currency) }
        if parsed.meterNeedsReview { review.insert(.meter) }
    }
}

struct LineDraft: Identifiable, Equatable {
    var id = UUID()
    var kind: ServiceLineKind = .part
    var label = ""
    var reference = ""
    var quantity = "1"
    var amount = ""
}

/// Ajout ou modification d'un entretien.
struct ServiceEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]

    let service: ServiceRecord?
    let prefill: ScanPrefill?
    /// En-tête affiché au-dessus du formulaire (étapes du scan).
    var showsScanSteps = false

    @State private var vehicleUID: UUID
    @State private var category: ServiceCategory
    @State private var customLabel: String
    @State private var date: Date
    @State private var kmText: String
    @State private var hoursText: String
    @State private var provider: String
    @State private var summary: String
    @State private var amount: String
    @State private var currency: String
    @State private var notes: String
    @State private var lines: [LineDraft]
    @State private var attachments: AttachmentDraft
    @State private var confirmation: DropConfirmation?
    @State private var duplicate: DuplicateReason?
    @State private var saved: ServiceRecord?
    @State private var showReminder = false
    @State private var loaded = false

    init(vehicle: Vehicle, service: ServiceRecord?, prefill: ScanPrefill? = nil, files: [StoredFile] = [], showsScanSteps: Bool = false) {
        self.service = service
        self.prefill = prefill
        self.showsScanSteps = showsScanSteps
        _vehicleUID = State(initialValue: service?.vehicleUID ?? vehicle.uid)
        _category = State(initialValue: service?.category ?? ServiceCategory.suggested(for: vehicle.kind).first ?? .service)
        _customLabel = State(initialValue: service?.customLabel ?? "")
        _date = State(initialValue: service?.date ?? prefill?.date ?? Date())
        _kmText = State(initialValue: "")
        _hoursText = State(initialValue: "")
        _provider = State(initialValue: service?.provider ?? prefill?.provider ?? "")
        _summary = State(initialValue: service?.summary ?? "")
        let code: String = service?.currency ?? prefill?.currency ?? ""
        _currency = State(initialValue: code)
        let minor: Int? = service?.amountMinor ?? prefill?.amountMinor
        _amount = State(initialValue: minor.map { AmountInput.text(minor: $0, currency: code.isEmpty ? "EUR" : code) } ?? "")
        _notes = State(initialValue: service?.notes ?? "")
        _lines = State(initialValue: [])
        _attachments = State(initialValue: AttachmentDraft(pending: files))
    }

    private var vehicle: Vehicle? { vehicles.first { $0.uid == vehicleUID } }
    private var editableVehicles: [Vehicle] {
        let active: Set<UUID> = environment.activeVehicleUIDs(vehicles)
        return vehicles.filter { active.contains($0.uid) }
    }
    private var effectiveCurrency: String { currency.isEmpty ? settings.defaultCurrency : currency }

    var body: some View {
        NavigationStack {
            Group {
                if let saved, let vehicle {
                    ServiceSavedView(vehicle: vehicle, service: saved, showReminder: $showReminder) { dismiss() }
                } else {
                    form
                }
            }
            .navigationTitle(service == nil ? String(localized: "Nouvel entretien") : String(localized: "Modifier l’entretien"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if saved == nil {
                    ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { cancel() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Enregistrer")) { attemptSave() }.disabled(vehicle == nil)
                    }
                }
            }
            .dropConfirmation($confirmation)
            .alert(String(localized: "Doublon probable"), isPresented: Binding(get: { duplicate != nil }, set: { if !$0 { duplicate = nil } })) {
                Button(String(localized: "Ajouter quand même")) { write() }
                Button(String(localized: "Annuler"), role: .cancel) {}
            } message: {
                Text(duplicate == .sameContent
                    ? String(localized: "Ce justificatif est déjà joint à un autre entretien.")
                    : String(localized: "Un entretien existe déjà pour ce véhicule à la même date, avec le même montant."))
            }
            .onAppear(perform: load)
            .interactiveDismissDisabled(saved == nil)
        }
    }

    private var form: some View {
        Form {
            if showsScanSteps {
                Section {
                    ScanSteps(current: .verification)
                    Text("Vérifiez les valeurs proposées, corrigez-les si besoin, puis enregistrez.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
            if service == nil, editableVehicles.count > 1 {
                Section {
                    Picker(String(localized: "Véhicule"), selection: $vehicleUID) {
                        ForEach(editableVehicles, id: \.uid) { Text($0.name).tag($0.uid) }
                    }
                }
            }
            Section {
                Picker(String(localized: "Catégorie"), selection: $category) {
                    let ordered: [ServiceCategory] = ServiceCategory.ordered(for: vehicle?.kind ?? .car)
                    let suggested: [ServiceCategory] = ServiceCategory.suggested(for: vehicle?.kind ?? .car)
                    Section(String(localized: "Suggestions pour ce véhicule")) {
                        ForEach(suggested, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    Section(String(localized: "Toutes les catégories")) {
                        ForEach(ordered.filter { !suggested.contains($0) }, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                }
                .pickerStyle(.navigationLink)
                if category == .custom {
                    TextField(String(localized: "Libellé de l’intervention"), text: $customLabel)
                }
                DatePicker(String(localized: "Date"), selection: $date, in: ...Date(), displayedComponents: .date)
                mark(.date)
            }

            if let vehicle, vehicle.meterConfig != .none {
                Section {
                    if vehicle.meterConfig.tracksDistance {
                        MeterField(kind: .distance, unit: vehicle.distanceUnit, text: $kmText,
                                   current: environment.logbook?.current(.distance, vehicleUID: vehicle.uid)?.value)
                    }
                    if vehicle.meterConfig.tracksHours {
                        MeterField(kind: .hours, unit: vehicle.distanceUnit, text: $hoursText,
                                   current: environment.logbook?.current(.hours, vehicleUID: vehicle.uid)?.value)
                    }
                    mark(.meter)
                } header: {
                    Text("Compteur au moment de l’entretien")
                } footer: {
                    Text("Facultatif. Une facture ancienne ne remplace pas un relevé plus récent.")
                }
            }

            Section(String(localized: "Prestataire et description")) {
                TextField(String(localized: "Garage ou prestataire"), text: $provider)
                mark(.provider)
                TextField(String(localized: "Description"), text: $summary, axis: .vertical).lineLimit(1...4)
            }

            Section {
                AmountField(title: String(localized: "Total payé"), text: $amount, currency: Binding(get: { effectiveCurrency }, set: { currency = $0 }))
                mark(.amount)
                if let prefill, prefill.review.contains(.currency) || (prefill.detected.contains(.amount) && !prefill.detected.contains(.currency)) {
                    Label(String(localized: "Devise à vérifier : elle n’a pas pu être déterminée avec certitude."), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.warning)
                }
            } header: {
                Text("Montant")
            } footer: {
                Text("Laissez vide si vous ne connaissez pas le montant : ce n’est pas la même chose que zéro.")
            }

            linesSection

            Section(String(localized: "Justificatifs")) {
                AttachmentStrip(draft: attachments)
            }

            Section(String(localized: "Notes")) {
                TextField(String(localized: "Notes privées"), text: $notes, axis: .vertical).lineLimit(2...8)
            }
        }
    }

    @ViewBuilder
    private func mark(_ field: ScanPrefill.Field) -> some View {
        if let prefill, prefill.detected.contains(field) {
            ReviewMark(needsReview: prefill.review.contains(field))
        }
    }

    private var linesSection: some View {
        Section {
            ForEach($lines) { $line in
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Picker(String(localized: "Nature"), selection: $line.kind) {
                        ForEach(ServiceLineKind.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    TextField(String(localized: "Libellé"), text: $line.label)
                    TextField(String(localized: "Référence (facultatif)"), text: $line.reference)
                        .autocorrectionDisabled()
                    HStack {
                        TextField(String(localized: "Quantité"), text: $line.quantity).keyboardType(.decimalPad).numeric().frame(maxWidth: 90)
                        Divider()
                        TextField(String(localized: "Montant de la ligne"), text: $line.amount)
                            .keyboardType(Currency.minorDigits(effectiveCurrency) == 0 ? .numberPad : .decimalPad).numeric()
                        Text(effectiveCurrency).font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.vertical, 4)
            }
            .onDelete { lines.remove(atOffsets: $0) }
            Button {
                lines.append(LineDraft())
            } label: {
                Label(String(localized: "Ajouter une ligne de détail"), systemImage: "plus.circle")
            }
        } header: {
            Text("Détail (facultatif)")
        } footer: {
            if !lines.isEmpty {
                let total: Int = lines.compactMap { AmountInput.minor(from: $0.amount, currency: effectiveCurrency) }.reduce(0, +)
                Text("Total du détail : \(Fmt.money(Money(minor: total, currency: effectiveCurrency))). Seul le total payé compte dans le bilan : le détail n’est jamais ajouté en plus.")
            } else {
                Text("Pièces, consommables, main-d’œuvre : utile pour retrouver une référence.")
            }
        }
    }

    // MARK: - Chargement et enregistrement

    private func load() {
        guard !loaded, let logbook = environment.logbook else { return }
        loaded = true
        if let service {
            let unit: DistanceUnit = vehicle?.distanceUnit ?? .kilometers
            kmText = MeterField.text(logbook.linkedReading(sourceUID: service.uid, kind: .distance)?.value, kind: .distance, unit: unit)
            hoursText = MeterField.text(logbook.linkedReading(sourceUID: service.uid, kind: .hours)?.value, kind: .hours, unit: unit)
            lines = logbook.lines(serviceUID: service.uid).map { line in
                LineDraft(
                    kind: line.kind, label: line.label, reference: line.reference,
                    quantity: NumberInput.text(line.quantity, decimals: 2),
                    amount: line.amountMinor.map { AmountInput.text(minor: $0, currency: service.currency) } ?? "")
            }
            attachments = AttachmentDraft(existing: logbook.attachments(owner: .service, ownerUID: service.uid))
        } else if let prefill, let value = prefill.meterValue, let vehicle {
            switch prefill.meterUnit {
            case .hours:
                if vehicle.meterConfig.tracksHours { hoursText = NumberInput.text(value, decimals: 1) }
            case .miles:
                if vehicle.meterConfig.tracksDistance {
                    kmText = MeterField.text(DistanceUnit.miles.toKilometers(value), kind: .distance, unit: vehicle.distanceUnit)
                }
            case .kilometers, nil:
                if vehicle.meterConfig.tracksDistance { kmText = MeterField.text(value, kind: .distance, unit: vehicle.distanceUnit) }
            }
        }
    }

    private func cancel() {
        attachments.discard(files: environment.files)
        dismiss()
    }

    private var meterValues: [(kind: MeterKind, value: Double)] {
        guard let vehicle else { return [] }
        var values: [(MeterKind, Double)] = []
        if vehicle.meterConfig.tracksDistance, let km = MeterField.value(kmText, kind: .distance, unit: vehicle.distanceUnit) { values.append((.distance, km)) }
        if vehicle.meterConfig.tracksHours, let hours = MeterField.value(hoursText, kind: .hours, unit: vehicle.distanceUnit) { values.append((.hours, hours)) }
        return values
    }

    private func attemptSave() {
        guard let logbook = environment.logbook, let vehicle else { return }
        for meter in meterValues {
            let existing: UUID? = service.flatMap { logbook.linkedReading(sourceUID: $0.uid, kind: meter.kind)?.uid }
            let consistency = logbook.consistency(vehicleUID: vehicle.uid, kind: meter.kind, date: date, value: meter.value, replacing: existing)
            if let message = ReadingText.dropMessage(consistency, kind: meter.kind, unit: vehicle.distanceUnit) {
                confirmation = DropConfirmation(message: message) { checkDuplicate(confirmedDrop: true) }
                return
            }
        }
        checkDuplicate(confirmedDrop: false)
    }

    @State private var confirmedDrop = false

    private func checkDuplicate(confirmedDrop: Bool) {
        self.confirmedDrop = confirmedDrop
        guard let logbook = environment.logbook, let vehicle else { return }
        let money: Money? = AmountInput.minor(from: amount, currency: effectiveCurrency).map { Money(minor: $0, currency: effectiveCurrency) }
        let candidate = InvoiceFingerprint(vehicleID: vehicle.uid, date: date, money: money, contentHashes: attachments.hashes)
        if let reason = DuplicateDetector.check(candidate, existing: logbook.invoiceFingerprints(excluding: service?.uid)) {
            duplicate = reason
        } else {
            write()
        }
    }

    private func write() {
        guard let logbook = environment.logbook, let vehicle else { return }
        let target: ServiceRecord = service ?? ServiceRecord(vehicleUID: vehicle.uid, date: date, category: category, currency: effectiveCurrency)
        if service == nil { logbook.context.insert(target) }
        target.vehicleUID = vehicle.uid
        target.date = date
        target.category = category
        target.customLabel = category == .custom ? customLabel.trimmed : ""
        target.provider = provider.trimmed
        target.summary = summary.trimmed
        target.currency = effectiveCurrency
        target.amountMinor = AmountInput.minor(from: amount, currency: effectiveCurrency)
        target.notes = notes.trimmed

        for line in logbook.lines(serviceUID: target.uid) { logbook.context.delete(line) }
        for (index, draft) in lines.enumerated() where !draft.label.trimmed.isEmpty || !draft.reference.trimmed.isEmpty || !draft.amount.trimmed.isEmpty {
            let line = ServiceLine(serviceUID: target.uid, kind: draft.kind, label: draft.label.trimmed, position: index)
            line.reference = draft.reference.trimmed
            line.quantity = NumberInput.double(draft.quantity) ?? 1
            line.amountMinor = AmountInput.minor(from: draft.amount, currency: effectiveCurrency)
            logbook.context.insert(line)
        }

        let km: Double? = vehicle.meterConfig.tracksDistance ? MeterField.value(kmText, kind: .distance, unit: vehicle.distanceUnit) : nil
        let hours: Double? = vehicle.meterConfig.tracksHours ? MeterField.value(hoursText, kind: .hours, unit: vehicle.distanceUnit) : nil
        logbook.setLinkedReading(vehicleUID: vehicle.uid, source: .service, sourceUID: target.uid, date: date, kind: .distance, value: km, confirmedDrop: confirmedDrop)
        logbook.setLinkedReading(vehicleUID: vehicle.uid, source: .service, sourceUID: target.uid, date: date, kind: .hours, value: hours, confirmedDrop: confirmedDrop)
        attachments.commit(logbook, owner: .service, ownerUID: target.uid)
        environment.dataDidChange()
        toasts.show(String(localized: "Entretien enregistré"))
        if service == nil {
            withAnimation { saved = target }
        } else {
            dismiss()
        }
    }
}

/// Confirmation après un nouvel entretien : propose de créer le prochain rappel.
struct ServiceSavedView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let vehicle: Vehicle
    let service: ServiceRecord
    @Binding var showReminder: Bool
    var onDone: () -> Void
    @State private var appeared = false

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(Theme.success)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                .opacity(appeared ? 1 : 0)
                .accessibilityHidden(true)
            Text("Entretien enregistré").font(.title2.weight(.bold))
            Text("\(ServiceText.title(service)) · \(Fmt.day(service.date))")
                .font(.subheadline).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            Spacer()
            VStack(spacing: Theme.Space.s) {
                Button {
                    showReminder = true
                } label: {
                    Label(String(localized: "Créer le prochain rappel"), systemImage: "bell.badge.fill")
                }
                .buttonStyle(.primary)
                Button(String(localized: "Terminer"), action: onDone).buttonStyle(.secondary)
            }
        }
        .padding(Theme.Space.xl)
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.3)) { appeared = true }
        }
        .navigationDestination(isPresented: $showReminder) {
            ReminderForm(vehicle: vehicle, reminder: nil, suggestedCategory: service.category, suggestedTitle: ServiceText.title(service), onDone: onDone)
        }
    }
}
