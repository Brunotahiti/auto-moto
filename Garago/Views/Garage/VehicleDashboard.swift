import CarnetCore
import SwiftData
import SwiftUI

/// Tableau de bord du véhicule affiché : carte, prochaine échéance, actions, synthèse.
struct VehicleDashboard: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ProStore.self) private var pro
    var vehicle: Vehicle
    var canEdit: Bool
    @Binding var sheet: GarageSheet?

    var body: some View {
        let _ = environment.changeCount
        let logbook: Logbook? = environment.logbook
        let reminders = logbook?.openReminders(vehicleUID: vehicle.uid) ?? []
        VStack(spacing: Theme.Space.l) {
            VehicleHeroCard(
                vehicle: vehicle,
                distance: logbook?.current(.distance, vehicleUID: vehicle.uid),
                hours: logbook?.current(.hours, vehicleUID: vehicle.uid))
            if !canEdit { readOnlyBanner }
            nextDue(reminders)
            if canEdit { actions }
            summary(logbook: logbook, reminders: reminders)
            tools
        }
    }

    private var readOnlyBanner: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            InfoBanner(
                symbol: "eye.fill",
                text: String(localized: "Consultation seule : sans l’offre Pro, un seul véhicule est modifiable. Les données de ce véhicule sont conservées et sauvegardées."))
            HStack(spacing: Theme.Space.s) {
                Button(String(localized: "En faire mon véhicule actif")) {
                    settings.freeActiveVehicleUID = vehicle.uid
                }
                .buttonStyle(.secondary)
                Button(String(localized: "Voir l’offre Pro")) { sheet = .paywall(.multipleVehicles) }
                    .buttonStyle(.secondary)
            }
        }
    }

    // MARK: - Prochaine échéance

    private func nextDue(_ reminders: [(reminder: Reminder, status: ReminderStatus)]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionTitle(String(localized: "Prochaine échéance"))
            if let first = reminders.first {
                Button {
                    if canEdit { sheet = .reminder(vehicle, first.reminder) }
                } label: {
                    HStack(alignment: .center, spacing: Theme.Space.m) {
                        CategoryIcon(symbol: first.reminder.category?.symbol ?? "bell.fill", tint: first.status.state.color)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(first.reminder.title).font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                            Text(DueText.thresholds(first.reminder.due, unit: vehicle.distanceUnit))
                                .font(.footnote).numeric().foregroundStyle(Theme.textSecondary)
                            DuePill(state: first.status.state, text: DueText.describe(first.status, due: first.reminder.due, unit: vehicle.distanceUnit))
                        }
                        Spacer(minLength: 0)
                        if canEdit {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: Theme.Space.m) {
                    CategoryIcon(symbol: "bell.slash.fill", tint: Theme.textSecondary)
                    Text("Aucun rappel pour ce véhicule").font(.subheadline).foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                }
                if canEdit {
                    Button {
                        sheet = .reminder(vehicle, nil)
                    } label: {
                        Label(String(localized: "Créer un rappel"), systemImage: "bell.badge.fill")
                    }
                    .buttonStyle(.secondary)
                }
            }
        }
        .card()
    }

    // MARK: - Actions

    private struct QuickAction: Identifiable {
        let id: String
        var title: String
        var symbol: String
        var isPro = false
        var run: () -> Void
    }

    private var quickActions: [QuickAction] {
        var list: [QuickAction] = []
        if vehicle.meterConfig != .none {
            list.append(QuickAction(id: "reading", title: String(localized: "Relevé"), symbol: "gauge.with.needle.fill") { sheet = .reading(vehicle) })
        }
        if vehicle.energy.usesFuel {
            list.append(QuickAction(id: "fuel", title: String(localized: "Plein"), symbol: "fuelpump.fill") { sheet = .fuel(vehicle) })
        }
        if vehicle.energy.usesCharging {
            list.append(QuickAction(id: "charge", title: String(localized: "Recharge"), symbol: Symbol.resolve("ev.charger.fill", "bolt.fill")) { sheet = .charge(vehicle) })
        }
        list.append(QuickAction(id: "expense", title: String(localized: "Dépense"), symbol: "creditcard.fill") { sheet = .expense(vehicle) })
        list.append(QuickAction(id: "scan", title: String(localized: "Scanner"), symbol: "doc.viewfinder", isPro: !pro.isPro) {
            sheet = pro.isPro ? .scan(vehicle) : .paywall(.scan)
        })
        list.append(QuickAction(id: "reminder", title: String(localized: "Rappel"), symbol: "bell.fill") { sheet = .reminder(vehicle, nil) })
        return list
    }

    private var actions: some View {
        VStack(spacing: Theme.Space.m) {
            Button {
                sheet = .service(vehicle)
            } label: {
                Label(String(localized: "Ajouter un entretien"), systemImage: "plus.circle.fill")
            }
            .buttonStyle(.primary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Theme.Space.s)], spacing: Theme.Space.s) {
                ForEach(quickActions) { action in
                    Button(action: action.run) {
                        VStack(spacing: 8) {
                            Image(systemName: action.symbol)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(
                                    LinearGradient(colors: [Theme.accentFill, Theme.accentFill.opacity(0.78)], startPoint: .top, endPoint: .bottom),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text(action.title)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Theme.text)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                            if action.isPro {
                                Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .padding(.vertical, Theme.Space.m)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(Theme.separator.opacity(0.6), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(action.isPro ? "\(action.title), \(String(localized: "Fonction Pro"))" : action.title)
                }
            }
        }
    }

    // MARK: - Synthèse

    private func summary(logbook: Logbook?, reminders: [(reminder: Reminder, status: ReminderStatus)]) -> some View {
        let services: [ServiceRecord] = (logbook?.fetch(ServiceRecord.self) ?? []).filter { $0.vehicleUID == vehicle.uid }
        let last: ServiceRecord? = services.max { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
        let entries: [LedgerEntry] = (logbook?.ledgerEntries() ?? []).filter { $0.vehicleID == vehicle.uid }
        let overdue: Int = reminders.filter { $0.status.state == .due }.count
        let upcoming: Int = reminders.count - overdue
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionTitle(String(localized: "En bref"))
            FactRow(
                symbol: "wrench.and.screwdriver.fill", label: String(localized: "Dernier entretien"),
                value: last.map { "\(ServiceText.title($0)) · \(Fmt.shortDay($0.date))" } ?? String(localized: "Aucun"))
            Divider()
            FactRow(symbol: "bell.fill", label: String(localized: "Échéances"), value: dueSummary(overdue: overdue, upcoming: upcoming))
            Divider()
            if pro.isPro {
                let totals: MoneyTotals = Ledger.totals(entries)
                FactRow(
                    symbol: "chart.bar.fill", label: String(localized: "Dépenses enregistrées"),
                    value: totals.isEmpty ? String(localized: "Aucune") : Fmt.totals(totals))
            } else {
                FactRow(
                    symbol: "chart.bar.fill", label: String(localized: "Dépenses enregistrées"),
                    value: String(localized: "\(entries.count) fiches"))
            }
        }
        .card()
    }

    private func dueSummary(overdue: Int, upcoming: Int) -> String {
        if overdue == 0, upcoming == 0 { return String(localized: "Aucune") }
        var parts: [String] = []
        if overdue > 0 { parts.append(String(localized: "\(overdue) dépassées")) }
        if upcoming > 0 { parts.append(String(localized: "\(upcoming) à venir")) }
        return parts.joined(separator: " · ")
    }

    // MARK: - Dossier et outils

    private var tools: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(String(localized: "Dossier du véhicule")).padding(.bottom, Theme.Space.s)
            toolLink(String(localized: "Coffre documentaire"), symbol: "lock.doc.fill") { DocumentsView(vehicle: vehicle, canEdit: canEdit) }
            Divider().padding(.leading, 48)
            if vehicle.meterConfig != .none {
                toolLink(String(localized: "Relevés de compteur"), symbol: "gauge.with.needle.fill") { ReadingsView(vehicle: vehicle, canEdit: canEdit) }
                Divider().padding(.leading, 48)
            }
            if pro.isPro {
                toolLink(String(localized: "Dossier de revente"), symbol: "doc.richtext.fill") { ResaleDossierView(vehicle: vehicle) }
            } else {
                toolButton(String(localized: "Dossier de revente"), symbol: "doc.richtext.fill", showsPro: true) { sheet = .paywall(.resaleDossier) }
            }
            Divider().padding(.leading, 48)
            toolLink(String(localized: "Achat d’occasion"), symbol: "checklist") { InspectionsView() }
            if canEdit {
                Divider().padding(.leading, 48)
                toolButton(String(localized: "Modifier le véhicule"), symbol: "pencil") { sheet = .editVehicle(vehicle) }
            }
        }
        .card()
    }

    private func toolRow(_ title: String, symbol: String, showsPro: Bool = false) -> some View {
        HStack(spacing: Theme.Space.m) {
            CategoryIcon(symbol: symbol)
            Text(title).font(.body).foregroundStyle(Theme.text)
            Spacer(minLength: Theme.Space.s)
            if showsPro { ProTag() }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private func toolLink<Destination: View>(_ title: String, symbol: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) { toolRow(title, symbol: symbol) }.buttonStyle(.plain)
    }

    private func toolButton(_ title: String, symbol: String, showsPro: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { toolRow(title, symbol: symbol, showsPro: showsPro) }.buttonStyle(.plain)
    }
}

