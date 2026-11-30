# Bilan — Garago

L’app s’appelait « Mon Carnet Véhicule » pendant le développement ; elle a été renommée **Garago** (nom international) le 29/11/2026 : nom affiché, cibles Xcode, dossiers, identifiants (`com.manaprocess.garago`, `…garago.pro.lifetime`, `group.com.manaprocess.garago`), extension de sauvegarde `.garago` et schéma d’URL `garago://`.

Session du 29 novembre 2026. Environnement : Xcode 27.2, SDK iOS 27.2, simulateurs iOS 27.2 (aucun simulateur iOS 17 installé).

## Point de départ

- Dépôt `auto-moto` vide (un README d’une ligne). Aucun projet « Moto Carnet » sur le Mac : pas de données ni d’identifiants à reprendre.
- Projet Scooter Power examiné en lecture seule et laissé intact. Son garage est lié aux trajets GPS et limité au scooter :
  seules des idées ont été reprises (cœur de calcul isolé et testé, calcul d’échéance, méthode plein à plein), pas de code.
- Rien n’a été publié, poussé vers GitHub, ni créé sur un service externe. Aucun commit n’a été fait.

## Ce qui est livré

Environ 15 500 lignes de Swift : le paquet `CarnetCore`, l’app, le widget, les tests, plus les scripts et la documentation.

**Premier lot**
- Garage universel (11 types, compteur en km, miles, heures, les deux ou aucun), carte véhicule, sélecteur, suggestion après création.
- Entretien : frise par mois, filtres, recherche (titre, prestataire, référence, notes), lignes de détail, justificatifs, détection des doublons.
- Relevés datés avec ordre stable et confirmation en cas de baisse ; une facture ancienne ne remplace pas un relevé récent.
- Rappels par date, distance ou heures ; notifications pour les seuls rappels datés, demandées à la création du premier.
- Scan (Pro) : appareil photo, Photos, Fichiers ; images et PDF ; étapes visibles, annulation, champs « Détecté » ou « À vérifier ».
- Dépenses, pleins, recharges ; analyse Pro : par mois, par poste, par véhicule, consommation, énergie rechargée, coût d’usage.
- Coffre documentaire avec expiration et rappel ; lecture Pro des dates d’un document.
- Mode achat d’occasion : liste adaptée au type, progression sans les « Sans objet », budget par devise ; Pro : export, comparaison, conversion.
- Dossier de revente PDF A4 multipage (Pro), informations privées exclues par défaut.
- Sauvegarde et restauration gratuites, avec vérification complète et bascule atomique.
- Achat unique Pro (StoreKit 2), fichier `Produits.storekit`, restauration, révocation avec choix du véhicule actif.
- Français, anglais, espagnol, italien et allemand (753 chaînes), mode sombre, Dynamic Type, libellés VoiceOver, « Réduire les animations ».

**Deuxième lot**
- Budget annuel, comparaison par poste d’une année sur l’autre, coût de possession (réel) et scénario de revente (estimation, séparé).
- Export CSV des dépenses et des relevés (`docs/export-csv.md`).
- Prévision d’échéance par fenêtre, avec la date du dernier relevé, retirée si les relevés ne suffisent plus.
- Widget « Prochaine échéance » (petit, moyen, écran verrouillé) et quatre raccourcis qui ouvrent le bon formulaire.

**Autour du code**
- Icône originale, palette de graphiques validée (daltonisme, contraste, clair et sombre).
- Dix captures App Store (5 FR, 5 EN, 1320 × 2868), facture fictive pour la revue.
- README, guide App Store Connect, fiches FR/EN, politique de confidentialité, notes de revue, liste des éléments à fournir.

## Refonte visuelle (illustrations Higgsfield)

À la demande de Bruno, l'interface a été retravaillée avec des illustrations 3D générées par Higgsfield (modèle GPT Image 2.6, 20 images, environ 40 crédits) :

