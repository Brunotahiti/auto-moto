import XCTest
@testable import CarnetCore

final class ReadingsAndRemindersTests: XCTestCase {
    func testAncienneFactureNeRemplacePasUnReleveRecent() {
        let recent = reading(.distance, day(2026, 11, 15), 48_200, created: day(2026, 11, 15))
        // Facture de 2024 saisie aujourd'hui : créée après, mais datée avant.
        let old = reading(.distance, day(2024, 3, 2), 21_000, created: day(2026, 11, 29))
        XCTAssertEqual(Readings.current([recent, old], kind: .distance)?.value, 48_200)
        XCTAssertEqual(Readings.check(old, against: [recent]), .consistent)
    }

    func testOrdreStableADateIdentique() {
        let date = day(2026, 5, 1)
        let first = reading(.distance, date, 100, created: day(2026, 5, 1, hour: 8))
        let second = reading(.distance, date, 140, created: day(2026, 5, 1, hour: 9))
        XCTAssertEqual(Readings.current([second, first], kind: .distance)?.value, 140)
        XCTAssertEqual(Readings.current([first, second], kind: .distance)?.value, 140)
        // Même date, même création : l'identifiant départage, toujours dans le même sens.
        let a = MeterReading(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, kind: .hours, date: date, value: 5, createdAt: date)
        let b = MeterReading(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, kind: .hours, date: date, value: 9, createdAt: date)
        XCTAssertEqual(Readings.current([b, a], kind: .hours)?.id, b.id)
        XCTAssertEqual(Readings.current([a, b], kind: .hours)?.id, b.id)
    }

    func testBaisseDansLaChronologieDetectee() {
        let earlier = reading(.distance, day(2026, 1, 10), 30_000)
        let later = reading(.distance, day(2026, 6, 10), 36_000)
        let drop = reading(.distance, day(2026, 3, 1), 29_000)
        XCTAssertEqual(Readings.check(drop, against: [earlier, later]), .belowEarlier(earlier))
        let jump = reading(.distance, day(2026, 3, 1), 40_000)
        XCTAssertEqual(Readings.check(jump, against: [earlier, later]), .aboveLater(later))
        let fine = reading(.distance, day(2026, 3, 1), 33_000)
        XCTAssertEqual(Readings.check(fine, against: [earlier, later]), .consistent)
    }

    func testCompteursIndependants() {
        let km = reading(.distance, day(2026, 1, 10), 1_200)
        let hours = reading(.hours, day(2026, 2, 10), 310)
        XCTAssertEqual(Readings.current([km, hours], kind: .distance)?.value, 1_200)
        XCTAssertEqual(Readings.current([km, hours], kind: .hours)?.value, 310)
        XCTAssertNil(Readings.current([km], kind: .hours))
        XCTAssertEqual(Readings.check(reading(.hours, day(2026, 3, 1), 5), against: [km]), .consistent)
    }

    func testModifierSansSeComparerASoiMeme() {
        let existing = reading(.distance, day(2026, 1, 10), 30_000)
        var edited = existing
        edited.value = 29_500
        XCTAssertEqual(Readings.check(edited, against: [existing]), .consistent)
    }

    // MARK: - Rappels

