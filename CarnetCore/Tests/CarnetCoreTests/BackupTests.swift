import XCTest
@testable import CarnetCore

final class BackupTests: XCTestCase {
    private var root: URL!
    private var files: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("carnet-tests-\(UUID().uuidString)")
        files = root.appendingPathComponent("pieces")
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func sample() throws -> LogbookData {
        let vehicle = UUID(), service = UUID(), document = UUID(), inspection = UUID()
        let invoice = Data("facture fictive €".utf8)
        let photo = Data((0..<2_000).map { UInt8($0 % 251) })
        try invoice.write(to: files.appendingPathComponent("a1.pdf"))
        try photo.write(to: files.appendingPathComponent("photo-1.jpg"))
        try Data().write(to: files.appendingPathComponent("vide.jpg"))

        var data = LogbookData()
        data.vehicles = [VehicleDTO(id: vehicle, name: "Scooter de démo", kind: "scooter", energy: "combustion", vin: "VINFICTIF000000001",
                                    photoFile: "photo-1.jpg", meterConfig: "distance", distanceUnit: "kilometers", createdAt: day(2026, 1, 1))]
        data.readings = [ReadingDTO(id: UUID(), vehicleID: vehicle, kind: "distance", date: day(2026, 11, 15), value: 12_480,
                                    createdAt: day(2026, 11, 15), sourceKind: "service", sourceID: service)]
        data.services = [ServiceDTO(id: service, vehicleID: vehicle, date: day(2026, 11, 15), category: "variator", provider: "Garage du Lagon Fictif",
                                    amountMinor: 27_572, currency: "XPF", createdAt: day(2026, 11, 15),
                                    lines: [ServiceLineDTO(id: UUID(), kind: "part", label: "Courroie", reference: "CV-125-A", amountMinor: 6_900, position: 0)])]
        data.expenses = [ExpenseDTO(id: UUID(), vehicleID: vehicle, date: day(2026, 2, 1), category: "insurance", amountMinor: 0, currency: "EUR", createdAt: day(2026, 2, 1))]
        data.fuels = [FuelDTO(id: UUID(), vehicleID: vehicle, date: day(2026, 3, 1), liters: 6.4, isFull: true, amountMinor: nil, currency: "XPF", createdAt: day(2026, 3, 1))]
        data.charges = [ChargeDTO(id: UUID(), vehicleID: vehicle, date: day(2026, 3, 2), kWh: 0, amountMinor: 0, currency: "USD", createdAt: day(2026, 3, 2))]
        data.documents = [DocumentDTO(id: document, vehicleID: vehicle, section: "insurance", title: "Attestation", expiry: day(2027, 1, 1), createdAt: day(2026, 1, 1))]
        data.reminders = [ReminderDTO(id: UUID(), vehicleID: vehicle, title: "Assurance", dueDate: day(2027, 1, 1), createdAt: day(2026, 1, 1), documentID: document)]
        data.inspections = [InspectionDTO(id: inspection, title: "Annonce bateau", kind: "boat", currency: "XPF", createdAt: day(2026, 5, 5),
                                          items: [InspectionItemDTO(id: UUID(), section: "exterior", templateKey: "boat.hull", state: "observed", position: 0)],
                                          repairs: [InspectionRepairDTO(id: UUID(), label: "Anodes", amountMinor: 9_000, currency: "XPF", position: 0)])]
        data.attachments = [
            AttachmentDTO(id: UUID(), ownerKind: "service", ownerID: service, fileName: "a1.pdf", originalName: "Facture novembre.pdf",
                          mediaType: "pdf", byteCount: invoice.count, sha256: BackupFormat.sha256(invoice), createdAt: day(2026, 11, 15)),
            AttachmentDTO(id: UUID(), ownerKind: "inspection", ownerID: inspection, fileName: "vide.jpg", originalName: "coque.jpg",
                          mediaType: "image", byteCount: 0, sha256: BackupFormat.sha256(Data()), createdAt: day(2026, 5, 5)),
        ]
        data.settings = LogbookSettingsDTO(defaultCurrency: "XPF", selectedVehicleID: vehicle)
        return data
    }

