import CarnetCore
import Foundation
import PDFKit
import UIKit

/// Ce que l'utilisateur accepte de montrer dans le dossier de revente.
/// Par défaut : pas de notes privées, pas de VIN, pas d'immatriculation, pas de pièces jointes.
struct DossierOptions: Equatable {
    var includePrices = true
    var includeProviders = true
    var includeNotes = false
    var includeVIN = false
    var includePlate = false
    var includeAttachments = false
}

/// Contenu du dossier, déjà filtré selon les options : ce qui n'est pas ici n'est pas imprimé.
struct DossierContent {
    struct Service {
        var date: Date
        var title: String
        var meter: String
        var price: String?
        var provider: String?
        var summary: String
        var lines: [String]
        var notes: String?
    }

    struct Attachment {
        var caption: String
        var url: URL
        var mediaType: MediaType
    }

    var vehicleName: String
    var facts: [(label: String, value: String)]
    var services: [Service]
    var totals: String?
    var attachments: [Attachment]
    var editedOn: Date
}

@MainActor
enum ResaleDossier {
    static func content(vehicle: Vehicle, logbook: Logbook, selected: Set<UUID>, options: DossierOptions, now: Date = Date()) -> DossierContent {
        let unit: DistanceUnit = vehicle.distanceUnit
        var facts: [(label: String, value: String)] = []
        let kindLabel: String = vehicle.kind == .other && !vehicle.customKindLabel.isEmpty ? vehicle.customKindLabel : vehicle.kind.label
        facts.append((String(localized: "Type"), kindLabel))
        if !vehicle.brand.isEmpty { facts.append((String(localized: "Marque"), vehicle.brand)) }
        if !vehicle.model.isEmpty { facts.append((String(localized: "Modèle"), vehicle.model)) }
        if let year = vehicle.year { facts.append((String(localized: "Année"), String(year))) }
        if vehicle.energy != .none { facts.append((String(localized: "Énergie"), vehicle.energy.label)) }
        // Compteurs : seuls ceux que le véhicule suit apparaissent (rien pour une remorque sans compteur).
        if vehicle.meterConfig.tracksDistance, let reading = logbook.current(.distance, vehicleUID: vehicle.uid) {
            facts.append((String(localized: "Distance au compteur"), String(localized: "\(Fmt.distance(km: reading.value, unit: unit)) (relevé du \(Fmt.shortDay(reading.date)))")))
        }
        if vehicle.meterConfig.tracksHours, let reading = logbook.current(.hours, vehicleUID: vehicle.uid) {
            facts.append((String(localized: "Heures d’utilisation"), String(localized: "\(Fmt.hours(reading.value)) (relevé du \(Fmt.shortDay(reading.date)))")))
        }
        if options.includePlate, !vehicle.plate.isEmpty { facts.append((String(localized: "Immatriculation"), vehicle.plate)) }
        if options.includeVIN, !vehicle.vin.isEmpty { facts.append((String(localized: "Numéro de série"), vehicle.vin)) }

        let records: [ServiceRecord] = logbook.fetch(ServiceRecord.self)
            .filter { $0.vehicleUID == vehicle.uid && selected.contains($0.uid) }
            .sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        var totals = MoneyTotals()
        var attachments: [DossierContent.Attachment] = []
        let services: [DossierContent.Service] = records.map { record in
            var meters: [String] = []
            if let km = logbook.linkedReading(sourceUID: record.uid, kind: .distance) { meters.append(Fmt.distance(km: km.value, unit: unit)) }
            if let hours = logbook.linkedReading(sourceUID: record.uid, kind: .hours) { meters.append(Fmt.hours(hours.value)) }
            if options.includePrices { totals.add(record.money) }
            let lines: [String] = logbook.lines(serviceUID: record.uid).map { line in
                var parts: [String] = [line.label.isEmpty ? line.kind.label : line.label]
                if !line.reference.isEmpty { parts.append(String(localized: "réf. \(line.reference)")) }
                if line.quantity != 1 { parts.append("× \(Fmt.number(line.quantity, decimals: 2))") }
                if options.includePrices, let minor = line.amountMinor { parts.append(Fmt.money(Money(minor: minor, currency: record.currency))) }
                return parts.joined(separator: " · ")
            }
            if options.includeAttachments {
                for attachment in logbook.attachments(owner: .service, ownerUID: record.uid) {
                    attachments.append(DossierContent.Attachment(
                        caption: String(localized: "Justificatif : \(ServiceText.title(record)), \(Fmt.shortDay(record.date))"),
                        url: logbook.files.url(for: attachment.fileName), mediaType: attachment.mediaType))
                }
            }
            return DossierContent.Service(
                date: record.date, title: ServiceText.title(record), meter: meters.joined(separator: " · "),
                price: options.includePrices ? record.money.map { Fmt.money($0) } : nil,
                provider: options.includeProviders && !record.provider.isEmpty ? record.provider : nil,
                summary: record.summary, lines: lines,
                notes: options.includeNotes && !record.notes.isEmpty ? record.notes : nil)
        }
        return DossierContent(
            vehicleName: vehicle.name, facts: facts, services: services,
            totals: options.includePrices && !totals.isEmpty ? Fmt.totals(totals) : nil,
            attachments: attachments, editedOn: now)
    }

