import AppIntents
import Foundation

// Raccourcis iPhone : chacun ouvre le bon formulaire dans l'app. Rien n'est enregistré
// sans que l'utilisateur ne confirme dans le formulaire.

struct AddFuelIntent: AppIntent {
    static let title: LocalizedStringResource = "Ajouter un plein"
    static let description = IntentDescription("Ouvre le formulaire de plein du véhicule affiché.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.pendingAction = .addFuel
        return .result()
    }
}

struct AddChargeIntent: AppIntent {
    static let title: LocalizedStringResource = "Ajouter une recharge"
    static let description = IntentDescription("Ouvre le formulaire de recharge du véhicule affiché.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.pendingAction = .addCharge
        return .result()
    }
}

struct AddReadingIntent: AppIntent {
    static let title: LocalizedStringResource = "Ajouter un relevé"
    static let description = IntentDescription("Ouvre le formulaire de relevé de compteur du véhicule affiché.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.pendingAction = .addReading
        return .result()
    }
}

struct AddServiceIntent: AppIntent {
    static let title: LocalizedStringResource = "Ajouter un entretien"
    static let description = IntentDescription("Ouvre le formulaire d’entretien du véhicule affiché.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.pendingAction = .addService
        return .result()
    }
}

struct CarnetShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddFuelIntent(),
            phrases: ["Ajouter un plein dans \(.applicationName)", "Nouveau plein avec \(.applicationName)"],
            shortTitle: "Ajouter un plein", systemImageName: "fuelpump.fill")
        AppShortcut(
            intent: AddChargeIntent(),
            phrases: ["Ajouter une recharge dans \(.applicationName)", "Nouvelle recharge avec \(.applicationName)"],
            shortTitle: "Ajouter une recharge", systemImageName: "bolt.fill")
        AppShortcut(
            intent: AddReadingIntent(),
            phrases: ["Ajouter un relevé dans \(.applicationName)", "Nouveau relevé avec \(.applicationName)"],
            shortTitle: "Ajouter un relevé", systemImageName: "gauge.with.needle.fill")
        AppShortcut(
            intent: AddServiceIntent(),
            phrases: ["Ajouter un entretien dans \(.applicationName)", "Nouvel entretien avec \(.applicationName)"],
            shortTitle: "Ajouter un entretien", systemImageName: "wrench.and.screwdriver.fill")
    }
}