/// Grande carte du véhicule : photo ou symbole sur fond travaillé, nom, type, compteur, dernier relevé.
struct VehicleHeroCard: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    var vehicle: Vehicle
    var distance: MeterReading?
    var hours: MeterReading?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(vehicle.kind == .other && !vehicle.customKindLabel.isEmpty ? vehicle.customKindLabel : vehicle.kind.shortLabel)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .kerning(0.6)
                .foregroundStyle(.white.opacity(0.85))
            Text(vehicle.name)
                .font(.title.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            if !vehicle.makeAndModel.isEmpty {
                Text(vehicle.year.map { "\(vehicle.makeAndModel) · \(String($0))" } ?? vehicle.makeAndModel)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
            }
            Spacer(minLength: Theme.Space.xl)
            meters
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, minHeight: 250, alignment: .topLeading)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color(UIColor(hex: 0x063F44)).opacity(0.25), radius: 18, y: 10)
        .accessibilityElement(children: .combine)
    }

    private var hasPhoto: Bool {
        vehicle.photoFile.map { environment.files.exists($0) } ?? false
    }

    @ViewBuilder
    private var meters: some View {
        if vehicle.meterConfig == .none {
            Text("Sans compteur").font(.headline).foregroundStyle(.white.opacity(0.9))
        } else {
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.l) { meterValues }
                    VStack(alignment: .leading, spacing: 0) { meterValues }
                }
                if let latest = [distance, hours].compactMap({ $0?.date }).max() {
                    Text("Dernier relevé le \(Fmt.dayMonth(latest))")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Aucun relevé pour l’instant")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Avec une illustration à droite, le compteur garde sa propre colonne.
            .frame(maxWidth: hasPhoto || typeSize.isAccessibilitySize ? .infinity : 168, alignment: .leading)
        }
    }

    @ViewBuilder
    private var meterValues: some View {
        if vehicle.meterConfig.tracksDistance {
            meterValue(distance.map { Fmt.distance(km: $0.value, unit: vehicle.distanceUnit) })
        }
        if vehicle.meterConfig.tracksHours {
            meterValue(hours.map { Fmt.hours($0.value) })
        }
    }

    private func meterValue(_ text: String?) -> some View {
        Text(text ?? "—")
            .font(.system(.title, design: .rounded).weight(.bold))
            .numeric()
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    @ViewBuilder
    private var background: some View {
        if let file = vehicle.photoFile, let image = environment.files.image(file) {
            ZStack {
                Image(uiImage: image).resizable().scaledToFill()
                // Voile sombre : le texte reste lisible quelle que soit la photo.
                LinearGradient(
                    colors: [.black.opacity(0.55), .black.opacity(0.15), .black.opacity(0.7)],
                    startPoint: .top, endPoint: .bottom)
            }
        } else {
            ZStack(alignment: .bottomTrailing) {
                Theme.heroGradient
                RadialGradient(colors: [.white.opacity(0.24), .clear], center: .topTrailing, startRadius: 4, endRadius: 300)
                // Halo clair sous le véhicule : il se détache du fond comme sur un plateau.
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(0.22), .clear], center: .center, startRadius: 2, endRadius: 150))
                    .frame(width: 300, height: 90)
                    .offset(x: 30, y: 20)
                Image(vehicle.kind.illustration)
                    .resizable()
                    .scaledToFit()
                    .frame(width: typeSize.isAccessibilitySize ? 170 : 226)
                    .opacity(typeSize.isAccessibilitySize ? 0.4 : 1)
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
                    // Le véhicule déborde légèrement à droite : la colonne de gauche reste au texte.
                    .offset(x: 46, y: 6)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Titre lisible d'un entretien.
enum ServiceText {
    static func title(_ service: ServiceRecord) -> String {
        if service.category == .custom, !service.customLabel.trimmed.isEmpty { return service.customLabel.trimmed }
        return service.category.label
    }
}
