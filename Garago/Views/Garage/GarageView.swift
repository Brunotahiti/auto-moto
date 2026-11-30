import CarnetCore
import SwiftData
import SwiftUI

/// Feuilles ouvertes depuis le Garage.
enum GarageSheet: Identifiable {
    case addVehicle
    case editVehicle(Vehicle)
    case afterVehicle(Vehicle)
    case reading(Vehicle)
    case service(Vehicle)
    case fuel(Vehicle)
    case charge(Vehicle)
    case expense(Vehicle)
    case scan(Vehicle)
    case reminder(Vehicle, Reminder?)
    case paywall(ProFeature)

    var id: String {
        switch self {
        case .addVehicle: return "addVehicle"
        case .editVehicle(let v): return "edit-\(v.uid)"
        case .afterVehicle(let v): return "after-\(v.uid)"
        case .reading(let v): return "reading-\(v.uid)"
        case .service(let v): return "service-\(v.uid)"
        case .fuel(let v): return "fuel-\(v.uid)"
        case .charge(let v): return "charge-\(v.uid)"
        case .expense(let v): return "expense-\(v.uid)"
        case .scan(let v): return "scan-\(v.uid)"
        case .reminder(let v, let r): return "reminder-\(v.uid)-\(r?.uid.uuidString ?? "new")"
        case .paywall(let feature): return "paywall-\(feature.rawValue)"
        }
    }
}

