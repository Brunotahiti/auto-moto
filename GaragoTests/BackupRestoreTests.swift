import CarnetCore
import SwiftData
import XCTest
@testable import Garago

@MainActor
final class BackupRestoreTests: XCTestCase {
    private var bed: TestBed!

    override func setUp() async throws { bed = TestBed() }
    override func tearDown() async throws { bed.cleanup() }

    /// Remplit un carnet complet : tous les types de fiches, avec pièces jointes.
    @discardableResult
    private func fill(_ bed: TestBed, name: String = "Scooter 125") throws -> [String] {
        let scooter = bed.vehicle(name, .scooter)
        scooter.vin = "VINFICTIF000000001"; scooter.plate = "000-DEMO"
        let photo = try bed.environment.files.importImage(Fixtures.image(Fixtures.eurLines), originalName: "photo.jpg")
        scooter.photoFile = photo.fileName
        let service = bed.service(scooter, on: date(2026, 11, 15), category: .variator, minor: 27_572, km: 12_480)
        let line = ServiceLine(serviceUID: service.uid, kind: .part, label: "Courroie", position: 0)
        line.reference = "CV-125-A"; line.amountMinor = 6_900
        bed.logbook.context.insert(line)
        let invoice = try bed.environment.files.importFile(at: try Fixtures.textPDF(Fixtures.xpfLines, to: try Fixtures.temporaryDirectory()))
        bed.logbook.addAttachment(invoice, owner: .service, ownerUID: service.uid)
        let expense = Expense(vehicleUID: scooter.uid, date: date(2026, 2, 1), category: .insurance, currency: "EUR")
        expense.amountMinor = 0
        let fuel = Fuel(vehicleUID: scooter.uid, date: date(2026, 3, 1), liters: 6.4, isFull: true, currency: "XPF")
        let charge = Charge(vehicleUID: scooter.uid, date: date(2026, 3, 2), kWh: 2.5, currency: "USD")
        charge.amountMinor = 0
        let document = VehicleDocument(vehicleUID: scooter.uid, section: .insurance, title: "Attestation")
        document.expiry = date(2027, 1, 1)
        let reminder = Reminder(vehicleUID: scooter.uid, title: "Expiration : Attestation")
        reminder.documentUID = document.uid; reminder.dueDate = document.expiry
        let inspection = Inspection(title: "Annonce bateau", kind: .boat, currency: "XPF")
        let item = InspectionItem(inspectionUID: inspection.uid, section: .exterior, templateKey: "boat.hull", position: 0)
        item.state = .observed
        let repair = InspectionRepair(inspectionUID: inspection.uid, label: "Anodes", currency: "XPF", position: 0)
        repair.amountMinor = 9_000
        for model in [expense, fuel, charge, document, reminder, inspection, item, repair] as [any PersistentModel] { bed.logbook.context.insert(model) }
        bed.logbook.setLinkedReading(vehicleUID: scooter.uid, source: .fuel, sourceUID: fuel.uid, date: fuel.date, kind: .distance, value: 9_000, confirmedDrop: false)
        bed.environment.settings.defaultCurrency = "XPF"
        bed.environment.settings.selectedVehicleUID = scooter.uid
        bed.environment.dataDidChange()
        return [photo.fileName, invoice.fileName]
    }

    private func snapshot(_ bed: TestBed) -> LogbookData {
        bed.logbook.exportData(settings: bed.environment.settings.settingsDTO)
    }

