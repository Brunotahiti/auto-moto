import SwiftData
import SwiftUI

@main
struct GaragoApp: App {
    @State private var environment: AppEnvironment
    @State private var toasts = ToastCenter()
    @State private var router = Router.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        _environment = State(initialValue: LaunchConfiguration.makeEnvironment())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .introVideo(settings: environment.settings)
                .environment(environment)
                .environment(environment.settings)
                .environment(environment.pro)
                .environment(toasts)
                .environment(router)
                .tint(Theme.accent)
                .onOpenURL { url in
                    // Ouverture depuis le widget : garago://vehicule/<identifiant>
                    guard url.scheme == "garago", url.host == "vehicule", let uid = UUID(uuidString: url.lastPathComponent) else { return }
                    environment.settings.selectedVehicleUID = uid
                    router.tab = .garage
                }
                .task {
                    environment.onDataChange = { [weak environment] in
                        if let environment { WidgetSync.update(environment) }
                    }
                    if environment.phase == .loading {
                        environment.open()
                        LaunchConfiguration.afterOpen(environment)
                    }
                    environment.pro.start()
                }
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active, environment.phase == .ready else { return }
                    // Retour au premier plan : droits relus (remboursement éventuel) et échéances réévaluées.
                    Task { await environment.pro.refreshEntitlements() }
                    environment.dataDidChange()
                }
        }
    }
}

/// Navigation demandée de l'extérieur (raccourcis, widget) ou entre onglets.
@MainActor
@Observable
final class Router {
    static let shared = Router()

    enum Tab: Hashable {
        case garage
        case maintenance
        case expenses
        case settings
    }

    enum QuickAction: String, Identifiable {
        case addReading
        case addService
        case addFuel
        case addCharge

        var id: String { rawValue }
    }

    var tab: Tab = .garage
    /// Formulaire à ouvrir dès que l'app est prête. L'utilisateur confirme toujours l'enregistrement.
    var pendingAction: QuickAction?
}
