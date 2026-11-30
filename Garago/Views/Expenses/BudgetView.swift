import CarnetCore
import Charts
import SwiftData
import SwiftUI

/// Budget annuel et coût de possession (Pro).
struct BudgetView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Bindable var vehicle: Vehicle

    @State private var year: Int = Calendar.current.component(.year, from: Date())
    @State private var budget = ""
    @State private var budgetCurrency = ""
    @State private var salePrice = ""
    @State private var saleCurrency = ""
    @State private var estimate = ""
    @State private var estimateCurrency = ""
    @State private var included: Set<ChartGroup> = Set(ChartGroup.allCases)
    @State private var selectedMonth: Int?
    @State private var loaded = false

    var body: some View {
        let _ = environment.changeCount
        let entries: [LedgerEntry] = (environment.logbook?.ledgerEntries() ?? []).filter { $0.vehicleID == vehicle.uid }
        List {
            budgetSection(entries)
            comparisonSection(entries)
            ownershipSection(entries)
        }
        .screenBackground()
        .navigationTitle(String(localized: "Budget et coût"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onDisappear(perform: persist)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        budgetCurrency = vehicle.budgetCurrency ?? settings.defaultCurrency
        budget = vehicle.annualBudgetMinor.map { AmountInput.text(minor: $0, currency: budgetCurrency) } ?? ""
        saleCurrency = vehicle.saleCurrency ?? vehicle.purchaseCurrency ?? settings.defaultCurrency
        salePrice = vehicle.salePriceMinor.map { AmountInput.text(minor: $0, currency: saleCurrency) } ?? ""
        estimateCurrency = vehicle.estimatedResaleCurrency ?? vehicle.purchaseCurrency ?? settings.defaultCurrency
        estimate = vehicle.estimatedResaleMinor.map { AmountInput.text(minor: $0, currency: estimateCurrency) } ?? ""
    }

    private func persist() {
        guard loaded else { return }
        vehicle.annualBudgetMinor = AmountInput.minor(from: budget, currency: budgetCurrency)
        vehicle.budgetCurrency = vehicle.annualBudgetMinor == nil ? nil : budgetCurrency
        vehicle.salePriceMinor = AmountInput.minor(from: salePrice, currency: saleCurrency)
        vehicle.saleCurrency = vehicle.salePriceMinor == nil ? nil : saleCurrency
        if vehicle.salePriceMinor != nil, vehicle.saleDate == nil { vehicle.saleDate = Date() }
        if vehicle.salePriceMinor == nil { vehicle.saleDate = nil }
        vehicle.estimatedResaleMinor = AmountInput.minor(from: estimate, currency: estimateCurrency)
        vehicle.estimatedResaleCurrency = vehicle.estimatedResaleMinor == nil ? nil : estimateCurrency
        environment.dataDidChange()
    }

    private var years: [Int] {
        let current: Int = Calendar.current.component(.year, from: Date())
        return Array((current - 4)...current).reversed()
    }

    // MARK: - Budget annuel

    @ViewBuilder
    private func budgetSection(_ entries: [LedgerEntry]) -> some View {
        Section {
            Picker(String(localized: "Année"), selection: $year) {
                ForEach(years, id: \.self) { Text(String($0)).tag($0) }
            }
            AmountField(title: String(localized: "Budget annuel"), text: $budget, currency: $budgetCurrency)
            if let minor = AmountInput.minor(from: budget, currency: budgetCurrency), minor > 0 {
                let status = BudgetCalculator.status(budget: Money(minor: minor, currency: budgetCurrency), year: year, entries: entries)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(Fmt.money(Money(minor: status.spentMinor, currency: budgetCurrency)))
                            .font(.system(.title2, design: .rounded).weight(.bold)).numeric()
                        Text("sur \(Fmt.money(status.budget))").font(.subheadline).numeric().foregroundStyle(Theme.textSecondary)
                    }
                    ProgressView(value: min(1, status.fraction)).tint(status.remainingMinor < 0 ? Theme.danger : Theme.accent)
                    Label(
                        status.remainingMinor >= 0
                            ? String(localized: "Reste \(Fmt.money(Money(minor: status.remainingMinor, currency: budgetCurrency)))")
                            : String(localized: "Budget dépassé de \(Fmt.money(Money(minor: -status.remainingMinor, currency: budgetCurrency)))"),
                        systemImage: status.remainingMinor >= 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(status.remainingMinor >= 0 ? Theme.success : Theme.danger)
                    if !status.otherCurrencies.isEmpty {
                        Text("Non comptées dans ce budget (autre devise) : \(status.otherCurrencies.map { Fmt.money($0) }.joined(separator: " · "))")
                            .font(.footnote).numeric().foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                monthChart(status)
            }
        } header: {
            Text("Budget annuel")
        } footer: {
            Text("Le budget se suit dans une seule devise. Les dépenses saisies dans une autre devise sont listées à part, sans conversion.")
        }
    }

    private func monthChart(_ status: BudgetStatus) -> some View {
        let currency: String = status.budget.currency
        let monthly: Double = NSDecimalNumber(decimal: Currency.decimal(minor: status.budget.minor, code: currency)).doubleValue / 12
        let focus: Int? = selectedMonth.flatMap { (1...12).contains($0) ? $0 : nil }
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            if let focus {
                Text("\(monthName(focus)) : \(Fmt.money(Money(minor: status.months[focus - 1].minor, currency: currency)))")
                    .font(.subheadline.weight(.semibold)).numeric()
            } else {
                Text("Dépenses par mois").font(.subheadline.weight(.semibold))
            }
            Chart {
                ForEach(status.months, id: \.month) { item in
                    BarMark(
                        x: .value(String(localized: "Mois"), item.month),
                        y: .value(String(localized: "Montant"), NSDecimalNumber(decimal: Currency.decimal(minor: item.minor, code: currency)).doubleValue),
                        width: .ratio(0.6))
                        .foregroundStyle(ChartPalette.magnitude)
                        .cornerRadius(3)
                        .opacity(focus == nil || focus == item.month ? 1 : 0.45)
                        .accessibilityLabel(monthName(item.month))
                        .accessibilityValue(Fmt.money(Money(minor: item.minor, currency: currency)))
                }
                RuleMark(y: .value(String(localized: "Budget mensuel"), monthly))
                    .foregroundStyle(Theme.textSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Budget ÷ 12").font(.caption2).foregroundStyle(Theme.textSecondary)
                    }
            }
            .chartXScale(domain: 0.5...12.5)
            .chartXAxis {
                AxisMarks(values: Array(1...12)) { value in
                    AxisValueLabel { if let month = value.as(Int.self) { Text(String(monthName(month).prefix(1))) } }
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine().foregroundStyle(ChartPalette.grid)
                    AxisValueLabel().foregroundStyle(Theme.textSecondary)
                }
            }
            .chartXSelection(value: $selectedMonth)
            .frame(height: 180)
        }
        .padding(.vertical, 4)
    }

    private func monthName(_ month: Int) -> String {
        let symbols: [String] = Calendar.current.standaloneMonthSymbols
        return (1...symbols.count).contains(month) ? symbols[month - 1].capitalizedFirst : ""
    }

    // MARK: - Comparaison

    @ViewBuilder
    private func comparisonSection(_ entries: [LedgerEntry]) -> some View {
        let calendar: Calendar = .current
        let current: [LedgerEntry] = entries.filter { calendar.component(.year, from: $0.date) == year }
        let previous: [LedgerEntry] = entries.filter { calendar.component(.year, from: $0.date) == year - 1 }
        let currencies: [String] = Ledger.totals(current + previous).sorted.map(\.currency)
        if !currencies.isEmpty {
            Section {
                ForEach(currencies, id: \.self) { currency in
                    Grid(alignment: .trailing, horizontalSpacing: Theme.Space.m, verticalSpacing: 6) {
                        GridRow {
                            Text(currency).font(.footnote.weight(.semibold)).gridColumnAlignment(.leading)
                            Text(String(year - 1)).font(.footnote).foregroundStyle(Theme.textSecondary)
                            Text(String(year)).font(.footnote).foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(ChartGroup.allCases) { group in
                            let before: Int = total(previous, group: group, currency: currency)
                            let now: Int = total(current, group: group, currency: currency)
                            if before != 0 || now != 0 {
                                GridRow {
                                    Text(group.label).font(.subheadline).gridColumnAlignment(.leading)
                                    Text(Fmt.money(Money(minor: before, currency: currency))).font(.subheadline).numeric().foregroundStyle(Theme.textSecondary)
                                    Text(Fmt.money(Money(minor: now, currency: currency))).font(.subheadline.weight(.semibold)).numeric()
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Par poste, \(String(year - 1)) et \(String(year))")
            }
        }
    }

    private func total(_ entries: [LedgerEntry], group: ChartGroup, currency: String) -> Int {
        entries.reduce(0) { sum, entry in
            guard let money = entry.money, money.currency == currency, ChartGroup(entry.category) == group else { return sum }
            return sum + money.minor
        }
    }

    // MARK: - Coût de possession

    @ViewBuilder
    private func ownershipSection(_ entries: [LedgerEntry]) -> some View {
        let kept: [LedgerEntry] = entries.filter { included.contains(ChartGroup($0.category)) }
        let sale: Money? = AmountInput.minor(from: salePrice, currency: saleCurrency).map { Money(minor: $0, currency: saleCurrency) }
        let estimated: Money? = AmountInput.minor(from: estimate, currency: estimateCurrency).map { Money(minor: $0, currency: estimateCurrency) }
        Section {
            if let purchase = vehicle.purchasePrice {
                LabeledContent(String(localized: "Prix d’achat")) { Text(Fmt.money(purchase)).numeric() }
            } else {
                Label(String(localized: "Renseignez le prix d’achat dans la fiche du véhicule pour l’inclure."), systemImage: "info.circle")
                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            ForEach(ChartGroup.allCases) { group in
                Toggle(group.label, isOn: Binding(
                    get: { included.contains(group) },
                    set: { isOn in if isOn { included.insert(group) } else { included.remove(group) } }))
            }
            AmountField(title: String(localized: "Prix de revente réel"), text: $salePrice, currency: $saleCurrency)
            let real = OwnershipCalculator.compute(purchase: vehicle.purchasePrice, expenses: kept, resale: sale, isScenario: false)
            resultRow(
                title: sale == nil ? String(localized: "Coût à ce jour") : String(localized: "Coût de possession"),
                totals: real.net)
        } header: {
            Text("Coût de possession")
        } footer: {
            Text("Prix d’achat + dépenses des postes retenus − prix de revente réel, par devise. Sans prix de revente, c’est le coût cumulé à ce jour.")
        }

        if sale == nil {
            Section {
                AmountField(title: String(localized: "Valeur de revente estimée"), text: $estimate, currency: $estimateCurrency)
                if let estimated {
                    let scenario = OwnershipCalculator.compute(purchase: vehicle.purchasePrice, expenses: kept, resale: estimated, isScenario: true)
                    resultRow(title: String(localized: "Coût si revente à ce prix"), totals: scenario.net)
                }
            } header: {
                Text("Scénario de revente")
            } footer: {
                Text("Estimation : ce scénario repose sur la valeur que vous saisissez. Ce n’est pas une cote ni une valeur garantie.")
            }
        }
    }

    private func resultRow(title: String, totals: MoneyTotals) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(Theme.textSecondary)
            Text(totals.isEmpty ? "—" : Fmt.totals(totals)).font(.system(.title3, design: .rounded).weight(.bold)).numeric()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Export CSV des dépenses et des relevés (Pro).
struct CSVExportView: View {
    @Environment(AppEnvironment.self) private var environment
    let vehicle: Vehicle
    let vehicles: [Vehicle]
    @State private var allVehicles = false
    @State private var includeExpenses = true
    @State private var includeReadings = true
    @State private var exported: ExportedFiles?
    @State private var failed = false

    struct ExportedFiles: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    var body: some View {
        List {
            Section {
                if vehicles.count > 1 {
                    Toggle(String(localized: "Tous mes véhicules"), isOn: $allVehicles)
                }
                Toggle(String(localized: "Dépenses"), isOn: $includeExpenses)
                Toggle(String(localized: "Relevés de compteur"), isOn: $includeReadings)
            } header: {
                Text(allVehicles ? String(localized: "Contenu") : vehicle.name)
            } footer: {
                Text("Fichiers CSV en UTF-8, séparateur point-virgule, dates au format AAAA-MM-JJ, montants avec un point décimal et une colonne devise. Les relevés donnent la valeur affichée et la valeur normalisée (km ou heures).")
            }
            Section {
                Button {
                    export()
                } label: {
                    Label(String(localized: "Exporter et partager"), systemImage: "square.and.arrow.up")
                }
                .disabled(!includeExpenses && !includeReadings)
            } footer: {
                Text("Ces fichiers contiennent vos dépenses et vos prestataires. Ils ne quittent l’app que si vous les partagez.")
            }
        }
        .screenBackground()
        .navigationTitle(String(localized: "Export CSV"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $exported) { files in
            ShareSheet(items: files.urls) {
                if let first = files.urls.first { try? FileManager.default.removeItem(at: first.deletingLastPathComponent()) }
            }
        }
        .alert(String(localized: "Export impossible"), isPresented: $failed) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text("Les fichiers n’ont pas pu être créés. Vérifiez l’espace libre de l’iPhone, puis réessayez.")
        }
    }

    private func export() {
        guard let logbook = environment.logbook else { return }
        let scope: Set<UUID> = allVehicles ? Set(vehicles.map(\.uid)) : [vehicle.uid]
        do {
            exported = ExportedFiles(urls: try CSVExport.write(logbook, vehicleUIDs: scope, includeExpenses: includeExpenses, includeReadings: includeReadings))
        } catch {
            failed = true
        }
    }
}

/// Estimation d'échéance (Pro) : toujours présentée comme une estimation, avec la date du dernier relevé.
struct ForecastLine: View {
    let forecast: DueForecast

    var body: some View {
        Label {
            Text("Estimation : entre le \(Fmt.shortDay(forecast.earliest)) et le \(Fmt.shortDay(forecast.latest)), d’après vos relevés (dernier relevé le \(Fmt.shortDay(forecast.lastReadingDate))).")
        } icon: {
            Image(systemName: "chart.line.uptrend.xyaxis")
        }
        .font(.caption)
        .foregroundStyle(Theme.textSecondary)
    }
}
