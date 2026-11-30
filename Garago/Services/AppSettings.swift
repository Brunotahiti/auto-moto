import CarnetCore
import Foundation
import Observation

/// Réglages locaux de l'app (UserDefaults). Aucun réglage ne quitte l'appareil.
@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    var defaultCurrency: String { didSet { defaults.set(defaultCurrency, forKey: Keys.currency) } }
    var selectedVehicleUID: UUID? { didSet { defaults.set(selectedVehicleUID?.uuidString, forKey: Keys.selected) } }
    /// Véhicule actif choisi pour l'accès gratuit.
    var freeActiveVehicleUID: UUID? { didSet { defaults.set(freeActiveVehicleUID?.uuidString, forKey: Keys.freeActive) } }
    var hasRequestedNotifications: Bool { didSet { defaults.set(hasRequestedNotifications, forKey: Keys.askedNotifications) } }
    /// Unités de carburant (saisie et affichage). Les volumes restent stockés en litres.
    var fuelUnits: FuelUnits { didSet { defaults.set(fuelUnits.rawValue, forKey: Keys.fuelUnits) } }
    /// La vidéo d'introduction n'est montrée qu'au premier lancement.
    var hasSeenIntro: Bool { didSet { defaults.set(hasSeenIntro, forKey: Keys.seenIntro) } }

    private enum Keys {
        static let currency = "reglages.devise"
        static let selected = "reglages.vehiculeSelectionne"
        static let freeActive = "reglages.vehiculeActifGratuit"
        static let askedNotifications = "reglages.notificationsDemandees"
        static let seenIntro = "reglages.introVue"
        static let fuelUnits = "reglages.unitesCarburant"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.defaultCurrency = defaults.string(forKey: Keys.currency) ?? Self.localeCurrency()
        self.selectedVehicleUID = defaults.string(forKey: Keys.selected).flatMap(UUID.init(uuidString:))
        self.freeActiveVehicleUID = defaults.string(forKey: Keys.freeActive).flatMap(UUID.init(uuidString:))
        self.hasRequestedNotifications = defaults.bool(forKey: Keys.askedNotifications)
        self.hasSeenIntro = defaults.bool(forKey: Keys.seenIntro)
        self.fuelUnits = defaults.string(forKey: Keys.fuelUnits).flatMap(FuelUnits.init(rawValue:))
            ?? FuelUnits.suggested(regionCode: Locale.current.region?.identifier)
    }

    /// Devise proposée au premier lancement, d'après la région de l'appareil.
    static func localeCurrency(_ locale: Locale = .current) -> String {
        if let region = locale.region?.identifier, ["PF", "NC", "WF"].contains(region) { return "XPF" }
        return locale.currency?.identifier ?? "EUR"
    }

    var settingsDTO: LogbookSettingsDTO {
        LogbookSettingsDTO(defaultCurrency: defaultCurrency, selectedVehicleID: selectedVehicleUID, freeActiveVehicleID: freeActiveVehicleUID)
    }

    func apply(_ dto: LogbookSettingsDTO?) {
        guard let dto else {
            selectedVehicleUID = nil
            freeActiveVehicleUID = nil
            return
        }
        defaultCurrency = dto.defaultCurrency
        selectedVehicleUID = dto.selectedVehicleID
        freeActiveVehicleUID = dto.freeActiveVehicleID
    }
}
