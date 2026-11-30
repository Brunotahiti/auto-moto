import CarnetCore
import Charts
import SwiftData
import SwiftUI

/// Regroupement des postes pour le graphique mensuel : quatre séries, toujours dans le même ordre.
enum ChartGroup: String, CaseIterable, Identifiable, Plottable {
    case maintenance
    case fuel
    case charging
    case other

    var id: String { rawValue }

    init(_ category: LedgerCategory) {
        switch category {
        case .maintenance: self = .maintenance
        case .fuel: self = .fuel
        case .charging: self = .charging
        case .expense: self = .other
        }
    }

    var label: String {
        switch self {
        case .maintenance: return String(localized: "Entretien")
        case .fuel: return String(localized: "Carburant")
        case .charging: return String(localized: "Recharge")
        case .other: return String(localized: "Autres dépenses")
        }
    }

    var color: Color {
        switch self {
        case .maintenance: return ChartPalette.maintenance
        case .fuel: return ChartPalette.fuel
        case .charging: return ChartPalette.charging
        case .other: return ChartPalette.other
        }
    }
}

enum AnalysisPeriod: String, CaseIterable, Identifiable {
    case twelveMonths
    case thisYear
    case all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .twelveMonths: return String(localized: "12 mois")
        case .thisYear: return String(localized: "Cette année")
        case .all: return String(localized: "Tout")
        }
    }

    func interval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval? {
        switch self {
        case .all:
            return nil
        case .thisYear:
            let start: Date = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
            return DateInterval(start: start, end: calendar.date(byAdding: .year, value: 1, to: start) ?? now)
        case .twelveMonths:
            let monthStart: Date = Ledger.monthStart(now, calendar)
            let start: Date = calendar.date(byAdding: .month, value: -11, to: monthStart) ?? now
            return DateInterval(start: start, end: calendar.date(byAdding: .month, value: 1, to: monthStart) ?? now)
        }
    }
}

