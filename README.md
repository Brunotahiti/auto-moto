# Garago

Application iPhone native de ManaProcess. « Garago » est le nom international, identique en français et en anglais.
« L’entretien, les dépenses et les documents de tous vos véhicules, dans un seul carnet. »

Tout fonctionne en local : pas de compte, pas de serveur, pas de publicité, pas de suivi, pas d’IA en ligne.

## Prérequis

- macOS avec **Xcode 27** (projet vérifié avec Xcode 27.2, SDK iOS 27.2). Cible minimale : **iOS 17**.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) : le projet Xcode est généré à partir de `project.yml`.
- Un simulateur iPhone (les scripts utilisent « iPhone 17 » par défaut).

## Ouvrir le projet

```bash
xcodegen generate        # crée Garago.xcodeproj à partir de project.yml
open Garago.xcodeproj
```

Après avoir ajouté, renommé ou supprimé un fichier, relance `xcodegen generate` (les scripts de `tools/` le font).

## Commandes

| Commande | Rôle |
|---|---|
| `tools/build.sh` | Génère le projet et compile l’app pour le simulateur. |
| `cd CarnetCore && swift test` | Tests du cœur de calcul (rapides, sur le Mac). |
| `tools/test.sh` | Tests de l’app sur simulateur (carnet, sauvegarde, lecture de factures, PDF, achats StoreKit). `tools/test.sh NomDeClasse` pour une seule classe. Journal complet : `build/test.log`. |
| `tools/test.sh interface` | Parcours principal dans l’interface (premier démarrage, véhicule, entretien, écran d’achat), sur un carnet temporaire vide. |
| `tools/run.sh nom -ecran garage` | Lance l’app sur le carnet de démonstration fictif et prend une capture dans `build/captures/`. |
| `tools/captures.sh` | Produit les cinq captures brutes en français et en anglais (`docs/app-store/captures-brutes/`). |
| `swift tools/visuels-app-store.swift` | Compose les visuels à déposer sur l’App Store (`docs/app-store/captures/`) et la bannière. |
| `tools/l10n.sh` | Met à jour les catalogues de chaînes et applique les traductions (`tools/traductions/{en,es,it,de}.json`). Échoue s’il manque une traduction. |
| `swift tools/make_icon.swift <fichier.png>` | Redessine l’icône. |

Variables utiles : `SIMULATEUR="iPhone 18 Pro Max"`, `LANGUE=en REGION=en_US`.

## Organisation

```
CarnetCore/                 Paquet Swift : calculs purs, sans interface (argent, unités, relevés, rappels,
                            consommation, bilan, lecture de factures, format de sauvegarde, CSV, prévisions)
Garago/
  App/                      Entrée de l’app, configuration de lancement, carnet de démonstration (débogage)
  Models/Schema.swift       Schéma SwiftData versionné (CarnetSchemaV1 + plan de migration)
  Services/                 Carnet (Logbook), emplacement et bascule du stockage, pièces jointes, OCR,
                            sauvegarde/restauration, PDF, CSV, achat Pro (StoreKit 2), notifications, widget
  Theme/                    Couleurs, formats, libellés localisés
  Views/                    Garage, Entretien, Dépenses, Réglages, Scan, Achat d’occasion
  Intents/                  Raccourcis iPhone (App Intents)
  Resources/                Ressources, catalogues de chaînes, Produits.storekit, manifeste de confidentialité
GaragoWidgets/   Widget « Prochaine échéance »
GaragoTests/     Tests de l’app (hébergés dans l’app, sur simulateur)
GaragoUITests/   Test d’interface du parcours principal
docs/                       Documentation, fiche App Store, guide App Store Connect, captures
tools/                      Scripts
```

## Identifiants (provisoires)

Aucun projet « Moto Carnet » ni identifiant déjà enregistré n’a été trouvé : ces identifiants sont provisoires.
Ils sont centralisés et peuvent être changés avant la première soumission (pas après).

| Élément | Valeur | Où le changer |
|---|---|---|
| Identifiant de l’app | `com.manaprocess.garago` | `project.yml` |
| Widget | `com.manaprocess.garago.widgets` | `project.yml` |
| Groupe d’apps (app ↔ widget) | `group.com.manaprocess.garago` | `project.yml` et `CarnetCore/…/WidgetSnapshot.swift` |
| Achat Pro (non consommable) | `com.manaprocess.garago.pro.lifetime` | `Services/ProStore.swift` et `Resources/Produits.storekit` |
| Type de fichier de sauvegarde | `com.manaprocess.garago.backup` (`.garago`) | `project.yml` et `CarnetCore/…/BackupArchive.swift` |
| Schéma d’URL (widget) | `garago://` | `project.yml` |
| Équipe de signature | `95B46VW3ZB` (reprise du projet Scooter Power) | `project.yml` (`DEVELOPMENT_TEAM`) |
| Contact et URL publiques | provisoires | `App/AppLinks.swift` — voir `docs/app-store/a-fournir.md` |

## Signature et installation sur iPhone

1. Dans le portail développeur Apple (ou laisse Xcode le faire avec la signature automatique) : crée l’identifiant de l’app,
   celui du widget, et le **groupe d’apps** `group.com.manaprocess.garago`, activé pour les deux.
2. Ouvre le projet dans Xcode, onglet *Signing & Capabilities* des cibles `Garago` et `GaragoWidgets` :
   vérifie l’équipe et « Automatically manage signing ».
3. Branche l’iPhone (mode développeur activé), choisis-le comme destination, puis *Run*.
4. Pour tester l’achat sans App Store Connect, garde le schéma `Garago` : il utilise `Produits.storekit` (StoreKit local).

Sans groupe d’apps valide, l’app fonctionne normalement ; seul le widget reste vide.

## Arguments de lancement (version de débogage uniquement)

- `-demo oui` : carnet de démonstration fictif dans un dossier temporaire. Le carnet réel n’est jamais touché.
- `-demo vide` : carnet temporaire vide (tests d’interface du premier démarrage).
- `-simulerPro oui|non` : droit Pro simulé, réservé aux tests et aux captures.
- `-ecran <nom>` : ouvre directement un écran (`garage`, `entretien`, `rappels`, `depenses`, `analyse`, `cout`, `reglages`, `achat`, `scan`, `inspection`, `inspection-detail`, `dossier`, `apercu`, `documents`, `releves`).

En version publiée, ces arguments sont ignorés et le carnet est vide au premier démarrage.

## Tests d’achat : StoreKit local, Sandbox, TestFlight

- **StoreKit local** (`Produits.storekit`) : utilisé par le schéma Xcode et par `ProStoreTests`. Aucun compte, aucun réseau.
  Dans Xcode : *Debug > StoreKit > Manage Transactions* pour rembourser, supprimer ou approuver un achat.
- **Sandbox et TestFlight** : demandent le produit créé dans App Store Connect et l’accord « Paid Apps » actif.
  Voir `docs/app-store/guide-app-store-connect.md`.

## Documentation

- `docs/sauvegarde-et-restauration.md` — format du fichier, stratégie de bascule et de récupération.
- `docs/export-csv.md` — colonnes, encodage, dates, unités, devises.
- `docs/app-store/` — fiches FR/EN, guide App Store Connect, confidentialité, notes de revue, éléments à fournir, captures.
- `docs/bilan.md` — ce qui a été fait, exécuté, et ce qui reste à faire avec le compte Apple ou un iPhone.
