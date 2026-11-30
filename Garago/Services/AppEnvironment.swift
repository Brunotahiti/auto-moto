import CarnetCore
import Foundation
import Observation
import SwiftData

/// État global de l'app : le carnet ouvert, les réglages, l'achat Pro.
@MainActor
@Observable
final class AppEnvironment {
    enum Phase: Equatable {
        case loading
        case ready
        /// Le carnet n'a pas pu être ouvert. Rien n'est réinitialisé automatiquement.
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var container: ModelContainer?
    private(set) var generation: StoreGeneration?
    /// Change quand le carnet est remplacé (restauration, suppression) : les écrans se reconstruisent.
    private(set) var revision = 0
    /// Change à chaque écriture : les écrans qui calculent hors `@Query` se rafraîchissent.
    private(set) var changeCount = 0

    let settings: AppSettings
    let pro: ProStore
    let location: StoreLocation
    @ObservationIgnored var scheduler = ReminderScheduler()
    @ObservationIgnored var onDataChange: (() -> Void)?

    init(location: StoreLocation = .standard, settings: AppSettings? = nil, pro: ProStore? = nil) {
        self.location = location
        self.settings = settings ?? AppSettings()
        self.pro = pro ?? ProStore()
    }

    static func makeContainer(at url: URL) throws -> ModelContainer {
        let schema = Schema(versionedSchema: CarnetSchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, url: url)
        return try ModelContainer(for: schema, migrationPlan: CarnetMigrationPlan.self, configurations: [configuration])
    }

    /// Ouvre le carnet. En cas d'échec, l'app affiche une erreur récupérable.
    func open() {
        do {
            let active: StoreGeneration = try location.activeGeneration()
            container = try Self.makeContainer(at: active.storeURL)
            generation = active
            phase = .ready
            location.cleanOrphans()
            dataDidChange()
        } catch {
            container = nil
            generation = nil
            phase = .failed
        }
    }

    /// Choix explicite de l'utilisateur après une erreur : le carnet illisible est mis de côté
    /// (conservé sur l'appareil), un carnet vide démarre.
    func startFreshAfterFailure() {
        do {
            _ = try location.setAsideAndStartFresh()
            open()
        } catch {
            phase = .failed
        }
    }

    var files: AttachmentStore {
        AttachmentStore(directory: generation?.filesDirectory ?? FileManager.default.temporaryDirectory)
    }

    var logbook: Logbook? {
        guard let container else { return nil }
        return Logbook(context: container.mainContext, files: files)
    }

    /// À appeler après chaque modification : enregistre, replanifie les rappels, met à jour le widget.
    func dataDidChange() {
        guard let logbook else { return }
        try? logbook.save()
        changeCount += 1
        let notices: [ReminderNotice] = logbook.notices()
        let scheduler: ReminderScheduler = scheduler
        Task { await scheduler.sync(notices) }
        onDataChange?()
    }

    /// Met en service un carnet préparé (restauration ou carnet vide).
    func install(_ preparation: StoreGeneration, settings restored: LogbookSettingsDTO?) throws {
        let active: StoreGeneration = try location.promote(preparation)
        container = try Self.makeContainer(at: active.storeURL)
        generation = active
        settings.apply(restored)
        revision += 1
        phase = .ready
        dataDidChange()
    }

    /// Supprime tout le carnet local, après confirmation de l'utilisateur.
    func eraseLogbook() throws {
        let empty: StoreGeneration = try location.makePreparation()
        do {
            _ = try Self.makeContainer(at: empty.storeURL)
            try install(empty, settings: nil)
        } catch {
            location.discard(empty)
            throw error
        }
    }

    // MARK: - Accès gratuit / Pro

    /// Véhicules modifiables. Sans Pro, un seul : les autres restent consultables.
    func activeVehicleUIDs(_ vehicles: [Vehicle]) -> Set<UUID> {
        AccessPolicy.activeVehicles(all: vehicles.map(\.uid), chosenFree: settings.freeActiveVehicleUID, isPro: pro.isPro)
    }

    func canEdit(_ vehicle: Vehicle, among vehicles: [Vehicle]) -> Bool {
        activeVehicleUIDs(vehicles).contains(vehicle.uid)
    }

    func mustChooseActiveVehicle(_ vehicles: [Vehicle]) -> Bool {
        AccessPolicy.mustChooseActiveVehicle(all: vehicles.map(\.uid), chosenFree: settings.freeActiveVehicleUID, isPro: pro.isPro)
    }

    /// Véhicule affiché : celui choisi, sinon le véhicule actif, sinon le premier.
    func displayedVehicle(_ vehicles: [Vehicle]) -> Vehicle? {
        if let chosen = vehicles.first(where: { $0.uid == settings.selectedVehicleUID }) { return chosen }
        let active: Set<UUID> = activeVehicleUIDs(vehicles)
        return vehicles.first { active.contains($0.uid) } ?? vehicles.first
    }
}
