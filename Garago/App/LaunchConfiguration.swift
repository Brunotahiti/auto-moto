import Foundation

/// Configuration de lancement. En version de débogage, des arguments permettent de lancer
/// l'app sur un carnet de démonstration séparé (captures d'écran, tests d'interface) :
///
///     -demo oui         carnet fictif dans un dossier temporaire, jamais le carnet réel
///     -demo vide        carnet temporaire vide (tests d'interface du premier démarrage)
///     -simulerPro oui   droit Pro simulé (réservé aux tests) ; « non » pour le forcer à gratuit
///     -ecran <nom>      ouvre directement un écran pour les captures
///     -intro oui        rejoue la vidéo d'introduction (masquée sinon en démonstration et en test)
///
/// En version publiée, ces arguments sont ignorés.
@MainActor
enum LaunchConfiguration {
    static func argument(_ name: String) -> String? {
        #if DEBUG
        let arguments: [String] = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-" + name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
        #else
        return nil
        #endif
    }

    static var isDemo: Bool { argument("demo") == "oui" }
    /// Carnet temporaire vide : pour les tests d'interface du premier démarrage.
    static var isEmptySandbox: Bool { argument("demo") == "vide" }

    /// Écran à ouvrir directement (captures d'écran), en version de débogage uniquement.
    static var screen: String? { argument("ecran") }

    /// La vidéo d'introduction ne se joue ni pendant les tests, ni sur le carnet de démonstration.
    static var allowsIntro: Bool {
        #if DEBUG
        if argument("intro") == "oui" { return true }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || isDemo || isEmptySandbox { return false }
        #endif
        return true
    }

    static func makeEnvironment() -> AppEnvironment {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            // Tests unitaires : l'app hôte travaille sur un carnet temporaire, jamais sur le carnet réel.
            let root: URL = FileManager.default.temporaryDirectory.appendingPathComponent("CarnetTests-\(UUID().uuidString)", isDirectory: true)
            let defaults: UserDefaults = UserDefaults(suiteName: "tests.garago.hote") ?? .standard
            return AppEnvironment(location: StoreLocation(root: root), settings: AppSettings(defaults: defaults), pro: ProStore(defaults: defaults, simulated: false))
        }
        if isDemo || isEmptySandbox {
            let root: URL = FileManager.default.temporaryDirectory.appendingPathComponent("CarnetDemo", isDirectory: true)
            try? FileManager.default.removeItem(at: root)
            let suite: String = "demo.garago"
            UserDefaults().removePersistentDomain(forName: suite)
            let defaults: UserDefaults = UserDefaults(suiteName: suite) ?? .standard
            let simulated: Bool? = argument("simulerPro").map { $0 == "oui" }
            return AppEnvironment(
                location: StoreLocation(root: root), settings: AppSettings(defaults: defaults),
                pro: ProStore(defaults: defaults, simulated: simulated ?? !isEmptySandbox))
        }
        if let simulated = argument("simulerPro") {
            return AppEnvironment(pro: ProStore(simulated: simulated == "oui"))
        }
        #endif
        return AppEnvironment()
    }

    static func afterOpen(_ environment: AppEnvironment) {
        #if DEBUG
        if isDemo { DemoData.seed(into: environment) }
        #endif
    }
}