    func testSauvegardeEtRestaurationCompletesAvecPieces() throws {
        let files = try fill(bed)
        let original = snapshot(bed)
        let url = try BackupService.export(bed.environment)
        defer { BackupService.discardTemporary(url) }
        XCTAssertEqual(url.pathExtension, "garago")

        let other = TestBed()
        defer { other.cleanup() }
        let archive = try BackupService.inspect(pickedURL: url)
        XCTAssertEqual(archive.manifest.counts["vehicles"], 1)
        XCTAssertEqual(archive.manifest.counts["attachments"], 1)
        try BackupService.restore(archive, into: other.environment)

        let restored = snapshot(other)
        XCTAssertEqual(restored.vehicles, original.vehicles)
        XCTAssertEqual(restored.readings, original.readings)
        XCTAssertEqual(restored.services, original.services)
        XCTAssertEqual(restored.expenses, original.expenses)
        XCTAssertEqual(restored.fuels, original.fuels)
        XCTAssertEqual(restored.charges, original.charges)
        XCTAssertEqual(restored.reminders, original.reminders)
        XCTAssertEqual(restored.documents, original.documents)
        XCTAssertEqual(restored.inspections, original.inspections)
        XCTAssertEqual(restored.attachments, original.attachments)
        XCTAssertEqual(restored.settings, original.settings)
        XCTAssertEqual(restored, original)
        for name in files {
            XCTAssertEqual(try Data(contentsOf: other.environment.files.url(for: name)), try Data(contentsOf: bed.environment.files.url(for: name)))
        }
        // Les droits d'achat ne font pas partie de la sauvegarde.
        XCTAssertFalse(String(decoding: try Data(contentsOf: url).prefix(4_000), as: UTF8.self).contains("pro.lifetime"))
        // Après relance, le carnet restauré est toujours là.
        other.relaunch()
        XCTAssertEqual(other.logbook.exportData(settings: nil).counts, original.counts)
    }

