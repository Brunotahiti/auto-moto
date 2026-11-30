// Compose les visuels App Store à partir des captures brutes et des décors Higgsfield.
// Usage : swift tools/visuels-app-store.swift   (depuis la racine du projet)
// Sorties : docs/app-store/captures/iPhone-18-Pro-Max/{fr,en}/ et docs/app-store/banniere/
import AppKit

let racine = FileManager.default.currentDirectoryPath
func charge(_ chemin: String) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: racine + "/" + chemin) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("Image introuvable : \(chemin)") }
    return image
}
func contexte(_ w: Int, _ h: Int) -> CGContext {
    // Sans canal alpha : App Store Connect refuse la transparence.
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    return c
}
func enregistre(_ c: CGContext, _ chemin: String) {
    let url = URL(fileURLWithPath: racine + "/" + chemin)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let d = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(d, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
    CGImageDestinationFinalize(d)
    print(chemin)
}
func arrondie(_ taille: CGFloat, _ graisse: NSFont.Weight) -> NSFont {
    let f = NSFont.systemFont(ofSize: taille, weight: graisse)
    return f.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: taille) } ?? f
}
func texte(_ s: String, _ police: NSFont, _ couleur: NSColor, _ rect: CGRect, _ alignement: NSTextAlignment, interligne: CGFloat = 1) {
    let p = NSMutableParagraphStyle(); p.alignment = alignement; p.lineHeightMultiple = interligne
    NSAttributedString(string: s, attributes: [.font: police, .foregroundColor: couleur, .paragraphStyle: p, .kern: -0.5]).draw(in: rect)
}

// MARK: Captures (1320 × 2868)

let titres: [String: [(String, String)]] = [
    "fr": [("01-garage", "Tous vos véhicules,\nun seul carnet"),
           ("02-scan", "Scannez la facture,\nvérifiez, enregistrez"),
           ("03-cout-usage", "Votre coût réel\naux 100 km"),
           ("04-achat-occasion", "Occasion : inspectez\navant d’acheter"),
           ("05-dossier-pdf", "Un dossier de revente\nprêt en PDF")],
    "en": [("01-garage", "All your vehicles,\none logbook"),
           ("02-scan", "Scan the invoice,\nreview and save"),
           ("03-cout-usage", "Your real cost\nper mile"),
           ("04-achat-occasion", "Buying used?\nInspect before you pay"),
           ("05-dossier-pdf", "A resale file,\nready as a PDF")],
]
let decor = charge("docs/visuels/decor-captures.png")
let W = 1320, H = 2868
/// Une capture brute dans un cadre de téléphone, sur le décor, avec son titre.
func compose(langue: String, source: String, titre: String, sortie: String) {
    let c = contexte(W, H)
    // Décor en remplissage.
    let e = max(CGFloat(W) / CGFloat(decor.width), CGFloat(H) / CGFloat(decor.height))
    let dw = CGFloat(decor.width) * e, dh = CGFloat(decor.height) * e
    c.draw(decor, in: CGRect(x: (CGFloat(W) - dw) / 2, y: (CGFloat(H) - dh) / 2, width: dw, height: dh))
    texte(titre, arrondie(104, .bold), .white, CGRect(x: 60, y: H - 470, width: W - 120, height: 330), .center, interligne: 1.02)
    // Capture dans un cadre de téléphone qui sort par le bas.
    let capture = charge("docs/app-store/captures-brutes/iPhone-18-Pro-Max/\(langue)/\(source).jpg")
    let lw: CGFloat = 1060, lh = lw * CGFloat(capture.height) / CGFloat(capture.width)
    let ecran = CGRect(x: (CGFloat(W) - lw) / 2, y: CGFloat(H) - 560 - lh, width: lw, height: lh)
    let cadre = ecran.insetBy(dx: -18, dy: -18)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -30), blur: 90, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    c.addPath(CGPath(roundedRect: cadre, cornerWidth: 148, cornerHeight: 148, transform: nil))
    c.setFillColor(NSColor(white: 0.07, alpha: 1).cgColor); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(CGPath(roundedRect: ecran, cornerWidth: 130, cornerHeight: 130, transform: nil)); c.clip()
    c.draw(capture, in: ecran)
    c.restoreGState()
    enregistre(c, sortie)
}
for (langue, liste) in titres.sorted(by: { $0.key > $1.key }) {
    for (nom, titre) in liste {
        compose(langue: langue, source: nom, titre: titre, sortie: "docs/app-store/captures/iPhone-18-Pro-Max/\(langue)/\(nom).jpg")
    }
}

// MARK: Pages produit personnalisées
// Chaque page reprend les captures dans un ordre adapté à son public ; un titre vide reprend celui de la page par défaut.

