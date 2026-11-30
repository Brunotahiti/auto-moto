import CarnetCore
import StoreKit
import StoreKitTest
import XCTest
@testable import Garago

@MainActor
final class ReminderSchedulerTests: XCTestCase {
    private let now = date(2026, 11, 29)

    private func notice(_ id: UUID, _ title: String, due: Date, done: Bool = false) -> ReminderNotice {
        ReminderNotice(id: id, title: title, vehicleName: "Berline", dueDate: due, isCompleted: done)
    }

    func testProgrammationSansDoublon() async {
        let client = FakeNotificationClient()
        let scheduler = ReminderScheduler(client: client)
        let a = UUID(), b = UUID()
        let notices = [notice(a, "Contrôle technique", due: date(2026, 12, 20)), notice(b, "Assurance", due: date(2026, 12, 2))]
        await scheduler.sync(notices, now: now)
        // a : J-7 et jour J ; b : jour J seulement.
        XCTAssertEqual(client.pending.count, 3)
        XCTAssertEqual(client.pending[NotificationPlanner.identifier(a, .dueDay)]?.title, "Contrôle technique")
        XCTAssertEqual(client.pending[NotificationPlanner.identifier(a, .dueDay)]?.date.hour, 9)
        await scheduler.sync(notices, now: now)
        await scheduler.sync(notices, now: now)
        XCTAssertEqual(client.pending.count, 3, "replanifier ne crée pas de doublon")
    }

    func testReeditionAchevementEtSuppression() async {
        let client = FakeNotificationClient()
        let scheduler = ReminderScheduler(client: client)
        let a = UUID(), b = UUID()
        await scheduler.sync([notice(a, "Contrôle technique", due: date(2026, 12, 20)), notice(b, "Assurance", due: date(2026, 12, 2))], now: now)

        // Réédition : nouvelle date et nouveau titre.
        await scheduler.sync([notice(a, "CT décalé", due: date(2027, 1, 15)), notice(b, "Assurance", due: date(2026, 12, 2))], now: now)
        XCTAssertEqual(client.pending[NotificationPlanner.identifier(a, .dueDay)]?.title, "CT décalé")
        XCTAssertEqual(client.pending[NotificationPlanner.identifier(a, .dueDay)]?.date.month, 1)
        XCTAssertEqual(client.pending.count, 3)

        // Achèvement : les notifications du rappel terminé sont retirées.
        await scheduler.sync([notice(a, "CT décalé", due: date(2027, 1, 15), done: true), notice(b, "Assurance", due: date(2026, 12, 2))], now: now)
        XCTAssertEqual(Set(client.pending.keys), [NotificationPlanner.identifier(b, .dueDay)])

        // Suppression : plus rien en attente.
        await scheduler.sync([], now: now)
        XCTAssertTrue(client.pending.isEmpty)
    }

    func testRefusDesNotifications() async {
        let client = FakeNotificationClient(permission: .denied)
        let scheduler = ReminderScheduler(client: client)
        await scheduler.sync([notice(UUID(), "Assurance", due: date(2026, 12, 20))], now: now)
        XCTAssertTrue(client.pending.isEmpty)
        XCTAssertEqual(client.addCount, 0)
        // Autorisation retirée après coup : les notifications déjà programmées sont enlevées.
        client.setPermission(.granted)
        await scheduler.sync([notice(UUID(), "Assurance", due: date(2026, 12, 20))], now: now)
        XCTAssertFalse(client.pending.isEmpty)
        client.setPermission(.denied)
        await scheduler.sync([notice(UUID(), "Assurance", due: date(2026, 12, 20))], now: now)
        XCTAssertTrue(client.pending.isEmpty)
    }

    func testLeRappelResteVisibleQuandLesNotificationsSontRefusees() async {
        let bed = TestBed()
        defer { bed.cleanup() }
        bed.environment.scheduler = ReminderScheduler(client: FakeNotificationClient(permission: .denied))
        let car = bed.vehicle("Voiture", .car)
        let reminder = Reminder(vehicleUID: car.uid, title: "Assurance")
        reminder.dueDate = Calendar.current.date(byAdding: .day, value: 5, to: Date())
        bed.logbook.context.insert(reminder)
        bed.environment.dataDidChange()
        XCTAssertEqual(bed.logbook.openReminders(vehicleUID: car.uid).first?.status.state, .soon)
    }

    func testRestaurationReprogrammeLesRappels() async throws {
        let source = TestBed()
        defer { source.cleanup() }
        let car = source.vehicle("Voiture", .car)
        let reminder = Reminder(vehicleUID: car.uid, title: "Assurance")
        reminder.dueDate = Calendar.current.date(byAdding: .day, value: 40, to: Date())
        source.logbook.context.insert(reminder)
        source.environment.dataDidChange()
        let url = try BackupService.export(source.environment)
        defer { BackupService.discardTemporary(url) }

        let target = TestBed()
        defer { target.cleanup() }
        let client = FakeNotificationClient()
        target.environment.scheduler = ReminderScheduler(client: client)
        let old = target.vehicle("Ancienne", .car)
        let oldReminder = Reminder(vehicleUID: old.uid, title: "Ancien rappel")
        oldReminder.dueDate = Calendar.current.date(byAdding: .day, value: 20, to: Date())
        target.logbook.context.insert(oldReminder)
        target.environment.dataDidChange()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(client.pending.keys.contains(NotificationPlanner.identifier(oldReminder.uid, .dueDay)))

        try BackupService.restore(try BackupService.inspect(pickedURL: url), into: target.environment)
        try await Task.sleep(for: .milliseconds(300))
        // Après restauration : uniquement les notifications du carnet restauré.
        XCTAssertEqual(Set(client.pending.keys), [NotificationPlanner.identifier(reminder.uid, .dueDay), NotificationPlanner.identifier(reminder.uid, .ahead)])
    }
}