    private func write(_ data: LogbookData) throws -> URL {
        let url = root.appendingPathComponent("carnet.\(BackupFormat.fileExtension)")
        try BackupWriter.write(data: data, filesDirectory: files, to: url, appVersion: "1.0", now: day(2026, 11, 29))
        return url
    }

    func testAllerRetourCompletAvecPieces() throws {
        let data = try sample()
        let url = try write(data)
        let archive = try BackupArchive.open(url)
        XCTAssertEqual(archive.data, data)
        XCTAssertEqual(archive.manifest.formatVersion, 1)
        XCTAssertEqual(archive.manifest.counts["vehicles"], 1)
        XCTAssertEqual(archive.manifest.files.map(\.name), ["a1.pdf", "photo-1.jpg", "vide.jpg"])
        let out = root.appendingPathComponent("restaure")
        try archive.extractFiles(to: out)
        for name in ["a1.pdf", "photo-1.jpg", "vide.jpg"] {
            XCTAssertEqual(try Data(contentsOf: out.appendingPathComponent(name)), try Data(contentsOf: files.appendingPathComponent(name)))
        }
    }

    func testDatesRestitueesSansPerte() throws {
        var data = try sample()
        // Des instants précis à la fraction de microseconde près, comme ceux créés par l'app.
        data.vehicles[0].createdAt = Date(timeIntervalSince1970: 1_796_000_000.123_456_789)
        data.readings[0].createdAt = Date(timeIntervalSinceReferenceDate: 817_000_000.987_654_321)
        data.services[0].date = Date(timeIntervalSince1970: 0.1 + 0.2)
        let archive = try BackupArchive.open(try write(data))
        XCTAssertEqual(archive.data, data)
        XCTAssertEqual(archive.data.vehicles[0].createdAt.timeIntervalSinceReferenceDate.bitPattern, data.vehicles[0].createdAt.timeIntervalSinceReferenceDate.bitPattern)
    }

    func testFichierQuelconqueRefuse() throws {
        let url = root.appendingPathComponent("photo.jpg")
        try Data("ceci n'est pas une sauvegarde, juste du texte".utf8).write(to: url)
        XCTAssertThrowsError(try BackupArchive.open(url)) { XCTAssertEqual($0 as? BackupError, .notABackup) }
        try Data().write(to: url)
        XCTAssertThrowsError(try BackupArchive.open(url)) { XCTAssertEqual($0 as? BackupError, .notABackup) }
    }

    func testFichierTronqueRefuse() throws {
        let url = try write(try sample())
        let whole = try Data(contentsOf: url)
        try whole.prefix(whole.count - 500).write(to: url)
        XCTAssertThrowsError(try BackupArchive.open(url)) { XCTAssertEqual($0 as? BackupError, .truncated) }
    }

    func testDonneesAltereesRefusees() throws {
        let url = try write(try sample())
        var bytes = try Data(contentsOf: url)
        let archive = try BackupArchive.open(url)
        // Un octet modifié au milieu des données JSON.
        let index = Int(archive.filesOffset) - archive.manifest.dataByteCount / 2
        bytes[index] = bytes[index] == 0x41 ? 0x42 : 0x41
        try bytes.write(to: url)
        XCTAssertThrowsError(try BackupArchive.open(url)) { XCTAssertEqual($0 as? BackupError, .corrupted("data")) }
    }

    func testPieceAltereeDetecteeALExtraction() throws {
        let url = try write(try sample())
        var bytes = try Data(contentsOf: url)
        bytes[bytes.count - 10] ^= 0xFF
        try bytes.write(to: url)
        let archive = try BackupArchive.open(url)
        XCTAssertThrowsError(try archive.extractFiles(to: root.appendingPathComponent("x"))) {
            XCTAssertEqual($0 as? BackupError, .corrupted("photo-1.jpg"))
        }
    }