struct GarageView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppSettings.self) private var settings
    @Environment(ProStore.self) private var pro
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @State private var sheet: GarageSheet?
    @State private var debugDestination: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.l) {
                    if let vehicle = environment.displayedVehicle(vehicles) {
                        if vehicles.count > 1 { selector(current: vehicle) }
                        VehicleDashboard(vehicle: vehicle, canEdit: environment.canEdit(vehicle, among: vehicles), sheet: $sheet)
                            .id(vehicle.uid)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
                    } else {
                        emptyGarage
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xl)
            }
            .background(GarageBackdrop())
            .navigationTitle(String(localized: "Mon garage"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { addVehicle() } label: { Image(systemName: "plus") }
                        .accessibilityLabel(String(localized: "Ajouter un véhicule"))
                }
            }
            .sheet(item: $sheet) { item in sheetContent(item) }
            .onChange(of: router.pendingAction, initial: true) { _, action in open(action) }
            .navigationDestination(item: $debugDestination) { name in
                if let vehicle = environment.displayedVehicle(vehicles) {
                    switch name {
                    case "dossier", "apercu": ResaleDossierView(vehicle: vehicle)
                    case "inspection-detail":
                        if let first = environment.logbook?.fetch(Inspection.self).first { InspectionDetailView(inspection: first) }
                    case "documents": DocumentsView(vehicle: vehicle, canEdit: true)
                    case "releves": ReadingsView(vehicle: vehicle, canEdit: true)
                    default: InspectionsView()
                    }
                }
            }
            .task {
                guard let screen = LaunchConfiguration.screen, let vehicle = environment.displayedVehicle(vehicles) else { return }
                switch screen {
                case "achat": sheet = .paywall(.scan)
                case "scan": sheet = .scan(vehicles.first { $0.kind == .scooter } ?? vehicle)
                case "vehicule": sheet = .addVehicle
                case "service": sheet = .service(vehicle)
                case "dossier", "apercu", "documents", "releves", "inspection", "inspection-detail": debugDestination = screen
                default: break
                }
            }
        }
    }

    private func addVehicle() {
        if AccessPolicy.canAddVehicle(existingCount: vehicles.count, isPro: pro.isPro) {
            sheet = .addVehicle
        } else {
            sheet = .paywall(.multipleVehicles)
        }
    }

    /// Ouvre le formulaire demandé par un raccourci ou le widget.
    private func open(_ action: Router.QuickAction?) {
        guard let action, let vehicle = environment.displayedVehicle(vehicles),
              environment.canEdit(vehicle, among: vehicles) else { return }
        router.pendingAction = nil
        router.tab = .garage
        switch action {
        case .addReading: sheet = .reading(vehicle)
        case .addService: sheet = .service(vehicle)
        case .addFuel: sheet = .fuel(vehicle)
        case .addCharge: sheet = .charge(vehicle)
        }
    }

    private var emptyGarage: some View {
        VStack(spacing: Theme.Space.l) {
            EmptyState(
                symbol: "car.2.fill", illustration: Illustration.garage,
                title: String(localized: "Votre garage est vide"),
                message: String(localized: "Ajoutez votre premier véhicule : voiture, moto, scooter, bateau, remorque… Le type et un nom suffisent pour commencer."),
                actionTitle: String(localized: "Ajouter un véhicule"),
                action: { sheet = .addVehicle })
                .card()
            NavigationLink {
                InspectionsView()
            } label: {
                HStack(spacing: Theme.Space.m) {
                    Image(Illustration.checklist).resizable().scaledToFit().frame(width: 56, height: 44).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Vous achetez d’occasion ?").font(.body.weight(.medium)).foregroundStyle(Theme.text)
                        Text("Préparez votre visite avec une liste de vérification.").font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                }
                .card()
            }
            .buttonStyle(.plain)
        }
        .padding(.top, Theme.Space.l)
    }

    /// Sélecteur de véhicule : un aperçu visuel par véhicule, lisible par VoiceOver.
    private func selector(current: Vehicle) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(vehicles, id: \.uid) { vehicle in
                    let selected: Bool = vehicle.uid == current.uid
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
                            settings.selectedVehicleUID = vehicle.uid
                        }
                    } label: {
                        HStack(spacing: Theme.Space.s) {
                            VehicleAvatar(vehicle: vehicle, size: 34)
                            Text(vehicle.name)
                                .font(.subheadline.weight(selected ? .semibold : .regular))
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, Theme.Space.m)
                        .frame(minHeight: 46)
                        .background(selected ? Theme.accent.opacity(0.14) : Theme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(selected ? Theme.accent : Theme.separator, lineWidth: selected ? 1.5 : 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(vehicle.name), \(vehicle.kind.shortLabel)")
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private func sheetContent(_ item: GarageSheet) -> some View {
        switch item {
        case .addVehicle:
            VehicleEditor(vehicle: nil) { created in
                settings.selectedVehicleUID = created.uid
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { sheet = .afterVehicle(created) }
            }
        case .editVehicle(let vehicle):
            VehicleEditor(vehicle: vehicle, onSaved: { _ in })
        case .afterVehicle(let vehicle):
            AfterVehicleSuggestion(vehicle: vehicle) { next in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { sheet = next }
            }
            .presentationDetents([.medium])
        case .reading(let vehicle):
            ReadingEditor(vehicle: vehicle, reading: nil)
        case .service(let vehicle):
            ServiceEditor(vehicle: vehicle, service: nil)
        case .fuel(let vehicle):
            FuelEditor(vehicle: vehicle, fuel: nil)
        case .charge(let vehicle):
            ChargeEditor(vehicle: vehicle, charge: nil)
        case .expense(let vehicle):
            ExpenseEditor(vehicle: vehicle, expense: nil)
        case .scan(let vehicle):
            ScanFlowView(vehicle: vehicle)
        case .reminder(let vehicle, let reminder):
            ReminderEditor(vehicle: vehicle, reminder: reminder)
        case .paywall(let feature):
            PaywallView(feature: feature)
        }
    }
}

/// Suggestion après la création d'un véhicule. L'utilisateur peut la quitter.
struct AfterVehicleSuggestion: View {
    @Environment(\.dismiss) private var dismiss
    var vehicle: Vehicle
    var onChoose: (GarageSheet) -> Void

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Image(vehicle.kind.illustration).resizable().scaledToFit().frame(maxHeight: 120).accessibilityHidden(true)
            Text("\(vehicle.name) est dans votre garage")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Vous pouvez commencer son carnet maintenant, ou plus tard.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            VStack(spacing: Theme.Space.s) {
                if vehicle.meterConfig != .none {
                    Button {
                        dismiss()
                        onChoose(.reading(vehicle))
                    } label: {
                        Label(String(localized: "Ajouter un premier relevé"), systemImage: "gauge.with.needle.fill")
                    }
                    .buttonStyle(.primary)
                }
                Button {
                    dismiss()
                    onChoose(.service(vehicle))
                } label: {
                    Label(String(localized: "Ajouter un entretien"), systemImage: "wrench.and.screwdriver.fill")
                }
                .buttonStyle(.secondary)
                Button(String(localized: "Plus tard")) { dismiss() }
                    .frame(minHeight: 44)
            }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

/// Fond de l'écran Garage : un halo bleu pétrole discret en haut, pour donner de la profondeur.
struct GarageBackdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            Theme.background
            LinearGradient(colors: [Theme.accent.opacity(0.16), Theme.accent.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 340)
        }
        .ignoresSafeArea()
    }
}
