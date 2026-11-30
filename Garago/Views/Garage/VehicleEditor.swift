import CarnetCore
import PhotosUI
import SwiftData
import SwiftUI

/// Création rapide (type et nom) ou modification complète d'un véhicule.
struct VehicleEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle?
    var onSaved: (Vehicle) -> Void

    @State private var kind: VehicleKind
    @State private var customKindLabel: String
    @State private var name: String
    @State private var brand: String
    @State private var model: String
    @State private var year: String
    @State private var energy: EnergyKind
    @State private var meterConfig: MeterConfig
    @State private var distanceUnit: DistanceUnit
    @State private var plate: String
    @State private var vin: String
    @State private var hasPurchaseDate: Bool
    @State private var purchaseDate: Date
    @State private var purchasePrice: String
    @State private var purchaseCurrency: String
    @State private var notes: String
    /// L'utilisateur a réglé lui-même le compteur ou l'énergie : on ne les remplace plus par la suggestion.
    @State private var meterTouched: Bool
    @State private var photoItem: PhotosPickerItem?
    @State private var newPhoto: StoredFile?
    @State private var removePhoto = false
    @State private var photoError: String?
    @State private var confirmDelete = false
    @State private var showDetails: Bool

    init(vehicle: Vehicle?, onSaved: @escaping (Vehicle) -> Void) {
        self.vehicle = vehicle
        self.onSaved = onSaved
        let kind: VehicleKind = vehicle?.kind ?? .car
        _kind = State(initialValue: kind)
        _customKindLabel = State(initialValue: vehicle?.customKindLabel ?? "")
        _name = State(initialValue: vehicle?.name ?? "")
        _brand = State(initialValue: vehicle?.brand ?? "")
        _model = State(initialValue: vehicle?.model ?? "")
        _year = State(initialValue: vehicle?.year.map(String.init) ?? "")
        _energy = State(initialValue: vehicle?.energy ?? kind.suggestedEnergy)
        _meterConfig = State(initialValue: vehicle?.meterConfig ?? kind.suggestedMeter)
        _distanceUnit = State(initialValue: vehicle?.distanceUnit ?? (Locale.current.measurementSystem == .metric ? .kilometers : .miles))
        _plate = State(initialValue: vehicle?.plate ?? "")
        _vin = State(initialValue: vehicle?.vin ?? "")
        _hasPurchaseDate = State(initialValue: vehicle?.purchaseDate != nil)
        _purchaseDate = State(initialValue: vehicle?.purchaseDate ?? Date())
        let currency: String = vehicle?.purchaseCurrency ?? ""
        _purchasePrice = State(initialValue: vehicle?.purchasePriceMinor.map { AmountInput.text(minor: $0, currency: currency.isEmpty ? "XPF" : currency) } ?? "")
        _purchaseCurrency = State(initialValue: currency)
        _notes = State(initialValue: vehicle?.notes ?? "")
        _meterTouched = State(initialValue: vehicle != nil)
        _showDetails = State(initialValue: vehicle != nil)
    }

    private var isNew: Bool { vehicle == nil }
    private var canSave: Bool { !name.trimmed.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(String(localized: "Type"), selection: $kind) {
                        ForEach(VehicleKind.allCases, id: \.self) { kind in
                            Label {
                                Text(kind.label)
                            } icon: {
                                Image(kind.illustration).resizable().scaledToFit().frame(width: 54, height: 36)
                            }
                            .tag(kind)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    if kind == .other {
                        TextField(String(localized: "Précisez le type (facultatif)"), text: $customKindLabel)
                    }
                    TextField(String(localized: "Nom affiché"), text: $name)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("L’essentiel")
                } footer: {
                    Text(isNew ? "Le type et le nom suffisent. Tout le reste est facultatif et modifiable plus tard." : "")
                }

                Section {
                    Picker(String(localized: "Compteur suivi"), selection: meterBinding) {
                        ForEach(MeterConfig.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    if meterConfig.tracksDistance {
                        Picker(String(localized: "Unité de distance"), selection: $distanceUnit) {
                            ForEach(DistanceUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                    }
                } header: {
                    Text("Compteur")
                } footer: {
                    Text(meterFooter)
                }

                if showDetails {
                    detailSections
                } else {
                    Section {
                        Button {
                            withAnimation { showDetails = true }
                        } label: {
                            Label(String(localized: "Ajouter des détails (facultatif)"), systemImage: "plus.circle")
                        }
                    }
                }

                if !isNew {
                    Section {
                        Button(String(localized: "Supprimer ce véhicule"), role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? String(localized: "Nouveau véhicule") : String(localized: "Modifier le véhicule"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Annuler")) { cancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Enregistrer")) { save() }.disabled(!canSave)
                }
            }
            .onChange(of: kind) { _, newKind in
                guard !meterTouched else { return }
                meterConfig = newKind.suggestedMeter
                energy = newKind.suggestedEnergy
            }
            .onChange(of: photoItem) { _, item in loadPhoto(item) }
            .confirmationDialog(
                String(localized: "Supprimer ce véhicule ?"), isPresented: $confirmDelete, titleVisibility: .visible
            ) {
                Button(String(localized: "Supprimer le véhicule et son carnet"), role: .destructive) { delete() }
                Button(String(localized: "Annuler"), role: .cancel) {}
            } message: {
                Text("Ses entretiens, relevés, dépenses, rappels, documents et pièces jointes seront supprimés définitivement. Pensez à faire une sauvegarde avant.")
            }
            .alert(String(localized: "Photo non ajoutée"), isPresented: Binding(get: { photoError != nil }, set: { if !$0 { photoError = nil } })) {
                Button(String(localized: "OK"), role: .cancel) {}
            } message: {
                Text(photoError ?? "")
            }
        }
    }

    private var meterBinding: Binding<MeterConfig> {
        Binding(get: { meterConfig }, set: { meterConfig = $0; meterTouched = true })
    }

    private var meterFooter: String {
        switch meterConfig {
        case .none: return String(localized: "Sans compteur, les rappels se font par date.")
        case .hours: return String(localized: "Suggestion pour ce type de véhicule : vous pouvez la changer. Les rappels peuvent se faire par date ou par heures.")
        case .both: return String(localized: "Les deux compteurs sont suivis séparément.")
        case .distance: return String(localized: "Changer d’unité modifie seulement l’affichage : les relevés enregistrés ne changent pas.")
        }
    }

    private var serialLabel: String {
        switch kind {
        case .boat: return String(localized: "Numéro de coque ou de série")
        case .trailer: return String(localized: "Numéro de série")
        default: return String(localized: "VIN ou numéro de série")
        }
    }

    @ViewBuilder
    private var detailSections: some View {
        Section(String(localized: "Photo")) {
            HStack(spacing: Theme.Space.m) {
                photoPreview
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                        Label(String(localized: "Choisir une photo"), systemImage: "photo.on.rectangle")
                    }
                    if hasPhoto {
                        Button(String(localized: "Retirer la photo"), role: .destructive) {
                            if let newPhoto { environment.files.delete(newPhoto.fileName) }
                            newPhoto = nil
                            removePhoto = true
                            photoItem = nil
                        }
                    }
                }
            }
        }

        Section(String(localized: "Identification")) {
            LabeledField(title: String(localized: "Marque"), text: $brand, capitalization: .words)
            LabeledField(title: String(localized: "Modèle"), text: $model, capitalization: .words)
            LabeledField(title: String(localized: "Année"), text: $year, keyboard: .numberPad)
            if kind != .trailer {
                Picker(String(localized: "Énergie"), selection: Binding(get: { energy }, set: { energy = $0; meterTouched = true })) {
                    ForEach(EnergyKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
            LabeledField(title: String(localized: "Immatriculation"), text: $plate, capitalization: .characters)
                .autocorrectionDisabled()
            LabeledField(title: serialLabel, text: $vin, capitalization: .characters)
                .autocorrectionDisabled()
        }

        Section(String(localized: "Achat")) {
            Toggle(String(localized: "Date d’achat connue"), isOn: $hasPurchaseDate)
            if hasPurchaseDate {
                DatePicker(String(localized: "Date d’achat"), selection: $purchaseDate, in: ...Date(), displayedComponents: .date)
            }
            AmountField(title: String(localized: "Prix d’achat"), text: $purchasePrice, currency: purchaseCurrencyBinding)
        }

        Section(String(localized: "Notes")) {
            TextField(String(localized: "Notes"), text: $notes, axis: .vertical).lineLimit(3...8)
        }
    }

    private var purchaseCurrencyBinding: Binding<String> {
        Binding(
            get: { purchaseCurrency.isEmpty ? settings.defaultCurrency : purchaseCurrency },
            set: { purchaseCurrency = $0 })
    }

    private var hasPhoto: Bool {
        newPhoto != nil || (!removePhoto && vehicle?.photoFile != nil)
    }

    @ViewBuilder
    private var photoPreview: some View {
        let file: String? = newPhoto?.fileName ?? (removePhoto ? nil : vehicle?.photoFile)
        Group {
            if let file, let image = environment.files.image(file) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.heroGradient
                    Image(kind.illustration).resizable().scaledToFit().padding(6)
                }
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityHidden(true)
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    throw AttachmentError.unreadable
                }
                let stored: StoredFile = try environment.files.importImage(
                    AttachmentStore.downscaled(image, maxDimension: 1_800), originalName: "photo.jpg")
                if let previous = newPhoto { environment.files.delete(previous.fileName) }
                newPhoto = stored
                removePhoto = false
            } catch {
                photoError = (error as? LocalizedError)?.errorDescription ?? AttachmentError.unreadable.errorDescription
            }
        }
    }

    private func cancel() {
        if let newPhoto { environment.files.delete(newPhoto.fileName) }
        dismiss()
    }

    private func save() {
        guard let logbook = environment.logbook else { return }
        let target: Vehicle = vehicle ?? Vehicle(name: name.trimmed, kind: kind)
        if vehicle == nil { logbook.context.insert(target) }
        target.name = name.trimmed
        target.kind = kind
        target.customKindLabel = kind == .other ? customKindLabel.trimmed : ""
        target.brand = brand.trimmed
        target.model = model.trimmed
        target.year = Int(year.trimmed).flatMap { (1900...2100).contains($0) ? $0 : nil }
        target.energy = kind == .trailer ? .none : energy
        target.meterConfig = meterConfig
        target.distanceUnit = distanceUnit
        target.plate = plate.trimmed
        target.vin = vin.trimmed
        target.purchaseDate = hasPurchaseDate ? purchaseDate : nil
        let currency: String = purchaseCurrencyBinding.wrappedValue
        target.purchasePriceMinor = AmountInput.minor(from: purchasePrice, currency: currency)
        target.purchaseCurrency = target.purchasePriceMinor == nil ? nil : currency
        target.notes = notes.trimmed
        if let newPhoto {
            if let old = target.photoFile { environment.files.delete(old) }
            target.photoFile = newPhoto.fileName
        } else if removePhoto, let old = target.photoFile {
            environment.files.delete(old)
            target.photoFile = nil
        }
        if settings.freeActiveVehicleUID == nil { settings.freeActiveVehicleUID = target.uid }
        environment.dataDidChange()
        toasts.show(isNew ? String(localized: "Véhicule ajouté") : String(localized: "Véhicule enregistré"))
        dismiss()
        onSaved(target)
    }

    private func delete() {
        guard let vehicle, let logbook = environment.logbook else { return }
        if let newPhoto { environment.files.delete(newPhoto.fileName) }
        let uid: UUID = vehicle.uid
        logbook.delete(vehicle)
        if settings.selectedVehicleUID == uid { settings.selectedVehicleUID = nil }
        if settings.freeActiveVehicleUID == uid { settings.freeActiveVehicleUID = nil }
        environment.dataDidChange()
        toasts.show(String(localized: "Véhicule supprimé"), symbol: "trash.fill")
        dismiss()
    }
}