- une illustration par type de véhicule (11) sur la carte du Garage, dans le sélecteur, le choix du type et la suggestion après création ;
- huit illustrations pour les états vides, le scan, l'analyse verrouillée et l'écran d'achat ;
- une nouvelle icône (l'ancienne est conservée dans `docs/visuels/icone.orig.png`, son script dans `tools/make_icon.swift`).

Les images sont dans `Garago/Resources/Assets.xcassets/Illustrations/` (HEIC avec transparence, 1,4 Mo au total).
Les originaux en pleine résolution sont dans `docs/visuels/` (ignorés par git, 54 Mo) et dans le compte Higgsfield.
Aucune illustration ne contient de texte, de marque ni de plaque : les véhicules sont génériques.

## Fichiers principaux

| Fichier | Rôle |
|---|---|
| `project.yml` | Définition du projet Xcode (XcodeGen) |
| `CarnetCore/Sources/CarnetCore/` | Calculs : `Money`, `Units`, `Readings`, `Reminders`, `Fuel`, `Ledger`, `InvoiceParser`, `BackupArchive`, `Forecast`, `CSV`, `WidgetSnapshot` |
| `Garago/Models/Schema.swift` | Schéma SwiftData versionné |
| `Garago/Services/Logbook.swift` | Toutes les opérations sur le carnet |
| `Garago/Services/StoreLocation.swift`, `BackupService.swift` | Emplacement du carnet, bascule, restauration |
| `Garago/Services/ProStore.swift` | Achat Pro |
| `Garago/Services/OCRService.swift` | Lecture de texte (Vision, PDFKit) |
| `Garago/Services/PDFComposer.swift`, `ResaleDossier.swift` | PDF |
| `Garago/Views/Garage/GarageView.swift`, `VehicleDashboard.swift` | Écran Garage |
| `Garago/Resources/Produits.storekit` | Achat local pour les tests |

## Commandes exécutées et résultats

| Commande | Résultat |
|---|---|
| `cd CarnetCore && swift test` | **72 tests réussis**, 0 échec |
| `tools/test.sh` (iPhone 17, iOS 27.2) | **60 tests réussis**, 0 échec |
| `tools/test.sh interface` | **2 tests d’interface réussis** (premier démarrage, véhicule, entretien, écran d’achat, limite à un véhicule) |
| `tools/build.sh` (Debug, simulateur) | Compilation réussie |
| `xcodebuild -configuration Release` (simulateur) | Compilation réussie |
| `xcodebuild -configuration Release -destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO` | Compilation réussie (sans signature) |
| `tools/l10n.sh` | 0 chaîne sans traduction anglaise |
| `tools/captures.sh` | 10 captures produites |

Ce que les tests automatiques couvrent réellement :

- Voiture en km, scooter en XPF, bateau en heures, remorque sans compteur, véhicule en miles, changement d’unité sans perte.
- Création, modification, suppression, persistance après relance ; ancien entretien sans recul du compteur ; cascade avec pièces.
- Lecture **réelle par Vision** d’une image, d’un PDF avec texte et d’un PDF scanné ; HT/TTC ; devise ambiguë ; doublon ; annulation ; document illisible ; limites.
- Rappels par date, distance, heures ; refus des notifications ; réédition ; achèvement ; suppression ; reprogrammation après restauration (centre de notifications simulé).
- Pleins complets avec partiel intermédiaire, hybride rechargeable, recharge gratuite, relevé incohérent, litres par heure.
- Totaux XPF, EUR, USD ; périodes vides ; pas de double comptage ; montant absent ≠ zéro.
- Recherche par référence, document expiré, inspection convertie en véhicule.
- Dossier multipage avec accents, texte long sur plusieurs pages, informations privées exclues par défaut, remorque, bateau, justificatifs PDF multipages.
- Sauvegarde avec pièces, restauration à l’identique, restauration mixte, fichier invalide, pièce altérée, échec provoqué à trois endroits puis relance, interruption, pointeur perdu.
- Achat réussi, échec, attente puis approbation, restauration, relance, remboursement (révocation), accès gratuit après révocation — avec StoreKit Test.
- Budget, CSV, scénario de revente, prévision recalculée puis retirée, données du widget sans information privée, raccourcis.

Contrôle visuel fait sur captures de simulateur : Garage, Entretien, Rappels, Dépenses, Analyse, Réglages, écran d’achat, scan, inspections, dossier PDF
en français clair (iPhone 17) ; Garage, Analyse, écran d’achat en mode sombre ; Garage et Rappels en très grands caractères ;
Garage, Analyse, scan, coût d’usage en anglais ; Garage sur iPhone 17e ; les cinq écrans App Store sur iPhone 18 Pro Max.
Corrections faites à cette occasion : champs sans libellé une fois remplis, pied de page du PDF tronqué, import de pièce qui échouait, données de démonstration incohérentes.

## Ce qui n’a PAS été exécuté ou vérifié

- **iOS 17** : la cible minimale est compilée, mais aucun simulateur iOS 17 n’est installé. Aucun test sur iOS 17 à 26.
- **VoiceOver** et **Réduire les animations** : prévus dans le code (libellés, regroupements, transitions réduites), non vérifiés à la main.
- **Annulation d’un achat** par l’utilisateur : le cas est géré, mais ne peut pas être simulé dans un test automatique.
- **Écran d’achat avec le prix** : l’état « prix chargé » est testé par le code, pas vu à l’écran (il faut lancer depuis Xcode avec le fichier StoreKit).
- **Widget à l’écran d’accueil** et **raccourcis via Siri ou l’app Raccourcis** : les données et les actions sont testées, pas l’affichage ni l’invocation réelle.
- **Appareil photo**, **notifications réellement reçues**, **demandes d’autorisation du système** : impossibles sur simulateur en automatique.
- **Parcours complet à la main** au-delà du test d’interface : scan depuis Photos, partage de la sauvegarde et du PDF par la feuille de partage, import d’un fichier depuis Fichiers.
- **iPhone Duo** : la capture n’a pas abouti ; affichage non vérifié.
- **Sandbox, TestFlight, signature, installation sur iPhone** : rien de tout cela.
- **Migration « Moto Carnet »** : sans objet, aucun projet ni sauvegarde trouvés.

## Limites connues

- Carburant : réglage « Litres · L/100 km », « Gallons US · mpg » ou « Litres · mpg (Royaume-Uni) », proposé selon la région de l’iPhone. Les volumes restent stockés en litres ; l’export CSV reste en litres.
- La lecture de factures dépend de la qualité du document ; une facture manuscrite ou froissée donnera peu de champs. Tout champ douteux est marqué « À vérifier ».
- Un « $ » seul ne détermine pas la devise : le champ reste à choisir.
- Le prix cible en francs pacifiques dépend de ce qu’Apple propose : XPF n’est pas une devise App Store documentée (voir le guide).
- Le fichier de sauvegarde n’est pas chiffré (l’app prévient avant le partage).
- Les textes anglais, espagnols, italiens et allemands ont été rédigés avec l’app, pas relus par des natifs.
- En espagnol, italien et allemand, seule l’interface est traduite : la lecture de factures ne reconnaît que les libellés français et anglais, et la fiche App Store comme le site restent en français et en anglais.
- Le symbole de certains types (remorque, camping-car, quad) est approché : iOS n’a pas de symbole dédié.

## Étapes qui dépendent du compte Apple ou d’un iPhone

1. Confirmer les identifiants, l’équipe de signature et les coordonnées (`docs/app-store/a-fournir.md`).
2. Créer l’identifiant de l’app, celui du widget et le groupe d’apps ; installer sur un iPhone.
3. Sur iPhone : appareil photo, notifications, widget, raccourcis, VoiceOver, grands caractères, feuille de partage.
4. Idéalement sur un iPhone ou un simulateur en iOS 17.
5. Accepter l’accord « Paid Apps », créer l’achat intégré, fixer le prix, tester en Sandbox puis TestFlight.
6. Publier la politique de confidentialité et la page d’assistance, remplir la fiche, soumettre la version avec l’achat (`docs/app-store/guide-app-store-connect.md`).
7. Avant avril 2027 : captures iPhone Duo.
