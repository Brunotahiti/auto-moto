import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        switch environment.phase {
        case .loading:
            ZStack {
                Theme.background.ignoresSafeArea()
                ProgressView(String(localized: "Ouverture du carnet…"))
            }
        case .failed:
            StorageErrorView()
        case .ready:
            if let container = environment.container {
                MainTabs()
                    .modelContainer(container)
                    .id(environment.revision)
                    .toastHost()
            } else {
                StorageErrorView()
            }
        }
    }
}

/// Erreur récupérable à l'ouverture : rien n'est réinitialisé sans l'accord de l'utilisateur.
struct StorageErrorView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var confirmFresh = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Theme.Space.l) {
                EmptyState(
                    symbol: "externaldrive.badge.exclamationmark",
                    title: String(localized: "Le carnet n’a pas pu être ouvert"),
                    message: String(localized: "Vos données n’ont pas été modifiées. Vérifiez l’espace libre de l’iPhone, puis réessayez."),
                    actionTitle: String(localized: "Réessayer"),
                    action: { environment.open() })
                Button(String(localized: "Démarrer un carnet vide")) { confirmFresh = true }
                    .buttonStyle(.secondary)
                    .frame(maxWidth: 320)
            }
            .padding()
        }
        .confirmationDialog(
            String(localized: "Démarrer un carnet vide ?"), isPresented: $confirmFresh, titleVisibility: .visible
        ) {
            Button(String(localized: "Démarrer un carnet vide"), role: .destructive) { environment.startFreshAfterFailure() }
            Button(String(localized: "Annuler"), role: .cancel) {}
        } message: {
            Text("Le carnet actuel est conservé sur l’iPhone mais ne sera plus affiché. Vous pourrez ensuite restaurer une sauvegarde.")
        }
    }
}

struct MainTabs: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(Router.self) private var router
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            GarageView()
                .tabItem { Label(String(localized: "Garage"), systemImage: "car.fill") }
                .tag(Router.Tab.garage)
            MaintenanceView()
                .tabItem { Label(String(localized: "Entretien"), systemImage: "wrench.and.screwdriver.fill") }
                .tag(Router.Tab.maintenance)
            ExpensesView()
                .tabItem { Label(String(localized: "Dépenses"), systemImage: "chart.bar.fill") }
                .tag(Router.Tab.expenses)
            SettingsView()
                .tabItem { Label(String(localized: "Réglages"), systemImage: "gearshape.fill") }
                .tag(Router.Tab.settings)
        }
        .onAppear {
            switch LaunchConfiguration.screen {
            case "entretien", "rappels": router.tab = .maintenance
            case "depenses", "analyse", "cout": router.tab = .expenses
            case "reglages": router.tab = .settings
            default: break
            }
        }
        .sheet(isPresented: mustChoose) {
            ChooseActiveVehicleView(vehicles: vehicles)
                .interactiveDismissDisabled()
        }
    }

    /// Après un remboursement ou une révocation, avec plusieurs véhicules : choix du véhicule actif.
    private var mustChoose: Binding<Bool> {
        Binding(
            get: { environment.pro.entitlementsChecked && environment.mustChooseActiveVehicle(vehicles) },
            set: { _ in })
    }
}

/// Choix du véhicule actif de l'accès gratuit. Les autres véhicules restent consultables
/// et sauvegardables ; aucune donnée n'est supprimée.
struct ChooseActiveVehicleView: View {
    @Environment(AppEnvironment.self) private var environment
    var vehicles: [Vehicle]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(vehicles, id: \.uid) { vehicle in
                        Button {
                            environment.settings.freeActiveVehicleUID = vehicle.uid
                            environment.settings.selectedVehicleUID = vehicle.uid
                        } label: {
                            HStack(spacing: Theme.Space.m) {
                                VehicleAvatar(vehicle: vehicle, size: 44)
                                VStack(alignment: .leading) {
                                    Text(vehicle.name).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                                    Text(vehicle.kind.shortLabel).font(.footnote).foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Véhicule actif")
                } footer: {
                    Text("Sans l’offre Pro, un seul véhicule est modifiable. Vos autres véhicules restent consultables et figurent dans vos sauvegardes. Rien n’est supprimé.")
                }
            }
            .navigationTitle(String(localized: "Choisir un véhicule"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
