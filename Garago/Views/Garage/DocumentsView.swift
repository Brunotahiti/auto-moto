import CarnetCore
import SwiftData
import SwiftUI

/// Coffre documentaire d'un véhicule : assurance, immatriculation, contrôle technique…
struct DocumentsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Query private var documents: [VehicleDocument]
    let vehicle: Vehicle
    let canEdit: Bool
    @State private var editing: VehicleDocument?
    @State private var adding: DocumentSection?

    var body: some View {
        let own: [VehicleDocument] = documents.filter { $0.vehicleUID == vehicle.uid }
        List {
            if own.isEmpty {
                EmptyState(
                    symbol: "lock.doc.fill", illustration: Illustration.documents, title: String(localized: "Coffre vide"),
                    message: String(localized: "Rangez ici l’assurance, la carte grise, le contrôle technique, la facture d’achat… Ils restent lisibles sans connexion."),
                    actionTitle: canEdit ? String(localized: "Ajouter un document") : nil,
                    action: { adding = .insurance })
                    .listRowBackground(Color.clear)
            }
            ForEach(DocumentSection.allCases, id: \.self) { section in
                let items: [VehicleDocument] = own.filter { $0.section == section }.sorted { $0.createdAt > $1.createdAt }
                if !items.isEmpty {
                    Section(section.label) {
                        ForEach(items, id: \.uid) { document in
                            Button { editing = document } label: { DocumentRow(document: document) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            if !own.isEmpty {
                Section {} footer: {
                    Text("Les documents sont inclus dans vos sauvegardes. Ils ne sont jamais ajoutés au dossier de revente sans votre choix.")
                }
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Coffre documentaire"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(DocumentSection.allCases, id: \.self) { section in
                            Button { adding = section } label: { Label(section.label, systemImage: section.symbol) }
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(String(localized: "Ajouter un document"))
                }
            }
        }
        .sheet(item: $editing) { DocumentEditor(vehicle: vehicle, document: $0, section: $0.section, canEdit: canEdit) }
        .sheet(item: $adding) { DocumentEditor(vehicle: vehicle, document: nil, section: $0, canEdit: canEdit) }
    }
}

extension DocumentSection: Identifiable {
    public var id: String { rawValue }
}

struct DocumentRow: View {
    let document: VehicleDocument

    var body: some View {
        let status: (state: DueState, text: String)? = document.expiry.map { expiry in
            let days: Int = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: expiry)).day ?? 0
            if days < 0 { return (.due, String(localized: "Expiré le \(Fmt.shortDay(expiry))")) }
            if days <= 30 { return (.soon, String(localized: "Expire le \(Fmt.shortDay(expiry))")) }
            return (.ok, String(localized: "Valable jusqu’au \(Fmt.shortDay(expiry))"))
        }
        HStack(spacing: Theme.Space.m) {
            CategoryIcon(symbol: document.section.symbol, tint: status?.state == .due ? Theme.danger : Theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text(document.title.isEmpty ? document.section.label : document.title)
                    .font(.body.weight(.medium)).foregroundStyle(Theme.text)
                if let status {
                    DuePill(state: status.state, text: status.text)
                } else if let date = document.date {
                    Text(Fmt.shortDay(date)).font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Ajout, lecture et modification d'un document, avec rappel d'expiration facultatif.
struct DocumentEditor: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ProStore.self) private var pro
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle
    let document: VehicleDocument?
    let canEdit: Bool

    @State private var section: DocumentSection
    @State private var title: String
    @State private var hasDate: Bool
    @State private var date: Date
    @State private var hasExpiry: Bool
    @State private var expiry: Date
    @State private var remind: Bool
    @State private var notes: String
    @State private var attachments = AttachmentDraft()
    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var isReading = false
    @State private var readMessage: String?
    @State private var detected: Set<String> = []
    @State private var review: Set<String> = []
    @State private var showPaywall = false

    init(vehicle: Vehicle, document: VehicleDocument?, section: DocumentSection, canEdit: Bool) {
        self.vehicle = vehicle
        self.document = document
        self.canEdit = canEdit
        _section = State(initialValue: section)
        _title = State(initialValue: document?.title ?? "")
        _hasDate = State(initialValue: document?.date != nil)
        _date = State(initialValue: document?.date ?? Date())
        _hasExpiry = State(initialValue: document?.expiry != nil)
        _expiry = State(initialValue: document?.expiry ?? Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date())
        _remind = State(initialValue: false)
        _notes = State(initialValue: document?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(String(localized: "Rubrique"), selection: $section) {
                        ForEach(DocumentSection.allCases, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    TextField(String(localized: "Titre (facultatif)"), text: $title)
                }
                Section {
                    AttachmentStrip(draft: attachments, canEdit: canEdit)
                    if canEdit, !attachments.items.isEmpty {
                        Button {
                            if pro.isPro { readDocument() } else { showPaywall = true }
                        } label: {
                            HStack {
                                Label(String(localized: "Lire les dates du document"), systemImage: "text.viewfinder")
                                Spacer()
                                if isReading { ProgressView() } else if !pro.isPro { ProTag() }
                            }
                        }
                        .disabled(isReading)
                        if let readMessage {
                            Text(readMessage).font(.footnote).foregroundStyle(Theme.textSecondary)
                        }
                    }
                } header: {
                    Text("Pièce jointe")
                }
                Section {
                    Toggle(String(localized: "Date du document"), isOn: $hasDate)
                    if hasDate {
                        DatePicker(String(localized: "Date"), selection: $date, displayedComponents: .date)
                        if detected.contains("date") { ReviewMark(needsReview: review.contains("date")) }
                    }
                    Toggle(String(localized: "Date d’expiration"), isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker(String(localized: "Expire le"), selection: $expiry, displayedComponents: .date)
                        if detected.contains("expiry") { ReviewMark(needsReview: review.contains("expiry")) }
                        Toggle(String(localized: "Me le rappeler"), isOn: $remind)
                    }
                } header: {
                    Text("Dates")
                } footer: {
                    Text(hasExpiry && remind ? "Un rappel daté est créé pour ce document : il apparaît dans l’onglet Entretien." : "")
                }
                Section(String(localized: "Notes")) {
                    TextField(String(localized: "Notes"), text: $notes, axis: .vertical).lineLimit(1...5)
                }
                if document != nil, canEdit {
                    Section { Button(String(localized: "Supprimer ce document"), role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(document == nil ? String(localized: "Nouveau document") : String(localized: "Document"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(canEdit ? String(localized: "Annuler") : String(localized: "Fermer")) {
                        attachments.discard(files: environment.files)
                        dismiss()
                    }
                }
                if canEdit {
                    ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Enregistrer")) { save() } }
                }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $showPaywall) { PaywallView(feature: .scan) }
            .confirmationDialog(String(localized: "Supprimer ce document ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(String(localized: "Supprimer"), role: .destructive) {
                    if let document { environment.logbook?.delete(document) }
                    environment.dataDidChange()
                    dismiss()
                }
                Button(String(localized: "Annuler"), role: .cancel) {}
            } message: {
                Text("Sa pièce jointe et son rappel seront supprimés aussi.")
            }
        }
    }

    private func load() {
        guard !loaded, let document, let logbook = environment.logbook else { return }
        loaded = true
        attachments = AttachmentDraft(existing: logbook.attachments(owner: .document, ownerUID: document.uid))
        remind = logbook.fetch(Reminder.self).contains { $0.documentUID == document.uid && !$0.isCompleted }
    }

    /// Lecture Pro : propose la date et l'expiration détectées, à confirmer.
    private func readDocument() {
        guard let item = attachments.items.first else { return }
        isReading = true
        readMessage = nil
        let url: URL = environment.files.url(for: item.fileName)
        Task {
            defer { isReading = false }
            do {
                let result: OCRResult = try await OCRService().read(fileURL: url, mediaType: item.mediaType)
                let dates = InvoiceParser.documentDates(result.text)
                detected = []
                review = []
                if let issued = dates.issued {
                    hasDate = true
                    date = issued
                    detected.insert("date")
                    if dates.issuedNeedsReview { review.insert("date") }
                }
                if let found = dates.expiry {
                    hasExpiry = true
                    expiry = found
                    detected.insert("expiry")
                    if dates.expiryNeedsReview { review.insert("expiry") }
                }
                readMessage = detected.isEmpty
                    ? String(localized: "Aucune date n’a été reconnue. Saisissez-les à la main.")
                    : String(localized: "Dates proposées : vérifiez-les avant d’enregistrer.")
            } catch let error as OCRError {
                readMessage = ScanFlowView.message(error)
            } catch {
                readMessage = ScanFlowView.message(.unreadable)
            }
        }
    }

    private func save() {
        guard let logbook = environment.logbook else { return }
        let target: VehicleDocument = document ?? VehicleDocument(vehicleUID: vehicle.uid, section: section, title: title.trimmed)
        if document == nil { logbook.context.insert(target) }
        target.section = section
        target.title = title.trimmed
        target.date = hasDate ? date : nil
        target.expiry = hasExpiry ? Calendar.current.startOfDay(for: expiry) : nil
        target.notes = notes.trimmed
        attachments.commit(logbook, owner: .document, ownerUID: target.uid)

        // Rappel documentaire : un seul rappel en cours par document, aligné sur l'expiration.
        let existing: [Reminder] = logbook.fetch(Reminder.self).filter { $0.documentUID == target.uid && !$0.isCompleted }
        if hasExpiry, remind, let expiry = target.expiry {
            let reminder: Reminder = existing.first ?? {
                let created = Reminder(vehicleUID: vehicle.uid, title: "")
                created.documentUID = target.uid
                logbook.context.insert(created)
                return created
            }()
            reminder.title = String(localized: "Expiration : \(target.title.isEmpty ? section.label : target.title)")
            reminder.dueDate = expiry
            for extra in existing.dropFirst() { logbook.context.delete(extra) }
        } else {
            for reminder in existing { logbook.context.delete(reminder) }
        }
        let asksPermission: Bool = hasExpiry && remind
        Task {
            if asksPermission, await environment.scheduler.client.permission() == .notDetermined {
                _ = await environment.scheduler.client.requestPermission()
                settings.hasRequestedNotifications = true
            }
            environment.dataDidChange()
        }
        toasts.show(String(localized: "Document enregistré"), symbol: "lock.doc.fill")
        dismiss()
    }
}
