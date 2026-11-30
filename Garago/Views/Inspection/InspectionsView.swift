import CarnetCore
import SwiftData
import SwiftUI

/// Mode achat d'occasion : des brouillons d'inspection indépendants des véhicules du garage
/// (ils ne comptent pas dans la limite du véhicule actif gratuit).
struct InspectionsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ProStore.self) private var pro
    @Query(sort: \Inspection.createdAt, order: .reverse) private var inspections: [Inspection]
    @Query private var items: [InspectionItem]
    @State private var adding = false
    @State private var opened: Inspection?
    @State private var showCompare = false
    @State private var showPaywall = false

    var body: some View {
        List {
            if inspections.isEmpty {
                EmptyState(
                    symbol: "checklist", illustration: Illustration.checklist, title: String(localized: "Aucune inspection"),
                    message: String(localized: "Avant d’acheter un véhicule d’occasion, préparez une liste de vérification adaptée à son type et notez ce que vous observez."),
                    actionTitle: String(localized: "Nouvelle inspection"), action: { adding = true })
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(inspections, id: \.uid) { inspection in
                        NavigationLink {
                            InspectionDetailView(inspection: inspection)
                        } label: {
                            row(inspection)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { environment.logbook?.delete(inspections[index]) }
                        environment.dataDidChange()
                    }
                } footer: {
                    Text("Les inspections sont des brouillons : elles ne comptent pas dans vos véhicules.")
                }
                if inspections.count > 1 {
                    Section {
                        Button {
                            if pro.isPro { showCompare = true } else { showPaywall = true }
                        } label: {
                            HStack {
                                Label(String(localized: "Comparer les inspections"), systemImage: "arrow.left.arrow.right")
                                Spacer()
                                if !pro.isPro { ProTag() }
                            }
                        }
                    }
                }
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Achat d’occasion"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel(String(localized: "Nouvelle inspection"))
            }
        }
        .sheet(isPresented: $adding) { NewInspectionSheet { opened = $0 } }
        .sheet(isPresented: $showPaywall) { PaywallView(feature: .inspectionCompare) }
        .navigationDestination(item: $opened) { InspectionDetailView(inspection: $0) }
        .navigationDestination(isPresented: $showCompare) { InspectionCompareView() }
    }

    private func row(_ inspection: Inspection) -> some View {
        let progress = InspectionProgress.compute(items.filter { $0.inspectionUID == inspection.uid }.map(\.state))
        return HStack(spacing: Theme.Space.m) {
            CategoryIcon(symbol: inspection.kind.symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(inspection.title).font(.body.weight(.medium))
                Text(String(localized: "Points examinés : \(progress.observed) sur \(progress.applicable)"))
                    .font(.footnote).numeric().foregroundStyle(Theme.textSecondary)
                ProgressView(value: progress.fraction).tint(Theme.accent).accessibilityHidden(true)
            }
            if let price = inspection.askingPrice {
                Text(Fmt.money(price)).font(.subheadline.weight(.semibold)).numeric()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Création d'une inspection : le type choisi détermine la liste de vérification proposée.
struct NewInspectionSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    var onCreated: (Inspection) -> Void
    @State private var title = ""
    @State private var kind: VehicleKind = .car

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Nom de l’annonce ou du véhicule"), text: $title)
                    Picker(String(localized: "Type"), selection: $kind) {
                        ForEach(VehicleKind.allCases, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                } footer: {
                    Text("La liste proposée dépend du type. Vous pourrez modifier, ajouter ou retirer des points.")
                }
            }
            .navigationTitle(String(localized: "Nouvelle inspection"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Créer")) { create() }.disabled(title.trimmed.isEmpty)
                }
            }
        }
    }

    private func create() {
        guard let logbook = environment.logbook else { return }
        let inspection = Inspection(title: title.trimmed, kind: kind, currency: settings.defaultCurrency)
        logbook.context.insert(inspection)
        for (index, item) in InspectionTemplate.items(for: kind).enumerated() {
            logbook.context.insert(InspectionItem(inspectionUID: inspection.uid, section: item.section, templateKey: item.key, position: index))
        }
        environment.dataDidChange()
        dismiss()
        onCreated(inspection)
    }
}

