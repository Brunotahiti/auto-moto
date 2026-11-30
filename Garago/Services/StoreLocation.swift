import Foundation

/// Un emplacement complet du carnet : la base SwiftData et le dossier des pièces jointes.
struct StoreGeneration: Equatable {
    let directory: URL

    var name: String { directory.lastPathComponent }
    var storeURL: URL { directory.appendingPathComponent("carnet.store") }
    var filesDirectory: URL { directory.appendingPathComponent("pieces", isDirectory: true) }
}

enum StoreLocationError: Error, Equatable {
    /// Le pointeur désigne un dossier qui n'existe plus.
    case activeMissing(String)
}

/// Gère l'emplacement du carnet sur le disque et la bascule lors d'une restauration.
///
///     Application Support/Carnet/
///         actif.json            {"active": "carnet-<uuid>"}
///         carnet-<uuid>/        le carnet en service (base + pièces)
///         preparation-<uuid>/   une restauration en cours de préparation
///         conserve-…/           un carnet mis de côté après une erreur d'ouverture
///
/// Stratégie de bascule : une restauration est entièrement préparée et vérifiée dans
/// `preparation-…`, sans toucher au carnet en service. Le point de non-retour est
/// l'écriture atomique de `actif.json`. Avant ce point, un échec ou une fermeture de
/// l'app laisse le carnet antérieur intact ; les dossiers non référencés sont nettoyés
/// au lancement suivant.
struct StoreLocation {
    let root: URL
    private let fileManager = FileManager.default

    private static let activePrefix = "carnet-"
    private static let preparationPrefix = "preparation-"
    private static let keptPrefix = "conserve-"

    static var standard: StoreLocation {
        let base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return StoreLocation(root: base.appendingPathComponent("Carnet", isDirectory: true))
    }

    private var pointerURL: URL { root.appendingPathComponent("actif.json") }

    private struct Pointer: Codable {
        var active: String
    }

    private func readPointer() -> String? {
        guard let data = try? Data(contentsOf: pointerURL),
              let pointer = try? JSONDecoder().decode(Pointer.self, from: data),
              pointer.active.hasPrefix(Self.activePrefix), !pointer.active.contains("/"), !pointer.active.contains("..") else {
            return nil
        }
        return pointer.active
    }

    private func writePointer(_ name: String) throws {
        let data: Data = try JSONEncoder().encode(Pointer(active: name))
        try data.write(to: pointerURL, options: [.atomic])
    }

    private func directories(prefix: String) -> [URL] {
        let contents: [URL] = (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return contents.filter { $0.lastPathComponent.hasPrefix(prefix) && $0.hasDirectoryPath }
    }

    private func prepare(_ generation: StoreGeneration) throws {
        try fileManager.createDirectory(at: generation.filesDirectory, withIntermediateDirectories: true)
        // Protection des données : la base garde la protection iOS par défaut (accessible après le
        // premier déverrouillage) ; chaque pièce jointe est protégée individuellement à l'écriture
        // (lisible seulement iPhone déverrouillé), voir `AttachmentStore`.
    }

    /// Le carnet en service. Créé s'il n'existe encore aucun carnet. Ne supprime et ne
    /// réinitialise jamais rien : un pointeur perdu est reconstruit à partir du carnet le plus récent.
    func activeGeneration() throws -> StoreGeneration {
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        if let name = readPointer() {
            let generation = StoreGeneration(directory: root.appendingPathComponent(name, isDirectory: true))
            guard fileManager.fileExists(atPath: generation.directory.path) else {
                throw StoreLocationError.activeMissing(name)
            }
            try prepare(generation)
            return generation
        }
        let existing: [URL] = directories(prefix: Self.activePrefix).sorted { a, b in
            modificationDate(a) > modificationDate(b)
        }
        if let latest = existing.first {
            let generation = StoreGeneration(directory: latest)
            try prepare(generation)
            try writePointer(generation.name)
            return generation
        }
        let generation = StoreGeneration(directory: root.appendingPathComponent(Self.activePrefix + UUID().uuidString, isDirectory: true))
        try prepare(generation)
        try writePointer(generation.name)
        return generation
    }

    private func modificationDate(_ directory: URL) -> Date {
        let store: URL = directory.appendingPathComponent("carnet.store")
        let values = try? (fileManager.fileExists(atPath: store.path) ? store : directory).resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate ?? .distantPast
    }

    /// Un emplacement vide pour préparer une restauration ou un nouveau carnet.
    func makePreparation() throws -> StoreGeneration {
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let generation = StoreGeneration(directory: root.appendingPathComponent(Self.preparationPrefix + UUID().uuidString, isDirectory: true))
        try prepare(generation)
        return generation
    }

    /// Met en service un emplacement préparé. Le carnet précédent est supprimé ensuite ;
    /// si cette suppression échoue, elle sera refaite au prochain lancement.
    @discardableResult
    func promote(_ preparation: StoreGeneration) throws -> StoreGeneration {
        let previous: String? = readPointer()
        let target = StoreGeneration(directory: root.appendingPathComponent(
            Self.activePrefix + preparation.name.dropFirst(Self.preparationPrefix.count), isDirectory: true))
        try fileManager.moveItem(at: preparation.directory, to: target.directory)
        do {
            try writePointer(target.name)
        } catch {
            // Le pointeur n'a pas changé : on retire le carnet préparé, l'ancien reste en service.
            try? fileManager.removeItem(at: target.directory)
            throw error
        }
        if let previous, previous != target.name {
            try? fileManager.removeItem(at: root.appendingPathComponent(previous, isDirectory: true))
        }
        return target
    }

    func discard(_ generation: StoreGeneration) {
        try? fileManager.removeItem(at: generation.directory)
    }

    /// Supprime les préparations abandonnées et les carnets remplacés. N'agit que si le
    /// pointeur est lisible et désigne un carnet présent.
    func cleanOrphans() {
        guard let active = readPointer(),
              fileManager.fileExists(atPath: root.appendingPathComponent(active).path) else { return }
        for directory in directories(prefix: Self.preparationPrefix) {
            try? fileManager.removeItem(at: directory)
        }
        for directory in directories(prefix: Self.activePrefix) where directory.lastPathComponent != active {
            try? fileManager.removeItem(at: directory)
        }
    }

    /// À la demande explicite de l'utilisateur, après une erreur d'ouverture : met le carnet
    /// illisible de côté (sans le supprimer) et démarre un carnet vide.
    func setAsideAndStartFresh() throws -> StoreGeneration {
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        if let active = readPointer() {
            let source: URL = root.appendingPathComponent(active, isDirectory: true)
            if fileManager.fileExists(atPath: source.path) {
                try fileManager.moveItem(at: source, to: root.appendingPathComponent(Self.keptPrefix + active, isDirectory: true))
            }
        }
        let generation = StoreGeneration(directory: root.appendingPathComponent(Self.activePrefix + UUID().uuidString, isDirectory: true))
        try prepare(generation)
        try writePointer(generation.name)
        return generation
    }
}
