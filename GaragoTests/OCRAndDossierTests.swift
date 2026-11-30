import CarnetCore
import PDFKit
import SwiftData
import XCTest
@testable import Garago

@MainActor
final class OCRTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws { directory = try Fixtures.temporaryDirectory() }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: directory) }

    func testImageDeFactureXPF() async throws {
        let url = try Fixtures.write(Fixtures.image(Fixtures.xpfLines), to: directory)
        let result = try await OCRService().read(fileURL: url, mediaType: .image)
        XCTAssertEqual(result.recognizedPages, 1)
        let parsed = InvoiceParser.parse(result.text)
        XCTAssertEqual(parsed.currency, "XPF")
        XCTAssertEqual(parsed.totalMinor, 27_572, "TTC privilégié sur HT")
        XCTAssertEqual(parsed.meterValue, 12_480)
        XCTAssertEqual(parsed.meterUnit, .kilometers)
        XCTAssertEqual(parsed.date.map { Calendar.current.dateComponents([.year, .month, .day], from: $0) }, DateComponents(year: 2026, month: 11, day: 15))
        XCTAssertEqual(parsed.vendor?.uppercased(), "GARAGE DU LAGON FICTIF")
    }

    func testPDFAvecTexteSansReconnaissanceOptique() async throws {
        let url = try Fixtures.textPDF(Fixtures.eurLines, to: directory)
        let result = try await OCRService().read(fileURL: url, mediaType: .pdf)
        XCTAssertEqual(result.recognizedPages, 0, "le texte existant du PDF est repris tel quel")
        let parsed = InvoiceParser.parse(result.text)
        XCTAssertEqual(parsed.currency, "EUR")
        XCTAssertEqual(parsed.totalMinor, 19_788)
        XCTAssertEqual(parsed.meterValue, 84_215)
    }

    func testPDFScanneSansTexte() async throws {
        let url = try Fixtures.scannedPDF(Fixtures.eurLines, to: directory)
        XCTAssertTrue((PDFDocument(url: url)?.page(at: 0)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let result = try await OCRService().read(fileURL: url, mediaType: .pdf)
        XCTAssertEqual(result.recognizedPages, 1)
        let parsed = InvoiceParser.parse(result.text)
        XCTAssertEqual(parsed.currency, "EUR")
        XCTAssertEqual(parsed.totalMinor, 19_788, "net à payer TTC, pas le sous-total HT")
    }

    func testDeviseAmbigue() async throws {
        let url = try Fixtures.write(Fixtures.image(Fixtures.dollarLines), to: directory)
        let parsed = InvoiceParser.parse(try await OCRService().read(fileURL: url, mediaType: .image).text)
        XCTAssertNil(parsed.currency, "un « $ » seul ne suffit pas à choisir la devise")
        XCTAssertTrue(parsed.currencyNeedsReview)
        XCTAssertEqual(parsed.meterUnit, .miles)
        XCTAssertEqual(parsed.meterValue, 45_230)
    }

    func testDocumentIllisible() async throws {
        let blank = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
        }
        let url = try Fixtures.write(blank, to: directory, name: "vide.jpg")
        do {
            _ = try await OCRService().read(fileURL: url, mediaType: .image)
            XCTFail("un document vide doit être signalé illisible")
        } catch {
            XCTAssertEqual(error as? OCRError, .empty)
        }
        let notAnImage = directory.appendingPathComponent("faux.jpg")
        try Data("texte".utf8).write(to: notAnImage)
        do {
            _ = try await OCRService().read(fileURL: notAnImage, mediaType: .image)
            XCTFail("un fichier illisible doit être refusé")
        } catch {
            XCTAssertEqual(error as? OCRError, .unreadable)
        }
    }

    func testLimitesDePagesEtDeTaille() async throws {
        let url = try Fixtures.textPDF(Fixtures.eurLines, pages: 4, to: directory, name: "long.pdf")
        var service = OCRService()
        service.limits.maxPages = 3
        do {
            _ = try await service.read(fileURL: url, mediaType: .pdf)
            XCTFail("trop de pages")
        } catch {
            XCTAssertEqual(error as? OCRError, .tooManyPages)
        }
        service.limits = OCRLimits()
        service.limits.maxBytes = 10
        do {
            _ = try await service.read(fileURL: url, mediaType: .pdf)
            XCTFail("trop volumineux")
        } catch {
            XCTAssertEqual(error as? OCRError, .tooLarge)
        }
    }

    func testAnnulation() async throws {
        let url = try Fixtures.scannedPDF(Fixtures.xpfLines, to: directory)
        let task = Task { try await OCRService(recognizer: SlowRecognizer()).read(fileURL: url, mediaType: .pdf) }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("la lecture annulée ne doit pas aboutir")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testDoublonParContenuEtParFaits() throws {
        let bed = TestBed()
        defer { bed.cleanup() }
        let scooter = bed.vehicle("Scooter", .scooter)
        let service = bed.service(scooter, on: date(2026, 11, 15), minor: 27_572)
        let data = try XCTUnwrap(Fixtures.image(Fixtures.xpfLines).jpegData(compressionQuality: 0.8))
        let stored = try bed.environment.files.importData(data, originalName: "facture.jpg")
        bed.logbook.addAttachment(stored, owner: .service, ownerUID: service.uid)
        bed.environment.dataDidChange()

        let again = try bed.environment.files.importData(data, originalName: "copie.jpg")
        XCTAssertEqual(again.sha256, stored.sha256)
        let sameFile = InvoiceFingerprint(vehicleID: scooter.uid, date: date(2025, 1, 1), money: nil, contentHashes: [again.sha256])
        XCTAssertEqual(DuplicateDetector.check(sameFile, existing: bed.logbook.invoiceFingerprints()), .sameContent)
        let sameFacts = InvoiceFingerprint(vehicleID: scooter.uid, date: date(2026, 11, 15), money: Money(minor: 27_572, currency: "XPF"), contentHashes: [])
        XCTAssertEqual(DuplicateDetector.check(sameFacts, existing: bed.logbook.invoiceFingerprints()), .sameFacts)
        // En modification, l'entretien ne se compare pas à lui-même.
        XCTAssertNil(DuplicateDetector.check(sameFacts, existing: bed.logbook.invoiceFingerprints(excluding: service.uid)))
    }

    func testPrefillSignaleLesChampsAVerifier() {
        let prefill = ScanPrefill(InvoiceParser.parse("Démo Garage\nDate: 04/05/2026\nAmount due $ 91.80\nInvoice"))
        XCTAssertTrue(prefill.detected.contains(.amount))
        XCTAssertFalse(prefill.detected.contains(.currency))
        XCTAssertTrue(prefill.review.contains(.currency))
    }
}

/// Reconnaissance lente et annulable, pour tester l'annulation.
struct SlowRecognizer: TextRecognizing {
    func recognize(_ image: CGImage) async throws -> String {
        try await Task.sleep(for: .seconds(5))
        return "jamais atteint"
    }
}

@MainActor
final class DossierTests: XCTestCase {
    private var bed: TestBed!

    override func setUp() async throws { bed = TestBed() }
    override func tearDown() async throws { bed.cleanup() }

    private func text(of url: URL) throws -> (text: String, pages: Int) {
        let document = try XCTUnwrap(PDFDocument(url: url))
        return (document.string ?? "", document.pageCount)
    }

    private func longHistory(_ vehicle: Vehicle, count: Int) {
        for index in 0..<count {
            let service = bed.service(vehicle, on: date(2024, 1 + index % 12, 1 + index % 27), category: index % 2 == 0 ? .oilChange : .technicalInspection,
                                      minor: 12_000 + index * 100, km: vehicle.meterConfig.tracksDistance ? Double(10_000 + index * 800) : nil,
                                      hours: vehicle.meterConfig.tracksHours ? Double(100 + index * 6) : nil)
            service.provider = "Garage de l’Été — Société Çà & Là"
            service.summary = "Révision complète : vidange, filtre à huile, contrôle des freins, niveau de liquide de refroidissement, réglage du ralenti et essai sur route. " + String(repeating: "Détail très long. ", count: index == 3 ? 400 : 2)
            service.notes = "NOTE PRIVÉE SECRÈTE"
        }
    }

    func testDossierMultipageAvecAccentsEtInfosPriveesExcluesParDefaut() throws {
        let car = bed.vehicle("Citadine d’été", .car)
        car.brand = "Élégance"; car.model = "Côte d’Azur"; car.year = 2020
        car.vin = "VF0SECRET0000000A"; car.plate = "AB-123-CD"
        longHistory(car, count: 40)
        bed.logbook.context.insert(Reading(vehicleUID: car.uid, kind: .distance, date: date(2026, 11, 1), value: 52_480))
        bed.environment.dataDidChange()

        let all = Set(bed.logbook.fetch(ServiceRecord.self).map(\.uid))
        let content = ResaleDossier.content(vehicle: car, logbook: bed.logbook, selected: all, options: DossierOptions())
        let result = try ResaleDossier.render(content)
        defer { ResaleDossier.discard(result.url) }
        let pdf = try text(of: result.url)
        XCTAssertEqual(pdf.pages, result.pages)
        XCTAssertGreaterThan(pdf.pages, 2, "le dossier doit tenir sur plusieurs pages")
        // Accents et caractères particuliers conservés.
        XCTAssertTrue(pdf.text.contains("Citadine d’été"))
        XCTAssertTrue(pdf.text.contains("Élégance"))
        XCTAssertTrue(pdf.text.contains("Garage de l’Été — Société Çà & Là"))
        XCTAssertTrue(pdf.text.contains("52"))
        // Le texte très long passe d'une page à l'autre sans être coupé.
        XCTAssertGreaterThan(pdf.text.components(separatedBy: "Détail très long.").count, 400)
        // Par défaut : ni notes privées, ni VIN, ni immatriculation.
        XCTAssertFalse(pdf.text.contains("NOTE PRIVÉE"))
        XCTAssertFalse(pdf.text.contains("VF0SECRET0000000A"))
        XCTAssertFalse(pdf.text.contains("AB-123-CD"))
        // Le fichier temporaire est nettoyé à la fermeture de l'aperçu.
        ResaleDossier.discard(result.url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: result.url.path))
    }

    func testOptionsInclusesSeparement() throws {
        let car = bed.vehicle("Voiture", .car)
        car.vin = "VF0SECRET0000000A"; car.plate = "AB-123-CD"
        longHistory(car, count: 2)
        bed.environment.dataDidChange()
        let all = Set(bed.logbook.fetch(ServiceRecord.self).map(\.uid))

        var options = DossierOptions()
        options.includeVIN = true
        options.includeNotes = true
        options.includePrices = false
        options.includeProviders = false
        let result = try ResaleDossier.render(ResaleDossier.content(vehicle: car, logbook: bed.logbook, selected: all, options: options))
        defer { ResaleDossier.discard(result.url) }
        let pdf = try text(of: result.url)
        XCTAssertTrue(pdf.text.contains("VF0SECRET0000000A"))
        XCTAssertTrue(pdf.text.contains("NOTE PRIVÉE"))
        XCTAssertFalse(pdf.text.contains("AB-123-CD"))
        XCTAssertFalse(pdf.text.contains("Garage de l’Été"))
        XCTAssertFalse(pdf.text.contains("12"), "aucun prix quand les prix sont exclus")

        // Sélection des entretiens : un seul retenu.
        let one = try XCTUnwrap(bed.logbook.fetch(ServiceRecord.self).first)
        let content = ResaleDossier.content(vehicle: car, logbook: bed.logbook, selected: [one.uid], options: DossierOptions())
        XCTAssertEqual(content.services.count, 1)
    }

    func testRemorqueSansCompteurEtBateauEnHeures() throws {
        let trailer = bed.vehicle("Remorque", .trailer)
        bed.service(trailer, on: date(2026, 5, 1), category: .bearings, minor: 9_800)
        let boat = bed.vehicle("Semi-rigide", .boat)
        bed.service(boat, on: date(2026, 6, 1), category: .impeller, minor: 32_000, hours: 298)
        bed.logbook.context.insert(Reading(vehicleUID: boat.uid, kind: .hours, date: date(2026, 11, 1), value: 312.5))
        bed.environment.dataDidChange()

        let trailerContent = ResaleDossier.content(
            vehicle: trailer, logbook: bed.logbook, selected: Set(bed.logbook.fetch(ServiceRecord.self).map(\.uid)), options: DossierOptions())
        XCTAssertFalse(trailerContent.facts.contains { $0.label == String(localized: "Distance au compteur") || $0.label == String(localized: "Heures d’utilisation") })
        XCTAssertFalse(trailerContent.facts.contains { $0.label == String(localized: "Énergie") })
        XCTAssertEqual(trailerContent.services.first?.meter, "")
        let trailerPDF = try ResaleDossier.render(trailerContent)
        defer { ResaleDossier.discard(trailerPDF.url) }
        XCTAssertEqual(try text(of: trailerPDF.url).pages, 1)

        let boatContent = ResaleDossier.content(
            vehicle: boat, logbook: bed.logbook, selected: Set(bed.logbook.fetch(ServiceRecord.self).map(\.uid)), options: DossierOptions())
        XCTAssertTrue(boatContent.facts.contains { $0.label == String(localized: "Heures d’utilisation") && $0.value.contains("312") })
        XCTAssertFalse(boatContent.facts.contains { $0.label == String(localized: "Distance au compteur") })
        XCTAssertTrue(boatContent.services.first?.meter.hasSuffix(" h") ?? false)
        let boatPDF = try ResaleDossier.render(boatContent)
        defer { ResaleDossier.discard(boatPDF.url) }
        XCTAssertTrue(try text(of: boatPDF.url).text.contains("298 h"))
    }

    func testJustificatifsPDFMultipagesEtImages() throws {
        let car = bed.vehicle("Voiture", .car)
        let service = bed.service(car, on: date(2026, 3, 3), minor: 19_788, currency: "EUR")
        let directory = try Fixtures.temporaryDirectory()
        let pdfFile = try bed.environment.files.importFile(at: try Fixtures.textPDF(Fixtures.eurLines, pages: 3, to: directory))
        let imageFile = try bed.environment.files.importImage(Fixtures.image(Fixtures.xpfLines), originalName: "photo.jpg")
        bed.logbook.addAttachment(pdfFile, owner: .service, ownerUID: service.uid)
        bed.logbook.addAttachment(imageFile, owner: .service, ownerUID: service.uid)
        bed.environment.dataDidChange()

        let without = try ResaleDossier.render(ResaleDossier.content(vehicle: car, logbook: bed.logbook, selected: [service.uid], options: DossierOptions()))
        defer { ResaleDossier.discard(without.url) }
        XCTAssertEqual(without.pages, 1, "les justificatifs sont exclus par défaut")

        var options = DossierOptions()
        options.includeAttachments = true
        let with = try ResaleDossier.render(ResaleDossier.content(vehicle: car, logbook: bed.logbook, selected: [service.uid], options: options))
        defer { ResaleDossier.discard(with.url) }
        // 1 page de dossier + 3 pages du PDF joint + 1 page pour l'image.
        XCTAssertEqual(with.pages, 5)
        XCTAssertTrue(try text(of: with.url).text.contains("ATELIER MECANIQUE EXEMPLE"))
    }

    func testRecapitulatifDInspection() throws {
        let inspection = Inspection(title: "Annonce d’été", kind: .boat, currency: "XPF")
        inspection.askingPriceMinor = 1_800_000
        bed.logbook.context.insert(inspection)
        for (index, item) in InspectionTemplate.items(for: .boat).enumerated() {
            let created = InspectionItem(inspectionUID: inspection.uid, section: item.section, templateKey: item.key, position: index)
            created.state = index % 3 == 0 ? .observed : (index % 3 == 1 ? .notApplicable : .toCheck)
            bed.logbook.context.insert(created)
        }
        let repair = InspectionRepair(inspectionUID: inspection.uid, label: "Anodes", currency: "EUR", position: 0)
        repair.amountMinor = 12_000
        bed.logbook.context.insert(repair)
        bed.environment.dataDidChange()

        let states = bed.logbook.items(inspectionUID: inspection.uid).map(\.state)
        let progress = InspectionProgress.compute(states)
        XCTAssertEqual(progress.applicable, states.filter { $0 != .notApplicable }.count)
        // Budget : totaux séparés par devise.
        let budget = InspectionBudget.totals(askingMinor: inspection.askingPriceMinor, currency: inspection.currency, repairs: bed.logbook.repairs(inspectionUID: inspection.uid))
        XCTAssertEqual(budget.amount("XPF"), 1_800_000)
        XCTAssertEqual(budget.amount("EUR"), 12_000)

        let result = try InspectionExport.render(inspection: inspection, logbook: bed.logbook)
        defer { ResaleDossier.discard(result.url) }
        let pdf = try text(of: result.url)
        XCTAssertTrue(pdf.text.contains("Annonce d’été"))
        XCTAssertTrue(pdf.text.contains("\(progress.observed) / \(progress.applicable)"))
    }
}
