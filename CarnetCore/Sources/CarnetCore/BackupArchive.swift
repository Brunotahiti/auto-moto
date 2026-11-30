import CryptoKit
import Foundation

/// Un fichier contenu dans la sauvegarde.
public struct BackupFileEntry: Codable, Equatable, Sendable {
    public var name: String
    public var byteCount: Int
    public var sha256: String
}

/// En-tête d'une sauvegarde : ce qu'elle contient, sans avoir à tout lire.
public struct BackupManifest: Codable, Equatable, Sendable {
    public var format: String
    public var formatVersion: Int
    public var appVersion: String
    public var createdAt: Date
    public var counts: [String: Int]
    public var dataByteCount: Int
    public var dataSHA256: String
    public var files: [BackupFileEntry]
}

public enum BackupError: Error, Equatable, Sendable {
    case notABackup
    case unsupportedVersion(Int)
    case tooLarge
    case truncated
    case corrupted(String)
    case invalidContent(String)
    case missingFile(String)
    case cancelled
}

/// Limites appliquées à l'écriture et à la lecture d'une sauvegarde.
public struct BackupLimits: Sendable {
    public var maxHeaderBytes = 8 * 1024 * 1024
    public var maxDataBytes = 64 * 1024 * 1024
    public var maxFileBytes = 40 * 1024 * 1024
    public var maxFiles = 5_000
    public var maxTotalBytes: Int64 = 2 * 1024 * 1024 * 1024
    public var maxRecords = 200_000

    public init() {}
    public static let standard = BackupLimits()
}

/// Format de sauvegarde : un fichier unique.
///
///     8 octets   signature « MCVBAK01 »
///     4 octets   longueur de l'en-tête (entier non signé, gros-boutiste)
///     n octets   en-tête JSON (`BackupManifest`)
///     d octets   données JSON (`LogbookData`), `d` = `dataByteCount`
///     ...        fichiers joints, bout à bout, dans l'ordre de `files`
public enum BackupFormat {
    public static let signature = Data("MCVBAK01".utf8)
    public static let identifier = "com.manaprocess.garago.backup"
    public static let currentVersion = 1
    public static let fileExtension = "garago"

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        // Dates sans perte : le nombre de secondes depuis le 1er janvier 2001 UTC (la représentation
        // interne d'une date, double IEEE 754) est écrit par son motif binaire, un entier de 64 bits.
        // Un nombre décimal, ou un passage par 1970, peut perdre le dernier chiffre.
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.timeIntervalSinceReferenceDate.bitPattern)
        }
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let bits: UInt64 = try decoder.singleValueContainer().decode(UInt64.self)
            let seconds = Double(bitPattern: bits)
            guard seconds.isFinite else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "date"))
            }
            return Date(timeIntervalSinceReferenceDate: seconds)
        }
        return decoder
    }

    /// Un nom de fichier sûr : un seul composant, sans séparateur ni remontée de dossier.
    public static func isSafeFileName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 120, name != ".", name != "..", !name.hasPrefix(".") else { return false }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-")
        return name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256(fileAt url: URL) throws -> (hash: String, byteCount: Int) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var count = 0
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
            count += chunk.count
        }
        return (hasher.finalize().map { String(format: "%02x", $0) }.joined(), count)
    }
}

public enum BackupWriter {
    /// Écrit une sauvegarde complète. `filesDirectory` contient les pièces référencées par `data`.
    public static func write(
        data: LogbookData, filesDirectory: URL, to destination: URL, appVersion: String, now: Date = Date(),
        limits: BackupLimits = .standard
    ) throws {
        if let problem = BackupValidator.problem(in: data, limits: limits) { throw BackupError.invalidContent(problem) }
        let payload: Data = try BackupFormat.encoder().encode(data)
        guard payload.count <= limits.maxDataBytes else { throw BackupError.tooLarge }

        var entries: [BackupFileEntry] = []
        var total: Int64 = Int64(payload.count)
        for name in data.referencedFiles.sorted() {
            let url: URL = filesDirectory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { throw BackupError.missingFile(name) }
            let digest = try BackupFormat.sha256(fileAt: url)
            guard digest.byteCount <= limits.maxFileBytes else { throw BackupError.tooLarge }
            total += Int64(digest.byteCount)
            entries.append(BackupFileEntry(name: name, byteCount: digest.byteCount, sha256: digest.hash))
        }
        guard entries.count <= limits.maxFiles, total <= limits.maxTotalBytes else { throw BackupError.tooLarge }

        let manifest = BackupManifest(
            format: BackupFormat.identifier, formatVersion: BackupFormat.currentVersion, appVersion: appVersion,
            createdAt: now, counts: data.counts, dataByteCount: payload.count,
            dataSHA256: BackupFormat.sha256(payload), files: entries)
        let header: Data = try BackupFormat.encoder().encode(manifest)

        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        defer { try? handle.close() }
        try handle.write(contentsOf: BackupFormat.signature)
        var length = UInt32(header.count).bigEndian
        try handle.write(contentsOf: Data(bytes: &length, count: 4))
        try handle.write(contentsOf: header)
        try handle.write(contentsOf: payload)
        for entry in entries {
            let source = try FileHandle(forReadingFrom: filesDirectory.appendingPathComponent(entry.name))
            defer { try? source.close() }
            while let chunk = try source.read(upToCount: 1 << 20), !chunk.isEmpty {
                try handle.write(contentsOf: chunk)
            }
        }
        try handle.synchronize()
    }
}

