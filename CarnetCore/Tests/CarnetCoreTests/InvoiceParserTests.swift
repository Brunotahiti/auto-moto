import XCTest
@testable import CarnetCore

/// Factures entièrement fictives : aucun prestataire ni client réel.
enum SampleInvoices {
    static let scooterXPF = """
    GARAGE DU LAGON FICTIF
    BP 0000 - 98700 Papeete
    Tél : 40 00 00 00
    FACTURE N° F-2026-0412
    Date : 15/11/2026
    Client : M. Exemple
    Scooter 125 - Kilométrage : 12 480 km
    Révision 12 000 km            8 500
    Courroie de variateur réf. CV-125-A   1   6 900
    Main-d'œuvre 1,5 h            9 000
    Total HT              24 400 F CFP
    TVA 13 %               3 172 F CFP
    TOTAL TTC             27 572 F CFP
    Payé par carte - Merci de votre visite
    """

    static let carEUR = """
    Atelier Mécanique Exemple SARL
    12 rue Inventée, 75000 Paris
    Facture du 3 mars 2026
    Véhicule : berline - compteur 84 215 km
    Plaquettes de frein avant      89,90 €
    Main d'oeuvre                  75,00 €
    Sous-total HT                 164,90 €
    TVA 20 %                       32,98 €
    Net à payer                   197,88 €
    Date d'échéance : 02/04/2026
    """

    static let ambiguousDollar = """
    Island Motor Works (sample)
    INVOICE #10442
    Date: 04/05/2026
    Oil change and filter       $ 85.00
    Sales tax                   $ 6.80
    Amount due                  $ 91.80
    Odometer: 45,230 mi
    Thank you for your business
    """

    static let usd = """
    Sample Marine Service LLC
    Invoice date: November 2, 2026
    Engine hours: 312.5 h
    Impeller replacement        USD 140.00
    Labor                       USD 220.00
    Subtotal                    USD 360.00
    Tax                         USD 28.80
    Total due                   USD 388.80
    """

    static let unreadable = """
    ~~ ::: ///
    lll ||| ---
    """

    static let plainTotalOnly = """
    Pneus Express Démo
    le 12.01.2026
    2 pneus 120/70-12
    Total 18 000 XPF
    """
}

final class InvoiceParserTests: XCTestCase {
    private func parse(_ text: String) -> ParsedInvoice {
        InvoiceParser.parse(text, now: day(2026, 11, 29), calendar: tahiti)
    }

    func testFactureScooterEnXPF() {
        let invoice = parse(SampleInvoices.scooterXPF)
        XCTAssertEqual(invoice.currency, "XPF")
        XCTAssertFalse(invoice.currencyNeedsReview)
        // TTC privilégié sur HT.
        XCTAssertEqual(invoice.totalMinor, 27_572)
        XCTAssertFalse(invoice.totalNeedsReview)
        XCTAssertEqual(invoice.date.map { tahiti.dateComponents([.year, .month, .day], from: $0) },
                       DateComponents(year: 2026, month: 11, day: 15))
        XCTAssertFalse(invoice.dateNeedsReview)
        XCTAssertEqual(invoice.vendor, "GARAGE DU LAGON FICTIF")
        XCTAssertFalse(invoice.vendorNeedsReview)
        XCTAssertEqual(invoice.meterValue, 12_480)
        XCTAssertEqual(invoice.meterUnit, .kilometers)
        XCTAssertFalse(invoice.meterNeedsReview)
    }

    func testFactureEURPrivilegieTTCEtIgnoreLEcheance() {
        let invoice = parse(SampleInvoices.carEUR)
        XCTAssertEqual(invoice.currency, "EUR")
        XCTAssertEqual(invoice.totalMinor, 19_788)
        XCTAssertFalse(invoice.totalNeedsReview)
        XCTAssertEqual(invoice.date.map { tahiti.dateComponents([.year, .month, .day], from: $0) },
                       DateComponents(year: 2026, month: 3, day: 3))
        XCTAssertEqual(invoice.vendor, "Atelier Mécanique Exemple SARL")
        XCTAssertEqual(invoice.meterValue, 84_215)
        XCTAssertEqual(invoice.meterUnit, .kilometers)
    }

    func testDollarSeulNeChoisitPasLaDevise() {
        let invoice = parse(SampleInvoices.ambiguousDollar)
        XCTAssertNil(invoice.currency)
        XCTAssertTrue(invoice.currencyNeedsReview)
        XCTAssertNotNil(invoice.totalMinor)
        XCTAssertTrue(invoice.totalNeedsReview)
        XCTAssertEqual(invoice.meterValue, 45_230)
        XCTAssertEqual(invoice.meterUnit, .miles)
        // 04/05/2026 sur un document anglais : jour et mois ambigus.
        XCTAssertNotNil(invoice.date)
        XCTAssertTrue(invoice.dateNeedsReview)
    }

    func testFactureUSDAvecHeuresMoteur() {
        let invoice = parse(SampleInvoices.usd)
        XCTAssertEqual(invoice.currency, "USD")
        XCTAssertEqual(invoice.totalMinor, 38_880)
        XCTAssertFalse(invoice.totalNeedsReview)
        XCTAssertEqual(invoice.meterValue, 312.5)
        XCTAssertEqual(invoice.meterUnit, .hours)
        XCTAssertEqual(invoice.date.map { tahiti.dateComponents([.year, .month, .day], from: $0) },
                       DateComponents(year: 2026, month: 11, day: 2))
        XCTAssertFalse(invoice.dateNeedsReview)
    }

