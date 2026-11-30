import CarnetCore
import SwiftData
import UIKit
import XCTest
@testable import Garago

/// Environnement de test : carnet dans un dossier temporaire, réglages isolés, droit Pro simulé.
@MainActor
final class TestBed {
    let root: URL
    let suite: String
    let defaults: UserDefaults
    var environment: AppEnvironment

    init(pro: Bool = true) {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("carnet-test-\(UUID().uuidString)", isDirectory: true)
        suite = "test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite) ?? .standard
        environment = AppEnvironment(location: StoreLocation(root: root), settings: AppSettings(defaults: defaults), pro: ProStore(defaults: defaults, simulated: pro))
        environment.scheduler = ReminderScheduler(client: FakeNotificationClient())
        environment.open()
    }

    /// Simule une relance de l'app : nouvel environnement sur le même dossier.
    func relaunch(pro: Bool = true) {
        environment = AppEnvironment(location: StoreLocation(root: root), settings: AppSettings(defaults: defaults), pro: ProStore(defaults: defaults, simulated: pro))
        environment.scheduler = ReminderScheduler(client: FakeNotificationClient())
        environment.open()
    }

    var logbook: Logbook {
        guard let logbook = environment.logbook else { fatalError("carnet non ouvert") }
        return logbook
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    @discardableResult
    func vehicle(_ name: String, _ kind: VehicleKind, unit: DistanceUnit = .kilometers) -> Vehicle {
        let vehicle = Vehicle(name: name, kind: kind)
        vehicle.distanceUnit = unit
        logbook.context.insert(vehicle)
        return vehicle
    }

    @discardableResult
    func service(_ vehicle: Vehicle, on date: Date, category: ServiceCategory = .service, minor: Int? = nil, currency: String = "XPF",
                 km: Double? = nil, hours: Double? = nil) -> ServiceRecord {
        let service = ServiceRecord(vehicleUID: vehicle.uid, date: date, category: category, currency: currency)
        service.amountMinor = minor
        logbook.context.insert(service)
        logbook.setLinkedReading(vehicleUID: vehicle.uid, source: .service, sourceUID: service.uid, date: date, kind: .distance, value: km, confirmedDrop: false)
        logbook.setLinkedReading(vehicleUID: vehicle.uid, source: .service, sourceUID: service.uid, date: date, kind: .hours, value: hours, confirmedDrop: false)
        return service
    }
}

func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    components.hour = 12
    return Calendar.current.date(from: components) ?? Date()
}

/// Centre de notifications simulé.
final class FakeNotificationClient: NotificationClient, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: (title: String, body: String, date: DateComponents)] = [:]
    private var state: NotificationPermission
    private(set) var addCount = 0

    init(permission: NotificationPermission = .granted) {
        state = permission
    }

    func setPermission(_ permission: NotificationPermission) {
        lock.withLock { state = permission }
    }

    var pending: [String: (title: String, body: String, date: DateComponents)] {
        lock.withLock { return storage }
    }

    func permission() async -> NotificationPermission {
        lock.withLock { return state }
    }

    func requestPermission() async -> Bool {
        lock.withLock { if state == .notDetermined { state = .granted } }
        return state == .granted
    }

    func pendingIdentifiers() async -> [String] {
        lock.withLock { return Array(storage.keys) }
    }

    func add(identifier: String, title: String, body: String, date: DateComponents) async throws {
        lock.withLock { storage[identifier] = (title, body, date) }
        addCount += 1
    }

    func remove(identifiers: [String]) async {
        lock.withLock { for identifier in identifiers { storage[identifier] = nil } }
    }
}

/// Documents fictifs générés pour les tests de lecture.
enum Fixtures {
    static let xpfLines: [(String, String)] = [
        ("GARAGE DU LAGON FICTIF", ""), ("BP 0000 - 98700 Papeete", ""), ("FACTURE N° F-2026-0412", ""),
        ("Date : 15/11/2026", ""), ("Scooter 125 - Kilométrage : 12 480 km", ""), ("", ""),
        ("Révision 12 000 km", "8 500"), ("Courroie de variateur réf. CV-125-A", "6 900"), ("Main-d'œuvre 1,5 h", "9 000"), ("", ""),
        ("Total HT", "24 400 F CFP"), ("TVA 13 %", "3 172 F CFP"), ("TOTAL TTC", "27 572 F CFP"),
    ]

    static let eurLines: [(String, String)] = [
        ("ATELIER MECANIQUE EXEMPLE", ""), ("12 rue Inventée, 75000 Paris", ""), ("Facture du 03/03/2026", ""),
        ("Compteur : 84 215 km", ""), ("", ""),
        ("Plaquettes de frein avant", "89,90 €"), ("Main d'oeuvre", "75,00 €"), ("", ""),
        ("Sous-total HT", "164,90 €"), ("TVA 20 %", "32,98 €"), ("Net à payer", "197,88 €"),
    ]

    static let dollarLines: [(String, String)] = [
        ("ISLAND MOTOR WORKS SAMPLE", ""), ("INVOICE 10442", ""), ("Date: 04/05/2026", ""), ("", ""),
        ("Oil change and filter", "$ 85.00"), ("Sales tax", "$ 6.80"), ("Amount due", "$ 91.80"), ("Odometer: 45,230 mi", ""),
    ]

    @MainActor
    static func image(_ lines: [(String, String)]) -> UIImage {
        DemoData.invoiceImage(lines: lines)
    }

    static func write(_ image: UIImage, to directory: URL, name: String = "facture.jpg") throws -> URL {
        let url: URL = directory.appendingPathComponent(name)
        try XCTUnwrap(image.jpegData(compressionQuality: 0.9)).write(to: url)
        return url
    }

    /// PDF avec une vraie couche de texte.
    static func textPDF(_ lines: [(String, String)], pages: Int = 1, to directory: URL, name: String = "facture-texte.pdf") throws -> URL {
        let url: URL = directory.appendingPathComponent(name)
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        try UIGraphicsPDFRenderer(bounds: bounds).writePDF(to: url) { context in
            for _ in 0..<pages {
                context.beginPage()
                var y: CGFloat = 60
                for line in lines {
                    let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.black]
                    ("\(line.0)   \(line.1)" as NSString).draw(at: CGPoint(x: 50, y: y), withAttributes: attributes)
                    y += 26
                }
            }
        }
        return url
    }

    /// PDF « scanné » : chaque page est une image, sans couche de texte.
    @MainActor
    static func scannedPDF(_ lines: [(String, String)], to directory: URL, name: String = "facture-scan.pdf") throws -> URL {
        let url: URL = directory.appendingPathComponent(name)
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        let picture: UIImage = image(lines)
        try UIGraphicsPDFRenderer(bounds: bounds).writePDF(to: url) { context in
            context.beginPage()
            picture.draw(in: bounds)
        }
        return url
    }

    static func temporaryDirectory() throws -> URL {
        let url: URL = FileManager.default.temporaryDirectory.appendingPathComponent("fixtures-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