let titresSupplementaires: [String: [String: String]] = [
    "fr": ["06-garage-scooter": "Scooter ou moto,\nrien n’est oublié", "07-garage-bateau": "Bateau : l’entretien\naux heures moteur"],
    "en": ["06-garage-scooter": "Scooter or motorcycle,\nnothing gets missed", "07-garage-bateau": "Boats: service\nby engine hours"],
]
let pages: [(String, [(String, [String: String])])] = [
    ("occasion", [("04-achat-occasion", [:]),
                  ("01-garage", ["fr": "Acheté ? Suivez-le\ndans votre carnet", "en": "Bought it? Track it\nin your logbook"]),
                  ("02-scan", [:]), ("03-cout-usage", [:]), ("05-dossier-pdf", [:])]),
    ("deux-roues-et-bateaux", [("06-garage-scooter", [:]), ("07-garage-bateau", [:]),
                               ("01-garage", [:]), ("03-cout-usage", [:]), ("02-scan", [:])]),
    ("revente", [("05-dossier-pdf", [:]),
                 ("01-garage", ["fr": "Tout l’historique\nau même endroit", "en": "The full history\nin one place"]),
                 ("02-scan", [:]), ("03-cout-usage", [:]), ("04-achat-occasion", [:])]),
]
for (page, captures) in pages {
    for langue in ["fr", "en"] {
        for (rang, (source, propres)) in captures.enumerated() {
            let titre: String = propres[langue] ?? titresSupplementaires[langue]?[source]
                ?? titres[langue]!.first { $0.0 == source }!.1
            compose(langue: langue, source: source, titre: titre,
                    sortie: "docs/app-store/pages-personnalisees/\(page)/\(langue)/\(rang + 1)-\(source.dropFirst(3)).jpg")
        }
    }
}

// MARK: Bannière large

let banniere = charge("docs/visuels/banniere.png")
for (langue, accroche) in [("fr", "Entretien, dépenses, documents"), ("en", "Maintenance, costs & documents")] {
    let c = contexte(banniere.width, banniere.height)
    let h = CGFloat(banniere.height)
    c.draw(banniere, in: CGRect(x: 0, y: 0, width: CGFloat(banniere.width), height: h))
    texte("Garago", arrondie(230, .bold), .white, CGRect(x: 150, y: h / 2 - 40, width: 1000, height: 290), .left)
    texte(accroche, arrondie(64, .medium), NSColor(white: 1, alpha: 0.9), CGRect(x: 158, y: h / 2 - 150, width: 1050, height: 90), .left)
    enregistre(c, "docs/app-store/banniere/banniere-garago-\(langue).jpg")
}

// MARK: Ressource « Résultats de recherche » (3840 × 2560)
// App Store Connect a refusé le 5244 × 2950 (« dimensions non valides ») et accepte le 3840 × 2560, mais l'affiche en bandeau
// d'environ 1,9:1 calé en haut : le bas de l'image disparaît. Les véhicules sont donc réduits et tout le contenu
// (titre, véhicules, roues) tient entre 10,5 % et 79 % de la hauteur, visible que le rognage soit calé en haut ou centré.

let recherche = charge("docs/visuels/recherche.png")
let RW = 3840, RH = 2560
func fondRecherche(_ c: CGContext) {
    let sw = CGFloat(recherche.width), sh = CGFloat(recherche.height)
    let k: CGFloat = 0.914                                   // véhicules : 1 250 px de haut
    // Découpe de la source (origine en haut à gauche) : les bandes de bord, sans véhicule, sont étirées pour remplir.
    let sx: [CGFloat] = [0, sw * 0.08, sw * 0.92, sw]
    let sy: [CGFloat] = [0, sh * 0.12, sh * 0.90, sh]
    let gauche = (CGFloat(RW) - sw * k) / 2, haut: CGFloat = 252
    let dx: [CGFloat] = [0, gauche + sx[1] * k, gauche + sx[2] * k, CGFloat(RW)]
    let dy: [CGFloat] = [0, haut + sy[1] * k, haut + sy[2] * k, CGFloat(RH)]   // depuis le haut
    for i in 0..<3 {
        for j in 0..<3 {
            let morceau = recherche.cropping(to: CGRect(x: sx[i], y: sy[j], width: sx[i + 1] - sx[i], height: sy[j + 1] - sy[j]).integral)!
            c.draw(morceau, in: CGRect(x: dx[i] - 1, y: CGFloat(RH) - dy[j + 1] - 1, width: dx[i + 1] - dx[i] + 2, height: dy[j + 1] - dy[j] + 2))
        }
    }
}
do {
    let c = contexte(RW, RH); fondRecherche(c)
    enregistre(c, "docs/app-store/recherche/recherche-garago-3840x2560.jpg")
}
for (langue, accroche) in [("fr", "Entretien, dépenses, documents"), ("en", "Maintenance, costs & documents")] {
    let c = contexte(RW, RH); fondRecherche(c)
    texte("Garago", arrondie(240, .bold), .white, CGRect(x: 0, y: RH - 275 - 300, width: RW, height: 300), .center)
    texte(accroche, arrondie(80, .medium), NSColor(white: 1, alpha: 0.92), CGRect(x: 0, y: RH - 572 - 110, width: RW, height: 110), .center)
    enregistre(c, "docs/app-store/recherche/recherche-garago-titre-\(langue)-3840x2560.jpg")
}