    func testDocumentIllisible() {
        XCTAssertTrue(parse(SampleInvoices.unreadable).isEmpty)
        XCTAssertTrue(parse("").isEmpty)
    }

    func testTotalSimpleMarqueAVerifier() {
        let invoice = parse(SampleInvoices.plainTotalOnly)
        XCTAssertEqual(invoice.totalMinor, 18_000)
        XCTAssertTrue(invoice.totalNeedsReview)
        XCTAssertEqual(invoice.currency, "XPF")
        XCTAssertEqual(invoice.date.map { tahiti.dateComponents([.year, .month, .day], from: $0) },
                       DateComponents(year: 2026, month: 1, day: 12))
    }

    func testHeureDeLaJourneeNEstPasUnCompteur() {
        let invoice = parse("Garage Démo\nDate : 02/02/2026\nRendez-vous à 14 h 30\nTotal TTC 5 000 XPF")
        XCTAssertNil(invoice.meterValue)
    }

    func testCompteurSansUniteAVerifier() {
        let invoice = parse("Garage Démo\nDate : 02/02/2026\nKilométrage : 45 230\nTotal TTC 5 000 XPF")
        XCTAssertEqual(invoice.meterValue, 45_230)
        XCTAssertTrue(invoice.meterNeedsReview)
    }

    func testMontantsAvecSeparateurs() {
        XCTAssertEqual(InvoiceParser.amounts(in: "total 1 234,56", zeroDecimals: false).last?.value, Decimal(string: "1234.56"))
        XCTAssertEqual(InvoiceParser.amounts(in: "total 1,234.56", zeroDecimals: false).last?.value, Decimal(string: "1234.56"))
        XCTAssertEqual(InvoiceParser.amounts(in: "total 1.234,56", zeroDecimals: false).last?.value, Decimal(string: "1234.56"))
        XCTAssertEqual(InvoiceParser.amounts(in: "total 12.500", zeroDecimals: true).last, .init(value: 12_500, ambiguous: false))
        // « 1.234 » en euros : mille ou un virgule deux ? À vérifier.
        XCTAssertEqual(InvoiceParser.amounts(in: "total 1.234", zeroDecimals: false).last?.ambiguous, true)
        XCTAssertEqual(InvoiceParser.amounts(in: "total 27572", zeroDecimals: true).last?.value, 27_572)
    }

    func testDeviseMixteSansLigneDeTotalResteVide() {
        let invoice = parse("Démo\nAcompte 50 EUR\nPièce 3 000 XPF")
        XCTAssertNil(invoice.currency)
        XCTAssertTrue(invoice.currencyNeedsReview)
    }

    func testDatesDUnDocument() {
        let text = "ATTESTATION D'ASSURANCE (exemple)\nÉtablie le 02/01/2026\nValable du 01/01/2026 jusqu'au 31/12/2027\nContrat n° 0000"
        let dates = InvoiceParser.documentDates(text, now: day(2026, 11, 29), calendar: tahiti)
        XCTAssertEqual(dates.expiry.map { tahiti.dateComponents([.year, .month, .day], from: $0) }, DateComponents(year: 2027, month: 12, day: 31))
        XCTAssertEqual(dates.issued.map { tahiti.dateComponents([.year, .month, .day], from: $0) }, DateComponents(year: 2026, month: 1, day: 2))
        let none = InvoiceParser.documentDates("Manuel du propriétaire", now: day(2026, 11, 29), calendar: tahiti)
        XCTAssertNil(none.expiry)
        XCTAssertNil(none.issued)
    }

    func testDoublons() {
        let vehicle = UUID()
        let existing = [InvoiceFingerprint(vehicleID: vehicle, date: day(2026, 11, 15, hour: 9), money: Money(minor: 27_572, currency: "XPF"), contentHashes: ["aaa"])]
        let sameFile = InvoiceFingerprint(vehicleID: UUID(), date: day(2025, 1, 1), money: nil, contentHashes: ["aaa", "bbb"])
        XCTAssertEqual(DuplicateDetector.check(sameFile, existing: existing, calendar: tahiti), .sameContent)
        let sameFacts = InvoiceFingerprint(vehicleID: vehicle, date: day(2026, 11, 15, hour: 17), money: Money(minor: 27_572, currency: "XPF"), contentHashes: ["ccc"])
        XCTAssertEqual(DuplicateDetector.check(sameFacts, existing: existing, calendar: tahiti), .sameFacts)
        let otherCurrency = InvoiceFingerprint(vehicleID: vehicle, date: day(2026, 11, 15), money: Money(minor: 27_572, currency: "EUR"), contentHashes: [])
        XCTAssertNil(DuplicateDetector.check(otherCurrency, existing: existing, calendar: tahiti))
        let otherVehicle = InvoiceFingerprint(vehicleID: UUID(), date: day(2026, 11, 15), money: Money(minor: 27_572, currency: "XPF"), contentHashes: [])
        XCTAssertNil(DuplicateDetector.check(otherVehicle, existing: existing, calendar: tahiti))
    }
}