/// Une sauvegarde ouverte et dont l'en-tête et les données ont été vérifiés.
public struct BackupArchive: Sendable {
    public let url: URL
    public let manifest: BackupManifest
    public let data: LogbookData
    let filesOffset: UInt64

    /// Ouvre et vérifie l'en-tête, les données, les relations et les tailles. Les fichiers
    /// joints sont vérifiés par `extractFiles` (empreinte de chacun).
    public static func open(_ url: URL, limits: BackupLimits = .standard) throws -> BackupArchive {
        let size: Int64 = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value ?? -1
        guard size >= 12 else { throw BackupError.notABackup }
        guard size <= limits.maxTotalBytes + Int64(limits.maxHeaderBytes) else { throw BackupError.tooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let signature = try handle.read(upToCount: 8), signature == BackupFormat.signature else {
            throw BackupError.notABackup
        }
        guard let lengthData = try handle.read(upToCount: 4), lengthData.count == 4 else { throw BackupError.truncated }
        let headerLength = Int(lengthData.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        guard headerLength > 0, headerLength <= limits.maxHeaderBytes else { throw BackupError.tooLarge }
        guard let header = try handle.read(upToCount: headerLength), header.count == headerLength else {
            throw BackupError.truncated
        }
        let manifest: BackupManifest
        do {
            manifest = try BackupFormat.decoder().decode(BackupManifest.self, from: header)
        } catch {
            throw BackupError.corrupted("header")
        }
        guard manifest.format == BackupFormat.identifier else { throw BackupError.notABackup }
        guard manifest.formatVersion >= 1, manifest.formatVersion <= BackupFormat.currentVersion else {
            throw BackupError.unsupportedVersion(manifest.formatVersion)
        }
        guard manifest.dataByteCount >= 2, manifest.dataByteCount <= limits.maxDataBytes,
              manifest.files.count <= limits.maxFiles else { throw BackupError.tooLarge }

        var names = Set<String>()
        var expected: Int64 = 12 + Int64(headerLength) + Int64(manifest.dataByteCount)
        for entry in manifest.files {
            guard BackupFormat.isSafeFileName(entry.name) else { throw BackupError.invalidContent("file name") }
            guard names.insert(entry.name).inserted else { throw BackupError.invalidContent("duplicate file") }
            guard entry.byteCount >= 0, entry.byteCount <= limits.maxFileBytes else { throw BackupError.tooLarge }
            expected += Int64(entry.byteCount)
        }
        guard expected <= limits.maxTotalBytes + Int64(limits.maxHeaderBytes) else { throw BackupError.tooLarge }
        guard expected == size else { throw BackupError.truncated }

        guard let payload = try handle.read(upToCount: manifest.dataByteCount), payload.count == manifest.dataByteCount else {
            throw BackupError.truncated
        }
        guard BackupFormat.sha256(payload) == manifest.dataSHA256 else { throw BackupError.corrupted("data") }
        let data: LogbookData
        do {
            data = try BackupFormat.decoder().decode(LogbookData.self, from: payload)
        } catch {
            throw BackupError.corrupted("data")
        }
        if let problem = BackupValidator.problem(in: data, limits: limits) { throw BackupError.invalidContent(problem) }
        let missing: Set<String> = data.referencedFiles.subtracting(names)
        if let name = missing.sorted().first { throw BackupError.missingFile(name) }
        guard names.subtracting(data.referencedFiles).isEmpty else { throw BackupError.invalidContent("unreferenced file") }
        return BackupArchive(url: url, manifest: manifest, data: data, filesOffset: UInt64(12 + headerLength + manifest.dataByteCount))
    }

    /// Extrait tous les fichiers joints dans `directory` en vérifiant l'empreinte de chacun.
    /// `isCancelled` est consulté entre deux blocs.
    public func extractFiles(to directory: URL, isCancelled: () -> Bool = { false }) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: filesOffset)
        for entry in manifest.files {
            let target: URL = directory.appendingPathComponent(entry.name)
            guard target.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL else {
                throw BackupError.invalidContent("file name")
            }
            FileManager.default.createFile(atPath: target.path, contents: nil)
            let output = try FileHandle(forWritingTo: target)
            defer { try? output.close() }
            var hasher = SHA256()
            var remaining: Int = entry.byteCount
            while remaining > 0 {
                if isCancelled() { throw BackupError.cancelled }
                guard let chunk = try handle.read(upToCount: min(remaining, 1 << 20)), !chunk.isEmpty else {
                    throw BackupError.truncated
                }
                hasher.update(data: chunk)
                try output.write(contentsOf: chunk)
                remaining -= chunk.count
            }
            let hash: String = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            guard hash == entry.sha256 else { throw BackupError.corrupted(entry.name) }
        }
    }
}

