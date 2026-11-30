import CarnetCore
import Foundation
import PDFKit
import UIKit
import UniformTypeIdentifiers

/// Un fichier copié dans le stockage protégé de l'app.
struct StoredFile: Equatable {
    var fileName: String
    var originalName: String
    var mediaType: MediaType
    var byteCount: Int
    var sha256: String
}

enum AttachmentError: LocalizedError, Equatable {
    case tooLarge
    case unsupported
    case unreadable

    var errorDescription: String? {
        switch self {
        case .tooLarge: return String(localized: "Ce fichier dépasse la taille maximale de 25 Mo.")
        case .unsupported: return String(localized: "Ce type de fichier n’est pas pris en charge. Choisissez une image ou un PDF.")
        case .unreadable: return String(localized: "Ce fichier n’a pas pu être lu.")
        }
    }
}

/// Copie, lit et supprime les pièces jointes dans le dossier protégé du carnet.
/// Aucun contenu de pièce n'est jamais journalisé.
struct AttachmentStore {
    let directory: URL

    static let maxBytes = 25 * 1024 * 1024
    static let maxImageDimension: CGFloat = 3_000

    func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    func exists(_ fileName: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: fileName).path)
    }

    /// Importe un fichier choisi dans Fichiers ou partagé : gère l'accès sécurisé à l'URL.
    func importFile(at source: URL) throws -> StoredFile {
        let scoped: Bool = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let size: Int = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= Self.maxBytes else { throw AttachmentError.tooLarge }
        var coordinated: Data?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { url in
            coordinated = try? Data(contentsOf: url, options: [.mappedIfSafe])
        }
        guard let data = coordinated, !data.isEmpty else { throw AttachmentError.unreadable }
        return try importData(data, originalName: source.lastPathComponent)
    }

    /// Importe des données brutes : PDF ou image (convertie en JPEG).
    func importData(_ data: Data, originalName: String) throws -> StoredFile {
        guard data.count <= Self.maxBytes else { throw AttachmentError.tooLarge }
        if data.prefix(5) == Data("%PDF-".utf8) {
            guard PDFDocument(data: data) != nil else { throw AttachmentError.unreadable }
            return try store(data, originalName: originalName, mediaType: .pdf, fileExtension: "pdf")
        }
        guard let image = UIImage(data: data) else { throw AttachmentError.unsupported }
        return try importImage(image, originalName: originalName)
    }

    /// Importe une photo (appareil photo ou photothèque), réduite si nécessaire.
    func importImage(_ image: UIImage, originalName: String) throws -> StoredFile {
        let prepared: UIImage = Self.downscaled(image, maxDimension: Self.maxImageDimension)
        guard let data = prepared.jpegData(compressionQuality: 0.82) else { throw AttachmentError.unreadable }
        guard data.count <= Self.maxBytes else { throw AttachmentError.tooLarge }
        return try store(data, originalName: originalName, mediaType: .image, fileExtension: "jpg")
    }

    private func store(_ data: Data, originalName: String, mediaType: MediaType, fileExtension: String) throws -> StoredFile {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName: String = UUID().uuidString + "." + fileExtension
        let destination: URL = url(for: fileName)
        try data.write(to: destination, options: [.atomic])
        // Protection iOS : le fichier n'est lisible que lorsque l'iPhone est déverrouillé.
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destination.path)
        return StoredFile(
            fileName: fileName, originalName: originalName, mediaType: mediaType, byteCount: data.count,
            sha256: BackupFormat.sha256(data))
    }

    func delete(_ fileName: String) {
        guard BackupFormat.isSafeFileName(fileName) else { return }
        try? FileManager.default.removeItem(at: url(for: fileName))
    }

    func image(_ fileName: String) -> UIImage? {
        UIImage(contentsOfFile: url(for: fileName).path)
    }

    /// Vignette d'une pièce : l'image elle-même, ou la première page d'un PDF.
    func thumbnail(fileName: String, mediaType: MediaType, side: CGFloat) -> UIImage? {
        let size = CGSize(width: side, height: side)
        switch mediaType {
        case .image:
            return image(fileName)?.preparingThumbnail(of: size)
        case .pdf:
            return PDFDocument(url: url(for: fileName))?.page(at: 0)?.thumbnail(of: size, for: .cropBox)
        }
    }

    static func downscaled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let largest: CGFloat = max(image.size.width, image.size.height) * image.scale
        guard largest > maxDimension else { return image }
        let ratio: CGFloat = maxDimension / largest
        let target = CGSize(width: image.size.width * image.scale * ratio, height: image.size.height * image.scale * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
