import XCTest

/// Parcours principal dans l'interface, sur un carnet temporaire vide, en accès gratuit :
/// premier démarrage, création d'un véhicule, premier entretien, écran d'achat.
final class ParcoursPrincipalUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demo", "vide", "-simulerPro", "non", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
    }

    func testPremierDemarrageVehiculeEtEntretien() {
        // Premier démarrage : le carnet est vide, aucun écran d'achat ne s'ouvre.
        XCTAssertTrue(app.staticTexts["Votre garage est vide"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Garago Pro"].exists)

        // Création rapide : le type par défaut et un nom suffisent.
        app.buttons["Ajouter un véhicule"].firstMatch.tap()
        let name = app.textFields["Nom affiché"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Enregistrer"].isEnabled, "sans nom, l'enregistrement est impossible")
        name.tap()
        name.typeText("Ma citadine")
        app.buttons["Enregistrer"].tap()

        // Suggestion après création : on enchaîne sur un premier entretien.
        XCTAssertTrue(app.staticTexts["Ma citadine est dans votre garage"].waitForExistence(timeout: 10))
        app.buttons["Ajouter un entretien"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Nouvel entretien"].waitForExistence(timeout: 10))
        app.buttons["Enregistrer"].tap()

        // Confirmation brève, puis proposition de créer le prochain rappel.
        XCTAssertTrue(app.buttons["Créer le prochain rappel"].waitForExistence(timeout: 10))
        app.buttons["Terminer"].tap()

        // Retour au Garage : le véhicule et son dernier entretien sont là.
        XCTAssertTrue(app.staticTexts["Mon garage"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Ma citadine"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Aucun rappel pour ce véhicule"].exists)

        // L'entretien figure dans l'historique.
        app.tabBars.buttons["Entretien"].tap()
        XCTAssertTrue(app.staticTexts["Révision"].firstMatch.waitForExistence(timeout: 10))

        // Et dans les dépenses, une seule fois.
        app.tabBars.buttons["Dépenses"].tap()
        XCTAssertTrue(app.staticTexts["Révision"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Révision").count, 1)
    }

    func testFonctionProOuvreLEcranDAchatEtAccesGratuitLimiteAUnVehicule() {
        XCTAssertTrue(app.staticTexts["Votre garage est vide"].waitForExistence(timeout: 15))
        app.buttons["Ajouter un véhicule"].firstMatch.tap()
        let name = app.textFields["Nom affiché"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Scooter")
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(app.buttons["Plus tard"].waitForExistence(timeout: 10))
        app.buttons["Plus tard"].tap()

        // Scanner est une fonction Pro : l'écran d'achat s'ouvre, avec restauration et fermeture.
        let scan = app.buttons["Scanner, Fonction Pro"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        scan.tap()
        XCTAssertTrue(app.staticTexts["Garago Pro"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Restaurer mes achats"].exists)
        app.buttons["Fermer"].tap()

        // Un deuxième véhicule demande Pro : l'écran d'achat s'ouvre au lieu du formulaire.
        XCTAssertTrue(app.staticTexts["Mon garage"].waitForExistence(timeout: 10))
        app.navigationBars.buttons["Ajouter un véhicule"].tap()
        XCTAssertTrue(app.staticTexts["Garago Pro"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["Nom affiché"].exists)
    }
}