    /// Écrit le dossier dans un fichier temporaire et retourne son adresse et son nombre de pages.
    static func render(_ content: DossierContent) throws -> (url: URL, pages: Int) {
        let directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("dossier-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safeName: String = content.vehicleName.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let url: URL = directory.appendingPathComponent("\(String(localized: "Dossier-entretien"))-\(safeName.isEmpty ? "vehicule" : safeName).pdf")
        let title: String = String(localized: "Dossier d’entretien — \(content.vehicleName)")
        let footer: String = String(localized: "Dossier établi à partir des informations saisies par le propriétaire dans Garago · Édité le \(Fmt.day(content.editedOn))")
        let pages: Int = try PDFComposer.render(to: url, title: title, footerText: footer) { pdf in
            pdf.banner(
                title: content.vehicleName, subtitle: String(localized: "Dossier d’entretien"),
                detail: String(localized: "Édité le \(Fmt.day(content.editedOn))"))
            pdf.heading(String(localized: "Véhicule"))
            pdf.facts(content.facts)

            pdf.heading(String(localized: "Historique d’entretien"))
            if content.services.isEmpty {
                pdf.text(String(localized: "Aucun entretien sélectionné."), color: PDFComposer.secondary)
            } else {
                pdf.text(String(localized: "\(content.services.count) interventions, de la plus récente à la plus ancienne."), style: .small, color: PDFComposer.secondary, spacingAfter: 8)
            }
            for service in content.services {
                pdf.ensure(44)
                pdf.row([
                    .init(text: Fmt.shortDay(service.date), fraction: 0.20, style: .bodyBold),
                    .init(text: service.title, fraction: 0.38, style: .bodyBold),
                    .init(text: service.meter, fraction: 0.20, alignment: .right),
                    .init(text: service.price ?? "", fraction: 0.22, alignment: .right, style: .bodyBold),
                ], padding: 3)
                if let provider = service.provider { pdf.text(provider, style: .small, color: PDFComposer.secondary, indent: 0.20 * pdf.contentWidth, spacingAfter: 2) }
                if !service.summary.isEmpty { pdf.text(service.summary, style: .small, indent: 0.20 * pdf.contentWidth, spacingAfter: 2) }
                for line in service.lines { pdf.text("• \(line)", style: .small, color: PDFComposer.secondary, indent: 0.20 * pdf.contentWidth, spacingAfter: 1) }
                if let notes = service.notes { pdf.text(String(localized: "Note : \(notes)"), style: .small, indent: 0.20 * pdf.contentWidth, spacingAfter: 2) }
                pdf.space(5)
                pdf.rule()
                pdf.space(6)
            }
            if let totals = content.totals {
                pdf.ensure(30)
                pdf.row([
                    .init(text: String(localized: "Total des entretiens présentés"), fraction: 0.58, style: .bodyBold),
                    .init(text: totals, fraction: 0.42, alignment: .right, style: .bodyBold),
                ])
            }
            if !content.attachments.isEmpty {
                pdf.heading(String(localized: "Justificatifs"))
                for attachment in content.attachments {
                    switch attachment.mediaType {
                    case .image:
                        if let image = UIImage(contentsOfFile: attachment.url.path) { pdf.image(image, caption: attachment.caption) }
                    case .pdf:
                        if let document = PDFDocument(url: attachment.url) { pdf.pdfPages(of: document, caption: attachment.caption) }
                    }
                }
            }
        }
        return (url, pages)
    }

    static func discard(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
