import CarnetCore
import SwiftData
import SwiftUI

/// Une ligne de l'historique des dépenses, quelle que soit sa fiche d'origine.
struct LedgerItem: Identifiable {
    enum Source {
        case service(ServiceRecord)
        case fuel(Fuel)
        case charge(Charge)
        case expense(Expense)
    }

    let id: UUID
    let vehicleUID: UUID
    let date: Date
    let title: String
    let subtitle: String
    let symbol: String
    let money: Money?
    let source: Source
}

enum ExpenseSheet: Identifiable {
    case expense(Vehicle, Expense?)
    case fuel(Vehicle, Fuel?)
    case charge(Vehicle, Charge?)
    case paywall(ProFeature)

    var id: String {
        switch self {
        case .expense(_, let e): return "expense-\(e?.uid.uuidString ?? "new")"
        case .fuel(_, let f): return "fuel-\(f?.uid.uuidString ?? "new")"
        case .charge(_, let c): return "charge-\(c?.uid.uuidString ?? "new")"
        case .paywall(let feature): return "paywall-\(feature.rawValue)"
        }
    }
}

/// Onglet Dépenses : historique et saisie en accès gratuit, graphiques et statistiques avec Pro.
struct ExpensesView: View {
    enum Mode: Hashable {
        case history
        case analysis
    }

    @Environment(AppEnvironment.self) private var environment
    @Environment(ProStore.self) private var pro
    @Environment(AppSettings.self) private var settings
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Query private var services: [ServiceRecord]
    @Query private var fuels: [Fuel]
    @Query private var charges: [Charge]
    @Query private var expenses: [Expense]

    @State private var mode: Mode = ["analyse", "cout"].contains(LaunchConfiguration.screen ?? "") ? .analysis : .history
    @State private var allVehicles = false
    @State private var sheet: ExpenseSheet?
    @State private var openedService: ServiceRecord?

    var body: some View {
        NavigationStack {
            Group {
                if let vehicle = environment.displayedVehicle(vehicles) {
                    content(vehicle)
                } else {
                    ScrollView {
                        EmptyState(
                            symbol: "chart.bar.fill", illustration: Illustration.logbook, title: String(localized: "Aucun véhicule"),
                            message: String(localized: "Ajoutez un véhicule dans l’onglet Garage pour suivre ses dépenses."))
                            .padding(.top, Theme.Space.xxl)
                    }
                    .background(Theme.background.ignoresSafeArea())
                }
            }
            .navigationTitle(String(localized: "Dépenses"))
            .navigationDestination(item: $openedService) { ServiceDetailView(service: $0) }
            .sheet(item: $sheet) { item in
                switch item {
                case .expense(let vehicle, let expense): ExpenseEditor(vehicle: vehicle, expense: expense)
                case .fuel(let vehicle, let fuel): FuelEditor(vehicle: vehicle, fuel: fuel)
                case .charge(let vehicle, let charge): ChargeEditor(vehicle: vehicle, charge: charge)
                case .paywall(let feature): PaywallView(feature: feature)
                }
            }
        }
    }

    private var scopeAll: Bool { allVehicles && pro.isPro && vehicles.count > 1 }