/// Achat Pro avec StoreKit Test (configuration locale `Produits.storekit`).
@MainActor
final class ProStoreTests: XCTestCase {
    private var session: SKTestSession!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "Produits")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        suite = "test.pro.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        session.clearTransactions()
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeStore() async -> ProStore {
        let store = ProStore(defaults: defaults)
        // AppStore.sync() demande la connexion au compte Apple : hors de portée d'un test automatique.
        store.synchronize = {}
        await store.refreshEntitlements()
        await store.loadProduct()
        return store
    }

    func testChargementDuProduitEtPrixLocalise() async {
        let store = await makeStore()
        XCTAssertEqual(store.productState, .loaded)
        XCTAssertNotNil(store.displayPrice)
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(store.entitlementsChecked)
    }

    func testAchatReussiPuisRelance() async {
        let store = await makeStore()
        var changes: [Bool] = []
        store.onEntitlementChange = { changes.append($0) }
        let outcome = await store.purchase()
        XCTAssertEqual(outcome, .success)
        XCTAssertTrue(store.isPro)
        XCTAssertEqual(changes, [true])
        // Relance : le droit est relu depuis StoreKit.
        let relaunched = ProStore(defaults: defaults)
        XCTAssertTrue(relaunched.isPro, "dernier droit connu disponible dès le lancement")
        await relaunched.refreshEntitlements()
        XCTAssertTrue(relaunched.isPro)
    }

    func testAchatEchoue() async {
        session.failTransactionsEnabled = true
        session.failureError = .unknown
        let store = await makeStore()
        let outcome = await store.purchase()
        XCTAssertEqual(outcome, .failed)
        XCTAssertFalse(store.isPro)
    }

    func testAchatEnAttentePuisApprouve() async throws {
        session.askToBuyEnabled = true
        let store = await makeStore()
        store.start()
        let outcome = await store.purchase()
        XCTAssertEqual(outcome, .pending)
        XCTAssertFalse(store.isPro, "rien n'est déverrouillé tant que l'achat n'est pas approuvé")
        let pending = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: pending.identifier)
        // L'approbation arrive par Transaction.updates.
        for _ in 0..<50 where !store.isPro { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(store.isPro)
    }

    func testRestauration() async {
        let first = await makeStore()
        _ = await first.purchase()
        // Nouvel appareil : aucun droit en cache.
        defaults.removePersistentDomain(forName: suite)
        let other = ProStore(defaults: defaults)
        other.synchronize = {}
        XCTAssertFalse(other.isPro)
        let outcome = await other.restore()
        XCTAssertEqual(outcome, .restored)
        XCTAssertTrue(other.isPro)
    }

    func testRestaurationImpossibleConserveLeDroit() async {
        let store = await makeStore()
        _ = await store.purchase()
        store.synchronize = { throw URLError(.notConnectedToInternet) }
        let outcome = await store.restore()
        XCTAssertEqual(outcome, .restored)
        XCTAssertTrue(store.isPro, "une restauration qui échoue n'efface pas un droit valide")
        let empty = ProStore(defaults: UserDefaults(suiteName: suite + ".vide") ?? .standard)
        session.clearTransactions()
        empty.synchronize = { throw URLError(.notConnectedToInternet) }
        let failed = await empty.restore()
        XCTAssertEqual(failed, .failed)
    }

    func testRestaurationSansAchat() async {
        let store = await makeStore()
        let outcome = await store.restore()
        XCTAssertEqual(outcome, .nothingToRestore)
        XCTAssertFalse(store.isPro)
    }

    func testRemboursementRevoqueLeDroit() async throws {
        let store = await makeStore()
        store.start()
        _ = await store.purchase()
        XCTAssertTrue(store.isPro)
        var changes: [Bool] = []
        store.onEntitlementChange = { changes.append($0) }
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)
        // Le remboursement arrive par Transaction.updates ; l'app relit aussi ses droits à chaque retour au premier plan.
        for _ in 0..<50 where store.isPro {
            try await Task.sleep(for: .milliseconds(100))
            await store.refreshEntitlements()
        }
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(changes, [false])
        // Relance après révocation : toujours gratuit.
        let relaunched = ProStore(defaults: defaults)
        await relaunched.refreshEntitlements()
        XCTAssertFalse(relaunched.isPro)
    }

    func testErreurDeChargementDuPrixNEffacePasLeDroit() async {
        let store = await makeStore()
        _ = await store.purchase()
        XCTAssertTrue(store.isPro)
        // Le produit devient introuvable (réseau, App Store indisponible…).
        session.clearTransactions()
        let offline = ProStore(defaults: defaults, simulated: nil)
        XCTAssertTrue(offline.isPro, "le dernier droit connu reste affiché tant que StoreKit n'a pas répondu")
    }

    func testDroitSimuleReserveAuxTests() async {
        let simulated = ProStore(defaults: defaults, simulated: true)
        simulated.start()
        XCTAssertTrue(simulated.isPro)
        let outcome = await simulated.purchase()
        XCTAssertEqual(outcome, .unavailable)
    }
}
