import CarnetCore
import SwiftData
import SwiftUI

/// Onglet Entretien : frise de l'historique, filtres, recherche et rappels.
struct MaintenanceView: View {
    enum Mode: Hashable {
        case history
        case reminders
    }

    @Environment(AppEnvironment.self) private var environment
    @Environment(ProStore.self) private var pro
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Query private var services: [ServiceRecord]
    @Query private var lines: [ServiceLine]
    @Query private var reminders: [Reminder]

    @State private var mode: Mode = LaunchConfiguration.screen == "rappels" ? .reminders : .history
    @State private var query = ""
    @State private var filter: ServiceCategory?
    @State private var wholeGarage = false
    @State private var sheet: GarageSheet?
    @State private var showCompleted = false

    var body: some View {
        NavigationStack {
            Group {
                if let vehicle = environment.displayedVehicle(vehicles) {
                    content(vehicle)
                } else {
                    ScrollView {
                        EmptyState(
                            symbol: "wrench.and.screwdriver.fill", illustration: Illustration.logbook, title: String(localized: "Aucun véhicule"),
                            message: String(localized: "Ajoutez un véhicule dans l’onglet Garage pour commencer son carnet d’entretien."))
                            .padding(.top, Theme.Space.xxl)
                    }
                    .background(Theme.background.ignoresSafeArea())
                }
            }
            .navigationTitle(String(localized: "Entretien"))
            .sheet(item: $sheet) { item in
                switch item {
                case .service(let vehicle): ServiceEditor(vehicle: vehicle, service: nil)
                case .reminder(let vehicle, let reminder): ReminderEditor(vehicle: vehicle, reminder: reminder)
                case .paywall(let feature): PaywallView(feature: feature)
                default: EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ vehicle: Vehicle) -> some View {
        let canEdit: Bool = environment.canEdit(vehicle, among: vehicles)
        List {
            Section {
                Picker(String(localized: "Affichage"), selection: $mode) {
                    Text("Historique").tag(Mode.history)
                    Text("Rappels").tag(Mode.reminders)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            switch mode {
            case .history: history(vehicle)
            case .reminders: reminderList(vehicle, canEdit: canEdit)
            }
        }
        .listStyle(.insetGrouped)
        .screenBackground()
        .searchable(text: $query, prompt: String(localized: "Titre, prestataire, référence, notes"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                VehicleSwitcher(vehicles: vehicles, current: vehicle)
            }
            if canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        sheet = mode == .history ? .service(vehicle) : .reminder(vehicle, nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(mode == .history ? String(localized: "Ajouter un entretien") : String(localized: "Ajouter un rappel"))
                }
            }
        }
    }

    // MARK: - Historique

    private func matching(_ vehicle: Vehicle) -> [ServiceRecord] {
        let scope: [ServiceRecord] = (wholeGarage && pro.isPro) ? services : services.filter { $0.vehicleUID == vehicle.uid }
        let linesByService: [UUID: [ServiceLine]] = Dictionary(grouping: lines, by: \.serviceUID)
        return scope
            .filter { filter == nil || $0.category == filter }
            .filter { service in
                let own: [ServiceLine] = linesByService[service.uid] ?? []
                return TextSearch.matches(query: query, fields: [
                    ServiceText.title(service), service.summary, service.provider, service.notes,
                ] + own.map(\.label) + own.map(\.reference))
            }
            .sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    @ViewBuilder
    private func history(_ vehicle: Vehicle) -> some View {
        let found: [ServiceRecord] = matching(vehicle)
        let hasAny: Bool = services.contains { $0.vehicleUID == vehicle.uid }
        if hasAny || wholeGarage {
            Section {
                filters(vehicle)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
        }
        if found.isEmpty {
            Section {
                if hasAny || !query.isEmpty {
                    EmptyState(
                        symbol: "magnifyingglass", title: String(localized: "Aucun résultat"),
                        message: String(localized: "Aucun entretien ne correspond à cette recherche ou à ce filtre."))
                } else {
                    EmptyState(
                        symbol: "wrench.and.screwdriver.fill", illustration: Illustration.tools, title: String(localized: "Aucun entretien enregistré"),
                        message: String(localized: "Ajoutez votre premier entretien : une date et une catégorie suffisent."),
                        actionTitle: environment.canEdit(vehicle, among: vehicles) ? String(localized: "Ajouter un entretien") : nil,
                        action: { sheet = .service(vehicle) })
                }
            }
            .listRowBackground(Color.clear)
        } else {
            let groups: [(month: Date, items: [ServiceRecord])] = Dictionary(grouping: found) { Ledger.monthStart($0.date, .current) }
                .map { (month: $0.key, items: $0.value) }
                .sorted { $0.month > $1.month }
            ForEach(groups, id: \.month) { group in
                Section(Fmt.monthYear(group.month)) {
                    ForEach(Array(group.items.enumerated()), id: \.element.uid) { index, service in
                        NavigationLink {
                            ServiceDetailView(service: service)
                        } label: {
                            TimelineRow(
                                service: service, isFirst: index == 0, isLast: index == group.items.count - 1,
                                vehicleName: (wholeGarage && pro.isPro) ? vehicles.first { $0.uid == service.vehicleUID }?.name : nil)
                        }
                    }
                }
            }
        }
    }

    private func filters(_ vehicle: Vehicle) -> some View {
        let used: [ServiceCategory] = ServiceCategory.ordered(for: vehicle.kind).filter { category in
            services.contains { $0.category == category && ((wholeGarage && pro.isPro) || $0.vehicleUID == vehicle.uid) }
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                if vehicles.count > 1 {
                    chip(
                        title: String(localized: "Tout le garage"), symbol: pro.isPro ? "square.stack.3d.up.fill" : "lock.fill",
                        selected: wholeGarage && pro.isPro
                    ) {
                        if pro.isPro { wholeGarage.toggle() } else { sheet = .paywall(.garageSearch) }
                    }
                }
                chip(title: String(localized: "Toutes"), symbol: nil, selected: filter == nil) { filter = nil }
                ForEach(used, id: \.self) { category in
                    chip(title: category.label, symbol: category.symbol, selected: filter == category) {
                        filter = filter == category ? nil : category
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(title: String, symbol: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.caption) }
                Text(title).font(.subheadline.weight(selected ? .semibold : .regular))
            }
            .foregroundStyle(selected ? Color.white : Theme.text)
            .padding(.horizontal, Theme.Space.m)
            .frame(minHeight: 36)
            .background(selected ? Theme.accentFill : Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.separator, lineWidth: selected ? 0 : 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - Rappels

    @ViewBuilder
    private func reminderList(_ vehicle: Vehicle, canEdit: Bool) -> some View {
        let _ = environment.changeCount
        let open = (environment.logbook?.openReminders(vehicleUID: vehicle.uid) ?? [])
            .filter { TextSearch.matches(query: query, fields: [$0.reminder.title, $0.reminder.notes]) }
        let completed: [Reminder] = reminders
            .filter { $0.vehicleUID == vehicle.uid && $0.isCompleted }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        if open.isEmpty, completed.isEmpty {
            Section {
                EmptyState(
                    symbol: "bell.fill", illustration: Illustration.reminders, title: String(localized: "Aucun rappel"),
                    message: String(localized: "Créez un rappel par date, par distance ou par heures : contrôle technique, vidange, assurance…"),
                    actionTitle: canEdit ? String(localized: "Créer un rappel") : nil,
                    action: { sheet = .reminder(vehicle, nil) })
            }
            .listRowBackground(Color.clear)
        }
        if !open.isEmpty {
            Section {
                ForEach(open, id: \.reminder.uid) { item in
                    Button {
                        if canEdit { sheet = .reminder(vehicle, item.reminder) }
                    } label: {
                        ReminderRow(
                            reminder: item.reminder, status: item.status, unit: vehicle.distanceUnit,
                            forecast: pro.isPro ? environment.logbook?.forecast(for: item.reminder) : nil)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .leading) {
                        if canEdit {
                            Button { complete(item.reminder, vehicle: vehicle) } label: {
                                Label(String(localized: "Fait"), systemImage: "checkmark")
                            }
                            .tint(Theme.success)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if canEdit {
                            Button(role: .destructive) {
                                environment.logbook?.context.delete(item.reminder)
                                environment.dataDidChange()
                            } label: {
                                Label(String(localized: "Supprimer"), systemImage: "trash")
                            }
                        }
                    }
                    .accessibilityAction(named: String(localized: "Marquer comme fait")) {
                        if canEdit { complete(item.reminder, vehicle: vehicle) }
                    }
                }
            } header: {
                Text("En cours")
            } footer: {
                Text("Balayez vers la droite pour marquer un rappel comme fait.")
            }
        }
        if !completed.isEmpty {
            Section {
                DisclosureGroup(String(localized: "Rappels terminés (\(completed.count))"), isExpanded: $showCompleted) {
                    ForEach(completed, id: \.uid) { reminder in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reminder.title).foregroundStyle(Theme.text)
                                if let done = reminder.completedAt {
                                    Text("Fait le \(Fmt.shortDay(done))").font(.footnote).foregroundStyle(Theme.textSecondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success).accessibilityHidden(true)
                        }
                        .swipeActions {
                            if canEdit {
                                Button(role: .destructive) {
                                    environment.logbook?.context.delete(reminder)
                                    environment.dataDidChange()
                                } label: {
                                    Label(String(localized: "Supprimer"), systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Marque un rappel comme fait et, s'il a une périodicité, crée le suivant à partir d'aujourd'hui
    /// et des derniers relevés.
    private func complete(_ reminder: Reminder, vehicle: Vehicle) {
        guard let logbook = environment.logbook else { return }
        reminder.completedAt = Date()
        if !reminder.recurrence.isEmpty {
            let next: ReminderDue = reminder.recurrence.next(
                from: Date(), km: logbook.current(.distance, vehicleUID: vehicle.uid)?.value,
                hours: logbook.current(.hours, vehicleUID: vehicle.uid)?.value)
            if !next.isEmpty {
                let follow = Reminder(vehicleUID: vehicle.uid, title: reminder.title)
                follow.categoryRaw = reminder.categoryRaw
                follow.dueDate = next.date.map { Calendar.current.startOfDay(for: $0) }
                follow.dueDistanceKm = next.distanceKm
                follow.dueHours = next.hours
                follow.intervalMonths = reminder.intervalMonths
                follow.intervalKm = reminder.intervalKm
                follow.intervalHours = reminder.intervalHours
                follow.notes = reminder.notes
                follow.documentUID = reminder.documentUID
                logbook.context.insert(follow)
            }
        }
        environment.dataDidChange()
    }
}

/// Ligne de la frise d'entretien : une icône par catégorie, reliée à la suivante.
struct TimelineRow: View {
    @Environment(AppEnvironment.self) private var environment
    let service: ServiceRecord
    var isFirst: Bool
    var isLast: Bool
    var vehicleName: String?

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            ZStack(alignment: .top) {
                if !isLast {
                    Rectangle().fill(Theme.separator).frame(width: 2).padding(.top, 36).padding(.bottom, -12)
                }
                CategoryIcon(symbol: service.category.symbol)
            }
            .frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(ServiceText.title(service)).font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                    Spacer(minLength: Theme.Space.s)
                    if let money = service.money {
                        Text(Fmt.money(money)).font(.subheadline.weight(.semibold)).numeric().foregroundStyle(Theme.text)
                    }
                }
                Text(detail).font(.footnote).numeric().foregroundStyle(Theme.textSecondary)
                if !service.summary.isEmpty {
                    Text(service.summary).font(.footnote).foregroundStyle(Theme.textSecondary).lineLimit(2)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        var parts: [String] = [Fmt.dayMonth(service.date)]
        if let vehicleName { parts.append(vehicleName) }
        if !service.provider.isEmpty { parts.append(service.provider) }
        return parts.joined(separator: " · ")
    }
}

struct ReminderRow: View {
    let reminder: Reminder
    let status: ReminderStatus
    let unit: DistanceUnit
    var forecast: DueForecast?

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            CategoryIcon(symbol: reminder.documentUID != nil ? "doc.fill" : (reminder.category?.symbol ?? "bell.fill"), tint: status.state.color)
            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                Text(DueText.thresholds(reminder.due, unit: unit)).font(.footnote).numeric().foregroundStyle(Theme.textSecondary)
                DuePill(state: status.state, text: DueText.describe(status, due: reminder.due, unit: unit))
                if let forecast, status.state != .due { ForecastLine(forecast: forecast) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// Détail d'un entretien : tout ce qui a été saisi, les lignes et les justificatifs.
struct ServiceDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    let service: ServiceRecord
    @State private var editing = false
    @State private var confirmDelete = false

    private var vehicle: Vehicle? { vehicles.first { $0.uid == service.vehicleUID } }

    var body: some View {
        let _ = environment.changeCount
        let logbook: Logbook? = environment.logbook
        let unit: DistanceUnit = vehicle?.distanceUnit ?? .kilometers
        let canEdit: Bool = vehicle.map { environment.canEdit($0, among: vehicles) } ?? false
        List {
            Section {
                HStack(spacing: Theme.Space.m) {
                    CategoryIcon(symbol: service.category.symbol, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ServiceText.title(service)).font(.title3.weight(.semibold))
                        Text(Fmt.day(service.date)).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                if let vehicle { LabeledContent(String(localized: "Véhicule"), value: vehicle.name) }
                if let money = service.money {
                    LabeledContent(String(localized: "Total payé")) { Text(Fmt.money(money)).numeric().fontWeight(.semibold) }
                }
                if let km = logbook?.linkedReading(sourceUID: service.uid, kind: .distance) {
                    LabeledContent(String(localized: "Distance au compteur")) { Text(Fmt.distance(km: km.value, unit: unit)).numeric() }
                }
                if let hours = logbook?.linkedReading(sourceUID: service.uid, kind: .hours) {
                    LabeledContent(String(localized: "Heures au compteur")) { Text(Fmt.hours(hours.value)).numeric() }
                }
                if !service.provider.isEmpty { LabeledContent(String(localized: "Prestataire"), value: service.provider) }
                if !service.summary.isEmpty { Text(service.summary) }
            }
            let lines: [ServiceLine] = logbook?.lines(serviceUID: service.uid) ?? []
            if !lines.isEmpty {
                Section(String(localized: "Détail")) {
                    ForEach(lines, id: \.uid) { line in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.label.isEmpty ? line.kind.label : line.label)
                                Text([line.kind.label, line.reference.isEmpty ? nil : String(localized: "Réf. \(line.reference)"),
                                      line.quantity != 1 ? "× \(Fmt.number(line.quantity, decimals: 2))" : nil].compactMap { $0 }.joined(separator: " · "))
                                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            if let minor = line.amountMinor {
                                Text(Fmt.money(Money(minor: minor, currency: service.currency))).numeric()
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            let attachments: [Attachment] = logbook?.attachments(owner: .service, ownerUID: service.uid) ?? []
            if !attachments.isEmpty {
                Section(String(localized: "Justificatifs")) {
                    AttachmentStrip(draft: AttachmentDraft(existing: attachments), canEdit: false)
                }
            }
            if !service.notes.isEmpty {
                Section(String(localized: "Notes")) { Text(service.notes) }
            }
            if canEdit {
                Section {
                    Button(String(localized: "Supprimer cet entretien"), role: .destructive) { confirmDelete = true }
                }
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Entretien"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canEdit {
                ToolbarItem(placement: .primaryAction) { Button(String(localized: "Modifier")) { editing = true } }
            }
        }
        .sheet(isPresented: $editing) {
            if let vehicle { ServiceEditor(vehicle: vehicle, service: service) }
        }
        .confirmationDialog(String(localized: "Supprimer cet entretien ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(String(localized: "Supprimer"), role: .destructive) {
                environment.logbook?.delete(service)
                environment.dataDidChange()
                dismiss()
            }
            Button(String(localized: "Annuler"), role: .cancel) {}
        } message: {
            Text("Son relevé de compteur et ses justificatifs seront supprimés aussi. Les échéances seront recalculées.")
        }
    }
}