    @ViewBuilder
    private func content(_ vehicle: Vehicle) -> some View {
        let canEdit: Bool = environment.canEdit(vehicle, among: vehicles)
        ScrollViewReader { proxy in
        List {
            Section {
                Picker(String(localized: "Affichage"), selection: $mode) {
                    Text("Historique").tag(Mode.history)
                    Text("Analyse").tag(Mode.analysis)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                if vehicles.count > 1 {
                    Toggle(isOn: Binding(
                        get: { scopeAll },
                        set: { newValue in
                            if pro.isPro { allVehicles = newValue } else { sheet = .paywall(.charts) }
                        })
                    ) {
                        HStack {
                            Text("Tous mes véhicules")
                            if !pro.isPro { ProTag() }
                        }
                    }
                }
            }
            switch mode {
            case .history:
                history(vehicle, canEdit: canEdit)
            case .analysis:
                if pro.isPro {
                    ExpenseAnalysis(vehicle: vehicle, vehicles: vehicles, allVehicles: scopeAll)
                } else {
                    lockedAnalysis
                }
            }
        }
        .listStyle(.insetGrouped)
        .screenBackground()
        .task {
            // Capture d'écran : fait défiler jusqu'au coût d'usage (version de débogage uniquement).
            if LaunchConfiguration.screen == "cout" {
                try? await Task.sleep(for: .seconds(1.2))
                proxy.scrollTo("usage", anchor: .top)
            }
        }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !scopeAll { VehicleSwitcher(vehicles: vehicles, current: vehicle) }
            }
            if canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { sheet = .expense(vehicle, nil) } label: { Label(String(localized: "Dépense"), systemImage: "creditcard.fill") }
                        if vehicle.energy.usesFuel {
                            Button { sheet = .fuel(vehicle, nil) } label: { Label(String(localized: "Plein"), systemImage: "fuelpump.fill") }
                        }
                        if vehicle.energy.usesCharging {
                            Button { sheet = .charge(vehicle, nil) } label: { Label(String(localized: "Recharge"), systemImage: "bolt.fill") }
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(String(localized: "Ajouter une dépense, un plein ou une recharge"))
                }
            }
        }
    }

    private var lockedAnalysis: some View {
        Section {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Image(Illustration.expenses).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 130).accessibilityHidden(true)
                Label(String(localized: "Analyse des dépenses"), systemImage: "chart.bar.xaxis")
                    .font(.headline)
                Text("Avec Pro : dépenses par mois, par poste et par véhicule, consommation et coût d’usage aux 100 km ou à l’heure.")
                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
                Button(String(localized: "Découvrir l’offre Pro")) { sheet = .paywall(.charts) }
                    .buttonStyle(.primary)
            }
            .padding(.vertical, Theme.Space.s)
        } footer: {
            Text("L’historique et la saisie de vos dépenses restent gratuits et illimités.")
        }
    }

    // MARK: - Historique

    private func items(_ vehicle: Vehicle) -> [LedgerItem] {
        func keep(_ uid: UUID) -> Bool { scopeAll || uid == vehicle.uid }
        var list: [LedgerItem] = []
        list += services.filter { keep($0.vehicleUID) }.map {
            LedgerItem(id: $0.uid, vehicleUID: $0.vehicleUID, date: $0.date, title: ServiceText.title($0),
                       subtitle: $0.provider.isEmpty ? LedgerCategory.maintenance.label : $0.provider,
                       symbol: $0.category.symbol, money: $0.money, source: .service($0))
        }
        list += fuels.filter { keep($0.vehicleUID) }.map {
            LedgerItem(id: $0.uid, vehicleUID: $0.vehicleUID, date: $0.date,
                       title: $0.isFull ? String(localized: "Plein complet") : String(localized: "Plein partiel"),
                       subtitle: Fmt.volume(liters: $0.liters, units: settings.fuelUnits), symbol: "fuelpump.fill", money: $0.money, source: .fuel($0))
        }
        list += charges.filter { keep($0.vehicleUID) }.map {
            LedgerItem(id: $0.uid, vehicleUID: $0.vehicleUID, date: $0.date, title: String(localized: "Recharge"),
                       subtitle: $0.place.isEmpty ? Fmt.kWh($0.kWh) : "\(Fmt.kWh($0.kWh)) · \($0.place)",
                       symbol: LedgerCategory.charging.symbol, money: $0.money, source: .charge($0))
        }
        list += expenses.filter { keep($0.vehicleUID) }.map {
            LedgerItem(id: $0.uid, vehicleUID: $0.vehicleUID, date: $0.date, title: $0.label.isEmpty ? $0.category.label : $0.label,
                       subtitle: $0.category.label, symbol: $0.category.symbol, money: $0.money, source: .expense($0))
        }
        return list.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    @ViewBuilder
    private func history(_ vehicle: Vehicle, canEdit: Bool) -> some View {
        let all: [LedgerItem] = items(vehicle)
        if all.isEmpty {
            Section {
                EmptyState(
                    symbol: "creditcard.fill", illustration: Illustration.expenses, title: String(localized: "Aucune dépense enregistrée"),
                    message: String(localized: "Entretiens, pleins, recharges, assurance, parking : chaque fiche apparaît ici, une seule fois."),
                    actionTitle: canEdit ? String(localized: "Ajouter une dépense") : nil,
                    action: { sheet = .expense(vehicle, nil) })
            }
            .listRowBackground(Color.clear)
        } else {
            let groups: [(month: Date, items: [LedgerItem])] = Dictionary(grouping: all) { Ledger.monthStart($0.date, .current) }
                .map { (month: $0.key, items: $0.value) }
                .sorted { $0.month > $1.month }
            ForEach(groups, id: \.month) { group in
                Section(Fmt.monthYear(group.month)) {
                    ForEach(group.items) { item in
                        Button { open(item, canEdit: canEdit) } label: {
                            HistoryRow(
                                symbol: item.symbol, title: item.title,
                                subtitle: scopeAll ? "\(vehicles.first { $0.uid == item.vehicleUID }?.name ?? "") · \(item.subtitle)" : item.subtitle,
                                value: item.money.map { Fmt.money($0) } ?? String(localized: "Montant non renseigné"),
                                caption: Fmt.dayMonth(item.date))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func open(_ item: LedgerItem, canEdit: Bool) {
        guard let owner = vehicles.first(where: { $0.uid == item.vehicleUID }) else { return }
        let editable: Bool = environment.canEdit(owner, among: vehicles)
        switch item.source {
        case .service(let service): openedService = service
        case .fuel(let fuel): if editable { sheet = .fuel(owner, fuel) }
        case .charge(let charge): if editable { sheet = .charge(owner, charge) }
        case .expense(let expense): if editable { sheet = .expense(owner, expense) }
        }
    }
}
