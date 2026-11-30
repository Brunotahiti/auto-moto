import Foundation

/// Coordonnées et adresses publiques de l'app.
/// Le site est publié sur le VPS par `deploy/publier-site.sh` (voir docs/app-store/a-fournir.md).
enum AppLinks {
    static let supportEmail = "sav@manaprocess.com"
    static var privacyPolicy: URL? { page("privacy.html") }
    static var supportPage: URL? { page("support.html") }

    /// Page du site dans la langue de l'app : français à la racine, anglais sous `en/`.
    private static func page(_ name: String) -> URL? {
        let french = Bundle.main.preferredLocalizations.first?.hasPrefix("fr") ?? false
        return URL(string: "https://manaprocess.com/garago/" + (french ? "" : "en/") + name)
    }
}