    func testRappelParDate() {
        let now = day(2026, 11, 29)
        let ok = ReminderEvaluator.status(due: ReminderDue(date: day(2027, 3, 1)), currentKm: nil, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(ok.state, .ok)
        XCTAssertEqual(ok.trigger, .date)
        let soon = ReminderEvaluator.status(due: ReminderDue(date: day(2026, 12, 15)), currentKm: nil, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(soon.state, .soon)
        XCTAssertEqual(soon.remainingDays, 16)
        let due = ReminderEvaluator.status(due: ReminderDue(date: day(2026, 11, 20)), currentKm: nil, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(due.state, .due)
        XCTAssertEqual(due.remainingDays, -9)
    }

    func testRappelParDistanceEtHeures() {
        let now = day(2026, 11, 29)
        let km = ReminderEvaluator.status(due: ReminderDue(distanceKm: 50_000), currentKm: 49_700, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(km.state, .soon)
        XCTAssertEqual(km.remainingKm, 300)
        let over = ReminderEvaluator.status(due: ReminderDue(distanceKm: 50_000), currentKm: 50_010, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(over.state, .due)
        let hours = ReminderEvaluator.status(due: ReminderDue(hours: 400), currentKm: nil, currentHours: 350, now: now, calendar: tahiti)
        XCTAssertEqual(hours.state, .ok)
        XCTAssertEqual(hours.remainingHours, 50)
        let hoursDue = ReminderEvaluator.status(due: ReminderDue(hours: 400), currentKm: nil, currentHours: 400, now: now, calendar: tahiti)
        XCTAssertEqual(hoursDue.state, .due)
        XCTAssertEqual(hoursDue.trigger, .hours)
    }

    func testPremiereEcheanceAtteinteGagne() {
        let now = day(2026, 11, 29)
        // Date lointaine, mais le seuil de distance est dépassé : le rappel est dû.
        let status = ReminderEvaluator.status(
            due: ReminderDue(date: day(2027, 6, 1), distanceKm: 20_000), currentKm: 20_500, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(status.state, .due)
        XCTAssertEqual(status.trigger, .distance)
        // Seuil lointain, mais la date est passée.
        let byDate = ReminderEvaluator.status(
            due: ReminderDue(date: day(2026, 11, 1), distanceKm: 90_000), currentKm: 20_500, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertEqual(byDate.state, .due)
        XCTAssertEqual(byDate.trigger, .date)
    }

    func testSeuilSansReleveSignale() {
        let status = ReminderEvaluator.status(due: ReminderDue(distanceKm: 20_000), currentKm: nil, currentHours: nil, now: day(2026, 1, 1), calendar: tahiti)
        XCTAssertEqual(status.state, .ok)
        XCTAssertTrue(status.missingReading)
        XCTAssertNil(status.trigger)
    }

    func testTriParUrgence() {
        let now = day(2026, 11, 29)
        let due = ReminderEvaluator.status(due: ReminderDue(date: day(2026, 11, 1)), currentKm: nil, currentHours: nil, now: now, calendar: tahiti)
        let soon = ReminderEvaluator.status(due: ReminderDue(date: day(2026, 12, 5)), currentKm: nil, currentHours: nil, now: now, calendar: tahiti)
        let later = ReminderEvaluator.status(due: ReminderDue(date: day(2027, 12, 5)), currentKm: nil, currentHours: nil, now: now, calendar: tahiti)
        XCTAssertTrue(ReminderEvaluator.moreUrgent(due, soon))
        XCTAssertTrue(ReminderEvaluator.moreUrgent(soon, later))
        XCTAssertFalse(ReminderEvaluator.moreUrgent(later, due))
    }

    func testProchaineEcheanceDepuisLaRealisation() {
        let recurrence = ReminderRecurrence(months: 12, kilometers: 10_000, hours: 100)
        let next = recurrence.next(from: day(2026, 11, 29), km: 48_200, hours: 310, calendar: tahiti)
        XCTAssertEqual(next.date, day(2027, 11, 29))
        XCTAssertEqual(next.distanceKm, 58_200)
        XCTAssertEqual(next.hours, 410)
        // Sans relevé, pas de seuil inventé.
        let noMeter = ReminderRecurrence(kilometers: 10_000).next(from: day(2026, 11, 29), km: nil, hours: nil, calendar: tahiti)
        XCTAssertTrue(noMeter.isEmpty)
        XCTAssertTrue(ReminderRecurrence().isEmpty)
    }

    func testPlanDeNotificationsSansDoublon() {
        let now = day(2026, 11, 29)
        let a = UUID(), b = UUID(), done = UUID(), past = UUID()
        let plan = NotificationPlanner.plan([
            DatedReminder(id: a, dueDate: day(2026, 12, 20), isCompleted: false),
            DatedReminder(id: b, dueDate: day(2026, 12, 2), isCompleted: false),
            DatedReminder(id: done, dueDate: day(2026, 12, 25), isCompleted: true),
            DatedReminder(id: past, dueDate: day(2026, 11, 1), isCompleted: false),
        ], now: now, calendar: tahiti)
        // a : veille (J-7) + jour J ; b : jour J seulement (J-7 déjà passé).
        XCTAssertEqual(plan.count, 3)
        XCTAssertEqual(Set(plan.map(\.identifier)).count, plan.count)
        XCTAssertFalse(plan.contains { $0.reminderID == done || $0.reminderID == past })
        XCTAssertEqual(plan.first?.reminderID, b)
        XCTAssertEqual(tahiti.component(.hour, from: plan[0].fireDate), 9)
        // Replanifier donne exactement les mêmes identifiants : pas de doublon.
        let again = NotificationPlanner.plan([
            DatedReminder(id: a, dueDate: day(2026, 12, 20), isCompleted: false),
            DatedReminder(id: b, dueDate: day(2026, 12, 2), isCompleted: false),
        ], now: now, calendar: tahiti)
        XCTAssertEqual(again.map(\.identifier), plan.map(\.identifier))
        XCTAssertTrue(plan.allSatisfy { $0.identifier.hasPrefix(NotificationPlanner.prefix) })
    }

    func testPlanLimiteAuPlafondIOS() {
        let now = day(2026, 1, 1)
        let many = (0..<80).map { DatedReminder(id: UUID(), dueDate: day(2026, 6, 1 + $0 % 28), isCompleted: false) }
        XCTAssertEqual(NotificationPlanner.plan(many, now: now, calendar: tahiti).count, NotificationPlanner.limit)
    }
}