/// Analyse Pro : totaux, dépenses par mois, par poste, par véhicule, consommation et coût d'usage.
struct ExpenseAnalysis: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    let vehicle: Vehicle
    let vehicles: [Vehicle]
    let allVehicles: Bool

    @State private var period: AnalysisPeriod = .twelveMonths
    @State private var currency: String?
    @State private var selectedMonth: Date?
    @State private var showTable = false

    var body: some View {
        let _ = environment.changeCount
        let logbook: Logbook? = environment.logbook
        let interval: DateInterval? = period.interval()
        let entries: [LedgerEntry] = Ledger.filter(logbook?.ledgerEntries() ?? [], interval: interval, vehicleID: allVehicles ? nil : vehicle.uid)
        let totals: MoneyTotals = Ledger.totals(entries)
        let currencies: [String] = totals.sorted.map(\.currency)
        let shown: String? = currency.flatMap { currencies.contains($0) ? $0 : nil } ?? currencies.first

        Section {
            Picker(String(localized: "Période"), selection: $period) {
                ForEach(AnalysisPeriod.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        }

        if entries.filter({ $0.money != nil }).isEmpty {
            Section {
                EmptyState(
                    symbol: "chart.bar.xaxis", title: String(localized: "Aucune dépense sur cette période"),
                    message: String(localized: "Changez de période ou enregistrez une dépense avec son montant."))
            }
            .listRowBackground(Color.clear)
        } else {
            totalsSection(entries: entries, totals: totals, interval: interval)
            if currencies.count > 1 {
                Section {
                    Picker(String(localized: "Devise des graphiques"), selection: Binding(get: { shown ?? "" }, set: { currency = $0 })) {
                        ForEach(currencies, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Chaque devise a ses propres graphiques : aucun montant n’est converti.")
                }
            }
            if let shown {
                monthlySection(entries: entries, currency: shown)
                categorySection(entries: entries, currency: shown)
                if allVehicles { vehicleSection(entries: entries, currency: shown) }
            }
        }
        if !allVehicles {
            usageSections(logbook: logbook, interval: interval)
        }
        Section {
            NavigationLink {
                BudgetView(vehicle: vehicle)
            } label: {
                Label(String(localized: "Budget et coût de possession"), systemImage: "target")
            }
            NavigationLink {
                CSVExportView(vehicle: vehicle, vehicles: vehicles)
            } label: {
                Label(String(localized: "Exporter en CSV"), systemImage: "tablecells")
            }
        }
    }

    // MARK: - Totaux

    private func totalsSection(entries: [LedgerEntry], totals: MoneyTotals, interval: DateInterval?) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Dépenses enregistrées").font(.subheadline).foregroundStyle(Theme.textSecondary)
                ForEach(totals.sorted, id: \.currency) { money in
                    Text(Fmt.money(money))
                        .font(.system(.title, design: .rounded).weight(.bold)).numeric()
                }
                if let average = Ledger.monthlyAverage(entries, interval: interval) {
                    Divider()
                    Text("Moyenne mensuelle : \(average.perMonth.map { Fmt.money($0) }.joined(separator: " · "))")
                        .font(.subheadline.weight(.semibold)).numeric()
                    Text("Calculée sur \(average.months) mois, de \(Fmt.monthYear(average.from).lowercased()) à \(Fmt.monthYear(average.to).lowercased()). Postes inclus : \(includedCategories(entries)).")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        } footer: {
            Text("Seuls les montants que vous avez saisis sont comptés. Chaque fiche compte une seule fois.")
        }
    }

    private func includedCategories(_ entries: [LedgerEntry]) -> String {
        Ledger.byCategory(entries).map { $0.category.label.lowercased() }.joined(separator: ", ")
    }

    private func amount(_ minor: Int, _ currency: String) -> Double {
        NSDecimalNumber(decimal: Currency.decimal(minor: minor, code: currency)).doubleValue
    }

    // MARK: - Par mois

    private struct MonthPoint: Identifiable {
        let month: Date
        let group: ChartGroup
        let minor: Int
        var id: String { "\(month.timeIntervalSince1970)-\(group.rawValue)" }
    }

    private func monthPoints(_ entries: [LedgerEntry], currency: String) -> [MonthPoint] {
        var buckets: [Date: [ChartGroup: Int]] = [:]
        for entry in entries {
            guard let money = entry.money, money.currency == currency else { continue }
            buckets[Ledger.monthStart(entry.date, .current), default: [:]][ChartGroup(entry.category), default: 0] += money.minor
        }
        return buckets.keys.sorted().flatMap { month in
            ChartGroup.allCases.compactMap { group in
                buckets[month]?[group].map { MonthPoint(month: month, group: group, minor: $0) }
            }
        }
    }

    @ViewBuilder
    private func monthlySection(entries: [LedgerEntry], currency: String) -> some View {
        let points: [MonthPoint] = monthPoints(entries, currency: currency)
        let months: [Date] = Array(Set(points.map(\.month))).sorted()
        let groups: [ChartGroup] = ChartGroup.allCases.filter { group in points.contains { $0.group == group } }
        let focus: Date? = selectedMonth.map { Ledger.monthStart($0, .current) }.flatMap { months.contains($0) ? $0 : nil } ?? months.last
        Section {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Par mois").font(.headline)
                if let focus {
                    let own: [MonthPoint] = points.filter { $0.month == focus }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.monthYear(focus)).font(.subheadline.weight(.semibold))
                        Text(Fmt.money(Money(minor: own.reduce(0) { $0 + $1.minor }, currency: currency)))
                            .font(.title3.weight(.bold)).numeric()
                        Text(own.map { "\($0.group.label) \(Fmt.money(Money(minor: $0.minor, currency: currency)))" }.joined(separator: " · "))
                            .font(.footnote).numeric().foregroundStyle(Theme.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Chart(points) { point in
                    BarMark(
                        x: .value(String(localized: "Mois"), point.month, unit: .month),
                        y: .value(String(localized: "Montant"), amount(point.minor, currency)),
                        width: .ratio(0.62))
                        .foregroundStyle(by: .value(String(localized: "Poste"), point.group))
                        .cornerRadius(3)
                        .opacity(focus == nil || point.month == focus ? 1 : 0.45)
                        .accessibilityLabel("\(Fmt.monthYear(point.month)), \(point.group.label)")
                        .accessibilityValue(Fmt.money(Money(minor: point.minor, currency: currency)))
                }
                .chartForegroundStyleScale(domain: groups, range: groups.map(\.color))
                .chartLegend(position: .bottom, alignment: .leading, spacing: Theme.Space.m)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month, count: months.count > 8 ? 2 : 1)) { _ in
                        AxisValueLabel(format: .dateTime.month(.narrow))
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(ChartPalette.grid)
                        AxisValueLabel().foregroundStyle(Theme.textSecondary)
                    }
                }
                .chartXSelection(value: $selectedMonth)
                .frame(height: 220)

                DisclosureGroup(String(localized: "Voir les valeurs"), isExpanded: $showTable) {
                    ForEach(months.reversed(), id: \.self) { month in
                        let total: Int = points.filter { $0.month == month }.reduce(0) { $0 + $1.minor }
                        HStack {
                            Text(Fmt.monthYear(month))
                            Spacer()
                            Text(Fmt.money(Money(minor: total, currency: currency))).numeric()
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.subheadline)
            }
            .padding(.vertical, 4)
        } footer: {
            Text("Touchez un mois du graphique pour afficher ses valeurs.")
        }
    }

    // MARK: - Par poste et par véhicule

    private func categorySection(entries: [LedgerEntry], currency: String) -> some View {
        let rows: [(label: String, minor: Int)] = Ledger.byCategory(entries)
            .compactMap { item in item.totals.amount(currency).map { (label: item.category.label, minor: $0) } }
            .sorted { $0.minor > $1.minor }
        return barSection(title: String(localized: "Par poste"), rows: rows, currency: currency)
    }

    private func vehicleSection(entries: [LedgerEntry], currency: String) -> some View {
        let byVehicle: [UUID: MoneyTotals] = Ledger.byVehicle(entries)
        let rows: [(label: String, minor: Int)] = vehicles
            .compactMap { vehicle in byVehicle[vehicle.uid]?.amount(currency).map { (label: vehicle.name, minor: $0) } }
            .sorted { $0.minor > $1.minor }
        return barSection(title: String(localized: "Par véhicule"), rows: rows, currency: currency)
    }

    /// Barres horizontales d'une seule teinte : la longueur porte la grandeur, le libellé l'identité.
    private func barSection(title: String, rows: [(label: String, minor: Int)], currency: String) -> some View {
        let maximum: Int = max(1, rows.map(\.minor).max() ?? 1)
        return Section {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(title).font(.headline)
                ForEach(rows, id: \.label) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.label).font(.subheadline)
                            Spacer()
                            Text(Fmt.money(Money(minor: row.minor, currency: currency))).font(.subheadline.weight(.semibold)).numeric()
                        }
                        GeometryReader { proxy in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(ChartPalette.magnitude)
                                .frame(width: max(4, proxy.size.width * CGFloat(row.minor) / CGFloat(maximum)))
                        }
                        .frame(height: 10)
                        .background(ChartPalette.grid.opacity(0.6), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Consommation et coût d'usage

    @ViewBuilder
    private func usageSections(logbook: Logbook?, interval: DateInterval?) -> some View {
        let unit: DistanceUnit = vehicle.distanceUnit
        let meterKind: MeterKind? = vehicle.meterConfig.tracksDistance ? .distance : (vehicle.meterConfig.tracksHours ? .hours : nil)
        if let logbook, let meterKind, vehicle.energy.usesFuel {
            Section(String(localized: "Consommation de carburant")) {
                EmptyView().id("usage")
                switch Consumption.fuel(logbook.fuelFills(vehicleUID: vehicle.uid, kind: meterKind)) {
                case .success(let result):
                    let fuelUnits: FuelUnits = settings.fuelUnits
                    let volume: String = Fmt.volume(liters: result.totalQuantity, units: fuelUnits)
                    if meterKind == .distance {
                        let detail = String(localized: "Entre pleins complets, sur \(Fmt.distance(km: result.totalSpan, unit: unit)) et \(volume).")
                        if let mpg = fuelUnits.milesPerGallon(kilometers: result.totalSpan, liters: result.totalQuantity) {
                            // Miles par gallon (américain ou impérial selon le réglage).
                            metric("\(Fmt.number(mpg, decimals: 1)) \(Fmt.mpgLabel(fuelUnits))", detail: detail)
                        } else {
                            // Litres aux 100 km, ou aux 100 miles si le véhicule est suivi en miles.
                            let per100: Double = unit == .kilometers ? result.per100 : result.per100 * DistanceUnit.kilometersPerMile
                            metric("\(Fmt.number(per100, decimals: 1)) L/100 \(Fmt.unitLabel(unit))", detail: detail)
                        }
                    } else {
                        metric("\(Fmt.number(fuelUnits.volumeFromLiters(result.perUnit), decimals: 1)) \(Fmt.volumeLabel(fuelUnits))/h",
                               detail: String(localized: "Entre pleins complets, sur \(Fmt.hours(result.totalSpan)) et \(volume)."))
                    }
                case .failure(.needTwoComparable):
                    missing(String(localized: "Il manque deux pleins complets avec un relevé de compteur pour calculer la consommation."))
                case .failure(.inconsistentReadings):
                    missing(String(localized: "Les relevés des pleins ne progressent pas : vérifiez-les pour obtenir la consommation."))
                }
            }
        }
        if let logbook, vehicle.energy.usesCharging, vehicle.meterConfig.tracksDistance {
            Section {
                switch Consumption.charging(logbook.chargeSessions(vehicleUID: vehicle.uid)) {
                case .success(let result):
                    let per100: Double = unit == .kilometers ? result.per100 : result.per100 * DistanceUnit.kilometersPerMile
                    metric("\(Fmt.number(per100, decimals: 1)) kWh/100 \(Fmt.unitLabel(unit))",
                           detail: String(localized: "Sur \(Fmt.distance(km: result.totalSpan, unit: unit)) et \(Fmt.kWh(result.totalQuantity)) rechargés."))
                case .failure(.needTwoComparable):
                    missing(String(localized: "Il manque deux recharges avec un relevé de distance."))
                case .failure(.inconsistentReadings):
                    missing(String(localized: "Les relevés des recharges ne progressent pas : vérifiez-les."))
                }
            } header: {
                Text(unit == .kilometers ? "Énergie rechargée pour 100 km" : "Énergie rechargée pour 100 miles")
            } footer: {
                Text("C’est l’énergie remise dans la batterie d’après vos recharges, pas la consommation mesurée par le véhicule.")
            }
        }
        if let logbook, let meterKind {
            Section {
                let entries: [LedgerEntry] = logbook.ledgerEntries().filter { $0.vehicleID == vehicle.uid }
                switch UsageCostCalculator.compute(entries: entries, readings: logbook.coreReadings(vehicleUID: vehicle.uid), kind: meterKind, interval: interval) {
                case .success(let cost):
                    ForEach(cost.totals.sorted, id: \.currency) { money in
                        if let perUnit = cost.perUnit(money.currency) {
                            metric(usageText(perUnit: perUnit, currency: money.currency, kind: meterKind, unit: unit), detail: nil)
                        }
                    }
                    let window: [LedgerEntry] = entries.filter { $0.date >= cost.from && $0.date <= cost.to }
                    Text("Du \(Fmt.shortDay(cost.from)) au \(Fmt.shortDay(cost.to)), sur \(Fmt.meter(cost.span, kind: meterKind, unit: unit)). Postes inclus : \(includedCategories(window)).")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                case .failure(.needTwoReadings):
                    missing(String(localized: "Il manque deux relevés de compteur sur la période pour calculer le coût d’usage."))
                case .failure(.inconsistentReadings):
                    missing(String(localized: "Les relevés de la période ne progressent pas : le coût d’usage ne peut pas être calculé."))
                case .failure(.noExpense):
                    missing(String(localized: "Aucune dépense avec un montant entre le premier et le dernier relevé de la période."))
                }
            } header: {
                Text("Coût d’usage enregistré")
            } footer: {
                Text("Dépenses saisies entre le premier et le dernier relevé de la période, rapportées à la distance ou aux heures relevées. Le prix d’achat n’est pas compté.")
            }
        }
    }

    private func usageText(perUnit: Double, currency: String, kind: MeterKind, unit: DistanceUnit) -> String {
        func money(_ value: Double) -> String {
            Fmt.money(Money(minor: Currency.minor(from: Decimal(value), code: currency), currency: currency))
        }
        switch (kind, unit) {
        case (.hours, _): return String(localized: "\(money(perUnit)) par heure")
        case (.distance, .kilometers): return String(localized: "\(money(perUnit * 100)) pour 100 km")
        case (.distance, .miles): return String(localized: "\(money(perUnit * DistanceUnit.kilometersPerMile)) par mile")
        }
    }

    private func metric(_ value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(.title2, design: .rounded).weight(.bold)).numeric()
            if let detail { Text(detail).font(.footnote).numeric().foregroundStyle(Theme.textSecondary) }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func missing(_ text: String) -> some View {
        Label(text, systemImage: "info.circle").font(.subheadline).foregroundStyle(Theme.textSecondary)
    }
}
