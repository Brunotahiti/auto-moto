import Foundation

/// Coordonnées et adresses publiques de l'app.
/// Le site est publié sur le VPS par `deploy/publier-site.sh` (voir docs/app-store/a-fournir.md).
enum AppLinks {
    static let supportEmail = "sav@manaprocess.com"
    static let privacyPolicy = URL(string: "https://garago.manaprocess.cloud/privacy.html")
    static let supportPage = URL(string: "https://garago.manaprocess.cloud/support.html")
}
