import CarnetCore
import Foundation
import SwiftData

/// Point d'échec provoqué, réservé aux tests de restauration.
enum RestoreFailurePoint {
    case afterExtraction
    case afterInsert
    case beforeSwitch
}

enum RestoreError: Error, Equatable {
    case provoked
    case countMismatch
    case logbookUnavailable
}

/// Sauvegarde et restauration du carnet (fichier unique `.garago`).
@MainActor
enum BackupService {
    static func appVersion() -> String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
    }

    static func fileName(now: Date = Date()) -> String {
        "Garago-\(CSVWriter.day(now)).\(BackupFormat.fileExtension)"
    }

    /// Écrit une sauvegarde complète dans un fichier temporaire, à partager puis à supprimer.
    static func export(_ environment: AppEnvironment, now: Date = Date()) throws -> URL {
        guard let logbook = environment.logbook, let generation = environment.generation else {
            throw RestoreError.logbookUnavailable
        }
        try logbook.save()
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination: URL = directory.appendingPathComponent(fileName(now: now))
        try BackupWriter.write(
            data: logbook.exportData(settings: environment.settings.settingsDTO), filesDirectory: generation.filesDirectory,
            to: destination, appVersion: appVersion(), now: now)
        try? (destination as NSURL).setResourceValue(URLFileProtection.complete, forKey: .fileProtectionKey)
        return destination
    }

    /// Copie le fichier choisi dans un dossier temporaire (accès sécurisé) puis l'ouvre et le vérifie.
    static func inspect(pickedURL: URL) throws -> BackupArchive {
        let scoped: Bool = pickedURL.startAccessingSecurityScopedResource()
        defer { if scoped { pickedURL.stopAccessingSecurityScopedResource() } }
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let local: URL = directory.appendingPathComponent("sauvegarde.\(BackupFormat.fileExtension)")
        do {
            try FileManager.default.copyItem(at: pickedURL, to: local)
            return try BackupArchive.open(local)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    static func discardTemporary(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    /// Remplace le carnet local par le contenu de la sauvegarde.
    ///
    /// Le carnet restauré est entièrement préparé et relu dans un emplacement à part.
    /// Le carnet en service n'est remplacé qu'à la toute fin, par une bascule atomique.
    /// Tout échec avant la bascule laisse le carnet antérieur intact.
    static func restore(_ archive: BackupArchive, into environment: AppEnvironment, failAt: RestoreFailurePoint? = nil) throws {
        let preparation: StoreGeneration = try environment.location.makePreparation()
        do {
            try archive.extractFiles(to: preparation.filesDirectory)
            if failAt == .afterExtraction { throw RestoreError.provoked }

            try autoreleasepool {
                let container: ModelContainer = try AppEnvironment.makeContainer(at: preparation.storeURL)
                let logbook = Logbook(context: container.mainContext, files: AttachmentStore(directory: preparation.filesDirectory))
                logbook.insert(archive.data)
                try container.mainContext.save()
                if failAt == .afterInsert { throw RestoreError.provoked }

                // Relecture : le carnet préparé doit contenir exactement ce que la sauvegarde annonce.
                let reread: LogbookData = logbook.exportData(settings: nil)
                guard reread.counts == archive.data.counts else { throw RestoreError.countMismatch }
                for name in archive.data.referencedFiles {
                    guard FileManager.default.fileExists(atPath: preparation.filesDirectory.appendingPathComponent(name).path) else {
                        throw BackupError.missingFile(name)
                    }
                }
            }
            if failAt == .beforeSwitch { throw RestoreError.provoked }
            try environment.install(preparation, settings: archive.data.settings)
        } catch {
            environment.location.discard(preparation)
            throw error
        }
    }

    /// Message compréhensible pour une erreur de sauvegarde ou de restauration.
    static func message(for error: Error) -> String {
        switch error as? BackupError {
        case .notABackup:
            return String(localized: "Ce fichier n’est pas une sauvegarde de Garago.")
        case .unsupportedVersion:
            return String(localized: "Cette sauvegarde vient d’une version plus récente de l’app. Mettez l’app à jour, puis réessayez.")
        case .tooLarge:
            return String(localized: "Cette sauvegarde dépasse la taille maximale acceptée.")
        case .truncated, .corrupted, .missingFile:
            return String(localized: "Cette sauvegarde est incomplète ou endommagée. Votre carnet actuel n’a pas été modifié.")
        case .invalidContent:
            return String(localized: "Le contenu de cette sauvegarde est incohérent. Votre carnet actuel n’a pas été modifié.")
        case .cancelled:
            return String(localized: "Opération annulée.")
        case nil:
            return String(localized: "L’opération a échoué. Votre carnet actuel n’a pas été modifié.")
        }
    }
}