struct InspectionDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ProStore.self) private var pro
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Query private var allItems: [InspectionItem]
    @Query private var allRepairs: [InspectionRepair]
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Bindable var inspection: Inspection

    @State private var price = ""
    @State private var meter = ""
    @State private var year = ""
    @State private var newPoint = ""
    @State private var photos = AttachmentDraft()
    @State private var loaded = false
    @State private var paywall: ProFeature?
    @State private var confirmConvert = false
    @State private var preview: ResaleDossierView.PreviewFile?
    @State private var noteItem: InspectionItem?

    private var items: [InspectionItem] {
        allItems.filter { $0.inspectionUID == inspection.uid }.sorted { $0.position < $1.position }
    }
    private var repairs: [InspectionRepair] {
        allRepairs.filter { $0.inspectionUID == inspection.uid }.sorted { $0.position < $1.position }
    }
    private var tracksHours: Bool { inspection.kind.suggestedMeter == .hours }

    var body: some View {
        let progress = InspectionProgress.compute(items.map(\.state))
        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(String(localized: "Points examinés : \(progress.observed) sur \(progress.applicable)"))
                            .font(.headline).numeric()
                        Spacer()
                        Text(progress.fraction.formatted(.percent.precision(.fractionLength(0)))).font(.headline).numeric().foregroundStyle(Theme.accent)
                    }
                    ProgressView(value: progress.fraction).tint(Theme.accent)
                    Text("Les points « Sans objet » ne sont pas comptés. Cette progression mesure votre visite, pas l’état du véhicule.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }

            Section(String(localized: "Annonce")) {
                LabeledField(title: String(localized: "Nom de l’annonce"), text: $inspection.title)
                LabeledField(title: String(localized: "Marque"), text: $inspection.brand, capitalization: .words)
                LabeledField(title: String(localized: "Modèle"), text: $inspection.model, capitalization: .words)
                LabeledField(title: String(localized: "Année"), text: $year, keyboard: .numberPad)
                LabeledContent(String(localized: "Prix demandé")) {
                    AmountField(title: String(localized: "Prix demandé"), text: $price, currency: $inspection.currency)
                        .multilineTextAlignment(.trailing)
                }
                if inspection.kind.suggestedMeter != .none {
                    LabeledContent(tracksHours ? String(localized: "Heures annoncées") : String(localized: "Distance annoncée")) {
                        HStack {
                            TextField(String(localized: "Facultatif"), text: $meter)
                                .keyboardType(.decimalPad).numeric().multilineTextAlignment(.trailing)
                            Text(tracksHours ? "h" : Fmt.unitLabel(inspection.distanceUnit)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    if !tracksHours {
                        Picker(String(localized: "Unité"), selection: Binding(get: { inspection.distanceUnit }, set: { newUnit in
                            // Le texte saisi garde sa valeur dans la nouvelle unité.
                            inspection.distanceUnit = newUnit
                        })) {
                            ForEach(DistanceUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                    }
                }
            }

            ForEach(InspectionSection.allCases, id: \.self) { section in
                let own: [InspectionItem] = items.filter { $0.section == section }
                if !own.isEmpty {
                    Section(section.label) {
                        ForEach(own, id: \.uid) { item in itemRow(item) }
                            .onDelete { offsets in
                                for index in offsets { environment.logbook?.context.delete(own[index]) }
                                environment.dataDidChange()
                            }
                    }
                }
            }

            Section(String(localized: "Ajouter un point")) {
                HStack {
                    TextField(String(localized: "Point à vérifier"), text: $newPoint)
                    Button(String(localized: "Ajouter")) { addPoint() }.disabled(newPoint.trimmed.isEmpty)
                }
            }

            Section(String(localized: "Photos")) { AttachmentStrip(draft: photos) }

            repairsSection

            Section(String(localized: "Notes")) {
                TextField(String(localized: "Vos observations"), text: $inspection.notes, axis: .vertical).lineLimit(2...8)
            }

            Section {
                proButton(String(localized: "Exporter le récapitulatif"), symbol: "square.and.arrow.up", feature: .inspectionExport) { export() }
                if inspection.convertedVehicleUID == nil {
                    proButton(String(localized: "Convertir en véhicule"), symbol: "car.fill", feature: .inspectionConvert) { confirmConvert = true }
                } else {
                    Label(String(localized: "Déjà converti en véhicule"), systemImage: "checkmark.circle.fill").foregroundStyle(Theme.success)
                }
            }
        }
        .screenBackground()
        .navigationTitle(inspection.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onDisappear(perform: persist)
        .onChange(of: photos.items) { _, _ in
            guard loaded, let logbook = environment.logbook else { return }
            photos.commit(logbook, owner: .inspection, ownerUID: inspection.uid)
            environment.dataDidChange()
        }
        .sheet(item: $paywall) { PaywallView(feature: $0) }
        .sheet(item: $preview) { PDFPreviewSheet(file: $0) }
        .sheet(item: $noteItem) { item in ItemNoteSheet(item: item) }
        .confirmationDialog(String(localized: "Convertir en véhicule ?"), isPresented: $confirmConvert, titleVisibility: .visible) {
            Button(String(localized: "Créer le véhicule")) { convert() }
            Button(String(localized: "Annuler"), role: .cancel) {}
        } message: {
            Text("Un véhicule est créé dans votre garage avec le type, la marque, le modèle, l’année, le prix et le compteur de cette inspection. L’inspection est conservée.")
        }
    }

    private func itemRow(_ item: InspectionItem) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(InspectionLabels.label(item)).font(.subheadline).foregroundStyle(Theme.text)
            Picker(InspectionLabels.label(item), selection: Binding(get: { item.state }, set: { newState in
                item.state = newState
                environment.dataDidChange()
            })) {
                ForEach(InspectionItemState.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Button {
                noteItem = item
            } label: {
                Label(item.note.isEmpty ? String(localized: "Ajouter une note") : item.note, systemImage: "note.text")
                    .font(.footnote)
                    .lineLimit(2)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
    }

    private var repairsSection: some View {
        Section {
            ForEach(repairs, id: \.uid) { repair in RepairRow(repair: repair) }
                .onDelete { offsets in
                    for index in offsets { environment.logbook?.context.delete(repairs[index]) }
                    environment.dataDidChange()
                }
            Button {
                guard let logbook = environment.logbook else { return }
                logbook.context.insert(InspectionRepair(inspectionUID: inspection.uid, label: "", currency: inspection.currency, position: (repairs.last?.position ?? -1) + 1))
                environment.dataDidChange()
            } label: {
                Label(String(localized: "Ajouter une réparation envisagée"), systemImage: "plus.circle")
            }
            let budget: MoneyTotals = InspectionBudget.totals(askingMinor: AmountInput.minor(from: price, currency: inspection.currency), currency: inspection.currency, repairs: repairs)
            if !budget.isEmpty {
                LabeledContent(String(localized: "Budget estimé par vous")) {
                    Text(Fmt.totals(budget)).font(.body.weight(.semibold)).numeric()
                }
            }
        } header: {
            Text("Réparations envisagées")
        } footer: {
            Text("Le budget additionne le prix demandé et les montants que vous saisissez, par devise. Ce n’est ni une expertise ni un avis sur la fiabilité.")
        }
    }

    private func proButton(_ title: String, symbol: String, feature: ProFeature, action: @escaping () -> Void) -> some View {
        Button {
            persist()
            if pro.isPro { action() } else { paywall = feature }
        } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                if !pro.isPro { ProTag() }
            }
        }
    }

    private func load() {
        guard !loaded, let logbook = environment.logbook else { return }
        price = inspection.askingPriceMinor.map { AmountInput.text(minor: $0, currency: inspection.currency) } ?? ""
        year = inspection.year.map(String.init) ?? ""
        meter = tracksHours ? NumberInput.text(inspection.meterHours, decimals: 1)
            : MeterField.text(inspection.meterKm, kind: .distance, unit: inspection.distanceUnit)
        photos = AttachmentDraft(existing: logbook.attachments(owner: .inspection, ownerUID: inspection.uid))
        loaded = true
    }

    private func persist() {
        guard loaded else { return }
        inspection.askingPriceMinor = AmountInput.minor(from: price, currency: inspection.currency)
        inspection.year = Int(year.trimmed).flatMap { (1900...2100).contains($0) ? $0 : nil }
        if tracksHours {
            inspection.meterHours = NumberInput.double(meter)
        } else {
            inspection.meterKm = MeterField.value(meter, kind: .distance, unit: inspection.distanceUnit)
        }
        if inspection.title.trimmed.isEmpty { inspection.title = String(localized: "Inspection") }
        environment.dataDidChange()
    }

    private func addPoint() {
        guard let logbook = environment.logbook else { return }
        logbook.context.insert(InspectionItem(
            inspectionUID: inspection.uid, section: .specific, templateKey: nil, label: newPoint.trimmed,
            position: (items.last?.position ?? -1) + 1))
        newPoint = ""
        environment.dataDidChange()
    }

    private func export() {
        guard let logbook = environment.logbook else { return }
        if let result = try? InspectionExport.render(inspection: inspection, logbook: logbook) {
            preview = ResaleDossierView.PreviewFile(url: result.url, pages: result.pages)
        }
    }

    /// Conversion confirmée : crée la fiche véhicule à partir des informations de l'inspection.
    private func convert() {
        guard let logbook = environment.logbook else { return }
        let vehicle: Vehicle = logbook.convert(inspection)
        settings.selectedVehicleUID = vehicle.uid
        environment.dataDidChange()
        toasts.show(String(localized: "Véhicule créé dans votre garage"), symbol: "car.fill")
    }
}

extension ProFeature: Identifiable {
    public var id: String { rawValue }
}

enum InspectionBudget {
    /// Prix demandé + réparations envisagées, par devise.
    @MainActor
    static func totals(askingMinor: Int?, currency: String, repairs: [InspectionRepair]) -> MoneyTotals {
        var totals = MoneyTotals()
        if let askingMinor { totals.add(Money(minor: askingMinor, currency: currency)) }
        for repair in repairs { totals.add(repair.money) }
        return totals
    }
}

struct RepairRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Bindable var repair: InspectionRepair
    @State private var amount = ""
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(String(localized: "Réparation"), text: $repair.label)
            AmountField(title: String(localized: "Montant estimé"), text: $amount, currency: $repair.currency)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            amount = repair.amountMinor.map { AmountInput.text(minor: $0, currency: repair.currency) } ?? ""
        }
        .onChange(of: amount) { _, text in
            repair.amountMinor = AmountInput.minor(from: text, currency: repair.currency)
        }
        .onChange(of: repair.currency) { _, code in
            repair.amountMinor = AmountInput.minor(from: amount, currency: code)
        }
    }
}

struct ItemNoteSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Bindable var item: InspectionItem

    var body: some View {
        NavigationStack {
            Form {
                Section(InspectionLabels.label(item)) {
                    TextField(String(localized: "Ce que vous observez"), text: $item.note, axis: .vertical).lineLimit(3...10)
                }
            }
            .navigationTitle(String(localized: "Note"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "OK")) {
                        environment.dataDidChange()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Comparaison Pro : uniquement les informations renseignées, côte à côte.
struct InspectionCompareView: View {
    @Environment(AppEnvironment.self) private var environment
    @Query(sort: \Inspection.createdAt, order: .reverse) private var inspections: [Inspection]
    @Query private var items: [InspectionItem]
    @Query private var repairs: [InspectionRepair]

    var body: some View {
        List {
            ForEach(inspections, id: \.uid) { inspection in
                let progress = InspectionProgress.compute(items.filter { $0.inspectionUID == inspection.uid }.map(\.state))
                let own: [InspectionRepair] = repairs.filter { $0.inspectionUID == inspection.uid }
                let repairTotals = MoneyTotals(own.compactMap(\.money))
                let budget: MoneyTotals = InspectionBudget.totals(askingMinor: inspection.askingPriceMinor, currency: inspection.currency, repairs: own)
                Section(inspection.title) {
                    LabeledContent(String(localized: "Type"), value: inspection.kind.shortLabel)
                    if let year = inspection.year { LabeledContent(String(localized: "Année"), value: String(year)) }
                    if let price = inspection.askingPrice { LabeledContent(String(localized: "Prix demandé"), value: Fmt.money(price)) }
                    if let km = inspection.meterKm { LabeledContent(String(localized: "Distance annoncée"), value: Fmt.distance(km: km, unit: inspection.distanceUnit)) }
                    if let hours = inspection.meterHours { LabeledContent(String(localized: "Heures annoncées"), value: Fmt.hours(hours)) }
                    if !repairTotals.isEmpty { LabeledContent(String(localized: "Réparations envisagées"), value: Fmt.totals(repairTotals)) }
                    if !budget.isEmpty { LabeledContent(String(localized: "Budget estimé par vous"), value: Fmt.totals(budget)) }
                    LabeledContent(String(localized: "Points examinés"), value: "\(progress.observed) / \(progress.applicable)")
                }
            }
            Section {} footer: {
                Text("Seules les informations que vous avez renseignées sont affichées. Aucune note ni classement n’est calculé.")
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Comparaison"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Récapitulatif PDF d'une inspection (Pro).
@MainActor
enum InspectionExport {
    static func render(inspection: Inspection, logbook: Logbook, now: Date = Date()) throws -> (url: URL, pages: Int) {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("inspection-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url: URL = directory.appendingPathComponent("\(String(localized: "Inspection")).pdf")
        let items: [InspectionItem] = logbook.items(inspectionUID: inspection.uid)
        let repairs: [InspectionRepair] = logbook.repairs(inspectionUID: inspection.uid)
        let progress = InspectionProgress.compute(items.map(\.state))
        let footer: String = String(localized: "Notes personnelles de visite, sans valeur d’expertise · Édité le \(Fmt.day(now))")
        let pages: Int = try PDFComposer.render(to: url, title: inspection.title, footerText: footer) { pdf in
            pdf.banner(title: inspection.title, subtitle: String(localized: "Inspection avant achat"), detail: String(localized: "Édité le \(Fmt.day(now))"))
            pdf.heading(String(localized: "Annonce"))
            var facts: [(label: String, value: String)] = [(String(localized: "Type"), inspection.kind.label)]
            if !inspection.brand.isEmpty { facts.append((String(localized: "Marque"), inspection.brand)) }
            if !inspection.model.isEmpty { facts.append((String(localized: "Modèle"), inspection.model)) }
            if let year = inspection.year { facts.append((String(localized: "Année"), String(year))) }
            if let price = inspection.askingPrice { facts.append((String(localized: "Prix demandé"), Fmt.money(price))) }
            if let km = inspection.meterKm { facts.append((String(localized: "Distance annoncée"), Fmt.distance(km: km, unit: inspection.distanceUnit))) }
            if let hours = inspection.meterHours { facts.append((String(localized: "Heures annoncées"), Fmt.hours(hours))) }
            facts.append((String(localized: "Points examinés"), "\(progress.observed) / \(progress.applicable)"))
            pdf.facts(facts)
            for section in InspectionSection.allCases {
                let own: [InspectionItem] = items.filter { $0.section == section }
                guard !own.isEmpty else { continue }
                pdf.heading(section.label)
                for item in own {
                    pdf.row([
                        .init(text: InspectionLabels.label(item), fraction: 0.72),
                        .init(text: item.state.label, fraction: 0.28, alignment: .right, style: .bodyBold),
                    ], padding: 3)
                    if !item.note.isEmpty { pdf.text(item.note, style: .small, color: PDFComposer.secondary, indent: 10, spacingAfter: 3) }
                }
            }
            if !repairs.isEmpty {
                pdf.heading(String(localized: "Réparations envisagées"))
                for repair in repairs {
                    pdf.row([
                        .init(text: repair.label.isEmpty ? String(localized: "Réparation") : repair.label, fraction: 0.65),
                        .init(text: repair.money.map { Fmt.money($0) } ?? "", fraction: 0.35, alignment: .right),
                    ], padding: 3)
                }
                let budget: MoneyTotals = InspectionBudget.totals(askingMinor: inspection.askingPriceMinor, currency: inspection.currency, repairs: repairs)
                if !budget.isEmpty {
                    pdf.space(4)
                    pdf.row([
                        .init(text: String(localized: "Budget estimé par vous"), fraction: 0.55, style: .bodyBold),
                        .init(text: Fmt.totals(budget), fraction: 0.45, alignment: .right, style: .bodyBold),
                    ])
                }
            }
            if !inspection.notes.isEmpty {
                pdf.heading(String(localized: "Notes"))
                pdf.text(inspection.notes)
            }
        }
        return (url, pages)
    }
}