public enum BackupValidator {
    /// Vérifie identifiants, relations, valeurs et noms de fichiers. Retourne une
    /// description technique du premier problème, ou `nil` si tout est cohérent.
    public static func problem(in data: LogbookData, limits: BackupLimits = .standard) -> String? {
        let total: Int = data.counts.values.reduce(0, +)
        guard total <= limits.maxRecords else { return "too many records" }

        func unique(_ ids: [UUID], _ name: String) -> String? {
            Set(ids).count == ids.count ? nil : "duplicate \(name) id"
        }
        let vehicleIDs = Set(data.vehicles.map(\.id))
        let checks: [String?] = [
            unique(data.vehicles.map(\.id), "vehicle"), unique(data.readings.map(\.id), "reading"),
            unique(data.services.map(\.id), "service"), unique(data.expenses.map(\.id), "expense"),
            unique(data.fuels.map(\.id), "fuel"), unique(data.charges.map(\.id), "charge"),
            unique(data.reminders.map(\.id), "reminder"), unique(data.documents.map(\.id), "document"),
            unique(data.inspections.map(\.id), "inspection"), unique(data.attachments.map(\.id), "attachment"),
            unique(data.services.flatMap { $0.lines.map(\.id) }, "service line"),
            unique(data.inspections.flatMap { $0.items.map(\.id) }, "inspection item"),
        ]
        if let failure = checks.compactMap({ $0 }).first { return failure }

        for vehicle in data.vehicles {
            guard VehicleKind(rawValue: vehicle.kind) != nil, MeterConfig(rawValue: vehicle.meterConfig) != nil,
                  DistanceUnit(rawValue: vehicle.distanceUnit) != nil, EnergyKind(rawValue: vehicle.energy) != nil else {
                return "vehicle enum"
            }
            if let photo = vehicle.photoFile, !BackupFormat.isSafeFileName(photo) { return "photo name" }
        }
        let owned: [(UUID, String)] =
            data.readings.map { ($0.vehicleID, "reading") } + data.services.map { ($0.vehicleID, "service") }
            + data.expenses.map { ($0.vehicleID, "expense") } + data.fuels.map { ($0.vehicleID, "fuel") }
            + data.charges.map { ($0.vehicleID, "charge") } + data.reminders.map { ($0.vehicleID, "reminder") }
            + data.documents.map { ($0.vehicleID, "document") }
        if let orphan = owned.first(where: { !vehicleIDs.contains($0.0) }) { return "orphan \(orphan.1)" }

        for reading in data.readings {
            guard MeterKind(rawValue: reading.kind) != nil, reading.value.isFinite, reading.value >= 0 else { return "reading value" }
        }
        for fuel in data.fuels where !(fuel.liters.isFinite && fuel.liters >= 0) { return "fuel value" }
        for charge in data.charges where !(charge.kWh.isFinite && charge.kWh >= 0) { return "charge value" }
        let documentIDs = Set(data.documents.map(\.id))
        for reminder in data.reminders {
            if let documentID = reminder.documentID, !documentIDs.contains(documentID) { return "orphan document reminder" }
        }

        let owners: [AttachmentOwner: Set<UUID>] = [
            .service: Set(data.services.map(\.id)), .expense: Set(data.expenses.map(\.id)),
            .fuel: Set(data.fuels.map(\.id)), .charge: Set(data.charges.map(\.id)),
            .document: documentIDs, .inspection: Set(data.inspections.map(\.id)),
        ]
        var fileNames = Set<String>()
        for attachment in data.attachments {
            guard let owner = AttachmentOwner(rawValue: attachment.ownerKind), owners[owner]?.contains(attachment.ownerID) == true else {
                return "orphan attachment"
            }
            guard BackupFormat.isSafeFileName(attachment.fileName) else { return "attachment name" }
            guard fileNames.insert(attachment.fileName).inserted else { return "shared attachment file" }
            guard attachment.byteCount >= 0, attachment.byteCount <= limits.maxFileBytes else { return "attachment size" }
        }
        for photo in data.vehicles.compactMap(\.photoFile) where !fileNames.insert(photo).inserted {
            return "shared photo file"
        }
        return nil
    }
}