    func testVersionFutureRefusee() throws {
        let data = try sample()
        let url = try write(data)
        let archive = try BackupArchive.open(url)
        var manifest = archive.manifest
        manifest.formatVersion = 99
        let header = try BackupFormat.encoder().encode(manifest)
        let original = try Data(contentsOf: url)
        var rebuilt = BackupFormat.signature
        var length = UInt32(header.count).bigEndian
        rebuilt.append(Data(bytes: &length, count: 4))
        rebuilt.append(header)
        rebuilt.append(original.suffix(from: Int(archive.filesOffset) - archive.manifest.dataByteCount))
        try rebuilt.write(to: url)
        XCTAssertThrowsError(try BackupArchive.open(url)) { XCTAssertEqual($0 as? BackupError, .unsupportedVersion(99)) }
    }

    func testCheminsDangereuxRefuses() throws {
        XCTAssertFalse(BackupFormat.isSafeFileName("../secret"))
        XCTAssertFalse(BackupFormat.isSafeFileName("/etc/passwd"))
        XCTAssertFalse(BackupFormat.isSafeFileName("dossier/fichier.pdf"))
        XCTAssertFalse(BackupFormat.isSafeFileName(".."))
        XCTAssertFalse(BackupFormat.isSafeFileName(".cache"))
        XCTAssertFalse(BackupFormat.isSafeFileName(""))
        XCTAssertFalse(BackupFormat.isSafeFileName("fichier accentué.pdf"))
        XCTAssertTrue(BackupFormat.isSafeFileName("3F2504E0-4F89-11D3-9A0C-0305E82C3301.pdf"))
        var data = try sample()
        data.attachments[0].fileName = "../a1.pdf"
        XCTAssertEqual(BackupValidator.problem(in: data), "attachment name")
        XCTAssertThrowsError(try write(data))
    }

    func testRelationsVerifiees() throws {
        var orphan = try sample()
        orphan.services[0].vehicleID = UUID()
        XCTAssertEqual(BackupValidator.problem(in: orphan), "orphan service")

        var duplicate = try sample()
        duplicate.vehicles.append(duplicate.vehicles[0])
        XCTAssertEqual(BackupValidator.problem(in: duplicate), "duplicate vehicle id")

        var badOwner = try sample()
        badOwner.attachments[0].ownerID = UUID()
        XCTAssertEqual(BackupValidator.problem(in: badOwner), "orphan attachment")

        var badEnum = try sample()
        badEnum.vehicles[0].kind = "vaisseau"
        XCTAssertEqual(BackupValidator.problem(in: badEnum), "vehicle enum")

        var negative = try sample()
        negative.readings[0].value = -5
        XCTAssertEqual(BackupValidator.problem(in: negative), "reading value")

        var shared = try sample()
        shared.attachments[1].fileName = "a1.pdf"
        XCTAssertEqual(BackupValidator.problem(in: shared), "shared attachment file")

        XCTAssertNil(BackupValidator.problem(in: try sample()))
        XCTAssertNil(BackupValidator.problem(in: LogbookData()))
    }

    func testPieceManquanteALEcriture() throws {
        let data = try sample()
        try FileManager.default.removeItem(at: files.appendingPathComponent("a1.pdf"))
        XCTAssertThrowsError(try write(data)) { XCTAssertEqual($0 as? BackupError, .missingFile("a1.pdf")) }
    }

    func testLimitesDeTaille() throws {
        let data = try sample()
        var limits = BackupLimits()
        limits.maxFileBytes = 100
        let url = root.appendingPathComponent("petit.garago")
        XCTAssertThrowsError(try BackupWriter.write(data: data, filesDirectory: files, to: url, appVersion: "1.0", limits: limits))
        let normal = try write(data)
        var strict = BackupLimits()
        strict.maxDataBytes = 10
        XCTAssertThrowsError(try BackupArchive.open(normal, limits: strict)) { XCTAssertEqual($0 as? BackupError, .tooLarge) }
    }

    func testAnnulationPendantLExtraction() throws {
        let archive = try BackupArchive.open(try write(try sample()))
        XCTAssertThrowsError(try archive.extractFiles(to: root.appendingPathComponent("y"), isCancelled: { true })) {
            XCTAssertEqual($0 as? BackupError, .cancelled)
        }
    }

    func testCarnetVide() throws {
        let url = try write(LogbookData())
        let archive = try BackupArchive.open(url)
        XCTAssertEqual(archive.data, LogbookData())
        XCTAssertTrue(archive.manifest.files.isEmpty)
    }
}