    func testRestaurationMixteRemplaceLeCarnetLocal() throws {
        try fill(bed)
        let url = try BackupService.export(bed.environment)
        defer { BackupService.discardTemporary(url) }

        let other = TestBed()
        defer { other.cleanup() }
        let oldFiles = try fill(other, name: "Ancien véhicule")
        other.vehicle("Deuxième ancien", .car)
        other.environment.dataDidChange()
        let oldGeneration = try XCTUnwrap(other.environment.generation)

        try BackupService.restore(try BackupService.inspect(pickedURL: url), into: other.environment)
        XCTAssertEqual(other.logbook.vehicles.map(\.name), ["Scooter 125"])
        XCTAssertEqual(other.logbook.fetch(Attachment.self).count, 1)
        // L'ancien carnet et ses pièces ont été retirés du disque.
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldGeneration.directory.path))
        XCTAssertNotEqual(other.environment.generation, oldGeneration)
        for name in oldFiles { XCTAssertFalse(other.environment.files.exists(name)) }
    }

    func testFichierInvalideRefuseSansToucherAuCarnet() throws {
        try fill(bed)
        let before = snapshot(bed)
        let directory = try Fixtures.temporaryDirectory()
        let bogus = directory.appendingPathComponent("faux.garago")
        try Data("pas une sauvegarde".utf8).write(to: bogus)
        XCTAssertThrowsError(try BackupService.inspect(pickedURL: bogus)) { error in
            XCTAssertEqual(error as? BackupError, .notABackup)
            XCTAssertFalse(BackupService.message(for: error).isEmpty)
        }
        // Une sauvegarde tronquée est refusée aussi.
        let url = try BackupService.export(bed.environment)
        let whole = try Data(contentsOf: url)
        let truncated = directory.appendingPathComponent("tronque.garago")
        try whole.prefix(whole.count / 2).write(to: truncated)
        XCTAssertThrowsError(try BackupService.inspect(pickedURL: truncated))
        XCTAssertEqual(snapshot(bed), before)
    }

    func testEchecProvoquePendantLaRestaurationPreserveLeCarnet() throws {
        let files = try fill(bed)
        let before = snapshot(bed)
        let generation = try XCTUnwrap(bed.environment.generation)

        let source = TestBed()
        defer { source.cleanup() }
        try fill(source, name: "Autre carnet")
        let url = try BackupService.export(source.environment)
        defer { BackupService.discardTemporary(url) }

        for point in [RestoreFailurePoint.afterExtraction, .afterInsert, .beforeSwitch] {
            let archive = try BackupService.inspect(pickedURL: url)
            XCTAssertThrowsError(try BackupService.restore(archive, into: bed.environment, failAt: point)) { error in
                XCTAssertEqual(error as? RestoreError, .provoked)
            }
            // Le carnet antérieur est intact, pièces comprises.
            XCTAssertEqual(snapshot(bed), before, "après un échec \(point)")
            XCTAssertEqual(bed.environment.generation, generation)
            for name in files { XCTAssertTrue(bed.environment.files.exists(name)) }
            // Aucune préparation abandonnée ne reste sur le disque.
            let leftovers = try FileManager.default.contentsOfDirectory(atPath: bed.root.path).filter { $0.hasPrefix("preparation-") }
            XCTAssertTrue(leftovers.isEmpty)
            // Y compris après relance de l'app.
            bed.relaunch()
            XCTAssertEqual(snapshot(bed), before, "après relance suivant un échec \(point)")
        }
    }

    func testPieceAltereeDansLaSauvegardePreserveLeCarnet() throws {
        try fill(bed)
        let before = snapshot(bed)
        let url = try BackupService.export(bed.environment)
        var bytes = try Data(contentsOf: url)
        bytes[bytes.count - 20] ^= 0xFF
        let directory = try Fixtures.temporaryDirectory()
        let damaged = directory.appendingPathComponent("abime.garago")
        try bytes.write(to: damaged)
        let archive = try BackupService.inspect(pickedURL: damaged)
        XCTAssertThrowsError(try BackupService.restore(archive, into: bed.environment))
        XCTAssertEqual(snapshot(bed), before)
        bed.relaunch()
        XCTAssertEqual(snapshot(bed), before)
    }

    func testInterruptionAvantLaBasculeNettoyeeAuLancement() throws {
        try fill(bed)
        let before = snapshot(bed)
        // L'app est fermée pendant une restauration : une préparation reste sur le disque.
        let abandoned = try bed.environment.location.makePreparation()
        try Data("x".utf8).write(to: abandoned.filesDirectory.appendingPathComponent("reste.jpg"))
        bed.relaunch()
        XCTAssertEqual(snapshot(bed), before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: abandoned.directory.path))
    }

    func testSuppressionDuCarnet() throws {
        let files = try fill(bed)
        try bed.environment.eraseLogbook()
        XCTAssertTrue(bed.logbook.vehicles.isEmpty)
        XCTAssertTrue(bed.logbook.exportData(settings: nil).counts.values.allSatisfy { $0 == 0 })
        XCTAssertNil(bed.environment.settings.selectedVehicleUID)
        for name in files { XCTAssertFalse(bed.environment.files.exists(name)) }
        bed.relaunch()
        XCTAssertTrue(bed.logbook.vehicles.isEmpty)
    }

    // MARK: - Emplacement du carnet

    func testPointeurPerduReconstruitSansReinitialiser() throws {
        try fill(bed)
        let before = snapshot(bed)
        try FileManager.default.removeItem(at: bed.root.appendingPathComponent("actif.json"))
        bed.relaunch()
        XCTAssertEqual(bed.environment.phase, .ready)
        XCTAssertEqual(snapshot(bed), before)
    }

    func testCarnetIntrouvableDonneUneErreurRecuperable() throws {
        try fill(bed)
        let generation = try XCTUnwrap(bed.environment.generation)
        let hidden = bed.root.appendingPathComponent("ailleurs")
        try FileManager.default.moveItem(at: generation.directory, to: hidden)
        bed.relaunch()
        // Erreur affichée, rien n'est recréé ni réinitialisé automatiquement.
        XCTAssertEqual(bed.environment.phase, .failed)
        XCTAssertNil(bed.environment.logbook)
        XCTAssertFalse(FileManager.default.fileExists(atPath: generation.directory.path))
        // Le problème résolu (dossier revenu), « Réessayer » rouvre le carnet intact.
        try FileManager.default.moveItem(at: hidden, to: generation.directory)
        bed.environment.open()
        XCTAssertEqual(bed.environment.phase, .ready)
        XCTAssertEqual(bed.logbook.vehicles.map(\.name), ["Scooter 125"])
    }

    func testCarnetIllisibleMisDeCoteALaDemande() throws {
        try fill(bed)
        let generation = try XCTUnwrap(bed.environment.generation)
        bed.environment.startFreshAfterFailure()
        XCTAssertEqual(bed.environment.phase, .ready)
        XCTAssertTrue(bed.logbook.vehicles.isEmpty)
        // L'ancien carnet est conservé sur le disque, pas supprimé.
        XCTAssertTrue(FileManager.default.fileExists(atPath: bed.root.appendingPathComponent("conserve-\(generation.name)").path))
    }
}
