import CarnetCore
import Foundation
import PDFKit
import UIKit
import Vision

enum OCRError: Error, Equatable {
    case tooLarge
    case tooManyPages
    case unreadable
    /// Aucun texte exploitable n'a été trouvé.
    case empty
}

struct OCRLimits {
    var maxBytes = 25 * 1024 * 1024
    var maxPages = 12
    /// Plus grand côté, en pixels, d'une image soumise à la reconnaissance.
    var maxPixels: CGFloat = 2_600
}

struct OCRResult: Equatable {
    var text: String
    var pageCount: Int
    /// Nombre de pages lues par reconnaissance optique (les autres avaient déjà du texte).
    var recognizedPages: Int
}

/// Reconnaissance de texte sur une image, abstraite pour les tests.
protocol TextRecognizing: Sendable {
    func recognize(_ image: CGImage) async throws -> String
}

/// Reconnaissance avec Vision, entièrement sur l'appareil, en français et en anglais.
struct VisionTextRecognizer: TextRecognizing {
    func recognize(_ image: CGImage) async throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["fr-FR", "en-US"]
        request.usesLanguageCorrection = true
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                        continuation.resume(returning: Self.text(from: request.results ?? []))
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            request.cancel()
        }
    }

    /// Reconstitue les lignes du document : les blocs situés sur une même rangée (libellé à
    /// gauche, montant à droite) sont réunis, de haut en bas puis de gauche à droite.
    static func text(from observations: [VNRecognizedTextObservation]) -> String {
        struct Piece {
            var text: String
            var box: CGRect
        }
        let pieces: [Piece] = observations.compactMap { observation in
            observation.topCandidates(1).first.map { Piece(text: $0.string, box: observation.boundingBox) }
        }
        .sorted { $0.box.midY > $1.box.midY }
        var rows: [[Piece]] = []
        for piece in pieces {
            if let last = rows.last, let reference = last.first,
               abs(reference.box.midY - piece.box.midY) < max(reference.box.height, piece.box.height) * 0.6 {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "   ")
        }
        .joined(separator: "\n")
    }
}

/// Lit le texte d'une image ou d'un PDF. Dans un PDF, le texte déjà présent est repris ;
/// seules les pages scannées (sans texte) passent par la reconnaissance optique.
/// Le contenu lu n'est jamais journalisé.
struct OCRService {
    var recognizer: TextRecognizing = VisionTextRecognizer()
    var limits = OCRLimits()

    func read(fileURL: URL, mediaType: MediaType) async throws -> OCRResult {
        let size: Int = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= limits.maxBytes else { throw OCRError.tooLarge }
        switch mediaType {
        case .image:
            guard let image = UIImage(contentsOfFile: fileURL.path),
                  let cgImage = Self.normalized(image, maxPixels: limits.maxPixels) else { throw OCRError.unreadable }
            let text: String = try await recognizer.recognize(cgImage)
            try Task.checkCancellation()
            guard Self.hasContent(text) else { throw OCRError.empty }
            return OCRResult(text: text, pageCount: 1, recognizedPages: 1)
        case .pdf:
            guard let document = PDFDocument(url: fileURL), !document.isLocked else { throw OCRError.unreadable }
            guard document.pageCount > 0 else { throw OCRError.unreadable }
            guard document.pageCount <= limits.maxPages else { throw OCRError.tooManyPages }
            var parts: [String] = []
            var recognized = 0
            for index in 0..<document.pageCount {
                try Task.checkCancellation()
                guard let page = document.page(at: index) else { continue }
                let embedded: String = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if embedded.filter(\.isLetter).count >= 20 {
                    parts.append(embedded)
                    continue
                }
                // Page scannée : on la rend en image, une page à la fois pour limiter la mémoire.
                guard let cgImage = Self.render(page, maxPixels: limits.maxPixels) else { continue }
                parts.append(try await recognizer.recognize(cgImage))
                recognized += 1
            }
            let text: String = parts.joined(separator: "\n")
            guard Self.hasContent(text) else { throw OCRError.empty }
            return OCRResult(text: text, pageCount: document.pageCount, recognizedPages: recognized)
        }
    }

    static func hasContent(_ text: String) -> Bool {
        text.filter { $0.isLetter || $0.isNumber }.count >= 8
    }

    /// Image redressée (orientation appliquée) et réduite au plus grand côté autorisé.
    static func normalized(_ image: UIImage, maxPixels: CGFloat) -> CGImage? {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let largest: CGFloat = max(pixelSize.width, pixelSize.height)
        guard largest > 0 else { return nil }
        let ratio: CGFloat = min(1, maxPixels / largest)
        let target = CGSize(width: (pixelSize.width * ratio).rounded(), height: (pixelSize.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }.cgImage
    }

    static func render(_ page: PDFPage, maxPixels: CGFloat) -> CGImage? {
        let bounds: CGRect = page.bounds(for: .mediaBox)
        let largest: CGFloat = max(bounds.width, bounds.height)
        guard largest > 0 else { return nil }
        let scale: CGFloat = min(maxPixels / largest, 3)
        let target = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            context.cgContext.translateBy(x: 0, y: target.height)
            context.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: context.cgContext)
        }.cgImage
    }
}
