# Garago — contexte du projet

App iPhone native de ManaProcess (SwiftUI, SwiftData, StoreKit 2, Vision, PDFKit, Swift Charts, WidgetKit, App Intents). iOS 17 minimum.
Tout est local : pas de compte, pas de serveur, pas de SDK tiers, aucune requête réseau.

## À savoir avant de modifier

- Le projet Xcode est **généré** : modifier `project.yml`, jamais `Garago.xcodeproj`. Les fichiers `Info.plist` et `.entitlements`
  sont réécrits par XcodeGen à partir de `project.yml` (un fichier `.entitlements` édité à la main est vidé à la génération suivante).
- Commandes : `tools/build.sh`, `cd CarnetCore && swift test`, `tools/test.sh`, `tools/test.sh interface`, `tools/l10n.sh`. Voir `README.md`.
- Les calculs vivent dans `CarnetCore` (pur, testé sur le Mac). L’app ne recalcule rien elle-même.
- Toutes les écritures passent par `Logbook` puis `AppEnvironment.dataDidChange()` (enregistrement, notifications, widget).
- Fiches reliées par identifiant (`vehicleUID`, `ownerUID`, `sourceUID`), pas par relations SwiftData : les suppressions en cascade sont dans `Logbook`.
- Le compteur d’un entretien, d’un plein ou d’une recharge est un `Reading` lié par `sourceUID` : source unique de vérité.

## Règles du produit

- Argent : entiers en unités mineures + code ISO ; `nil` = non renseigné, jamais zéro ; totaux par devise, aucune conversion.
- Distances stockées en km, heures en heures, carburant en litres ; l’unité d’affichage ne modifie jamais les données
  (gallons et mpg : `FuelUnits` dans le cœur, réglage `AppSettings.fuelUnits`).
- Pas de score de « santé », pas de périodicité inventée, pas d’écran d’achat au démarrage.
- Ne jamais journaliser factures, documents, VIN ou immatriculations.
- Ne jamais faire perdre de données : schéma SwiftData versionné (`CarnetSchemaV1`), migrations additives via `CarnetMigrationPlan`,
  format de sauvegarde versionné (tout nouveau champ est optionnel), restauration préparée à part puis bascule atomique.
- Textes : clés en français dans le code, traductions dans `tools/traductions/{en,es,it,de}.json` (pluriels dans `pluriels.json`) ; `tools/l10n.sh` échoue s’il manque une traduction dans une des quatre langues. Les catalogues `InfoPlist.xcstrings` et `AppShortcuts.xcstrings` se traduisent à la main.
- Espagnol, italien et allemand (tutoiement) ajoutés le 30/11/2026, non relus par des natifs. La lecture de factures ne reconnaît que les libellés français et anglais ; le site et la fiche App Store n’existent qu’en français et en anglais.
- Pro : `ProFeature` et `AccessPolicy` (cœur). Sans Pro, un seul véhicule modifiable ; les autres restent consultables et sauvegardables.

## Visuels

- Illustrations 3D (Higgsfield) dans `Assets.xcassets/Illustrations/` : `Vehicule-<type>` (une par `VehicleKind`) et `Illustration-<nom>`.
  Style à conserver pour toute nouvelle image : rendu 3D « studio », blanc nacré avec accents bleu pétrole #096A70, fond transparent,
  vue trois quarts avant tournée vers la gauche, aucun texte, aucune marque. Format HEIC, 1080 px de large.
- Un nouveau type de véhicule demande son illustration `Vehicule-<rawValue>`.
- Vidéo d’introduction `Garago/Resources/Intro.mp4` (Higgsfield, 6 s, 720×1280, titrée en anglais), jouée une seule fois au premier
  lancement (`IntroVideo.swift`, réglage `hasSeenIntro`). Masquée en démonstration et en test ; `-intro oui` la rejoue.
  Sources et versions FR / sans texte dans `docs/app-store/video/`.

## Pièges rencontrés

- Sur simulateur, poser une protection de fichier sur un **dossier** fait échouer les écritures atomiques dedans (erreur 513).
  La protection est posée fichier par fichier, après l’écriture (`AttachmentStore`).
- Une date encodée en nombre décimal JSON, ou convertie via 1970, perd parfois son dernier chiffre : la sauvegarde écrit le motif binaire
  de `timeIntervalSinceReferenceDate`.
- `AppStore.sync()` ouvre la demande de connexion au compte Apple, même sur simulateur : dans les tests, `ProStore.synchronize` est remplacé.
- Lancée par `simctl` (hors Xcode), l’app n’a pas le fichier StoreKit local : l’écran d’achat affiche « indisponible ». Pour voir le prix, lancer depuis Xcode.
- Après un changement de signature de fonction, une compilation incrémentale a déjà produit une erreur d’édition de liens : `touch` du fichier appelant, ou nettoyer `build/`.

- Captures App Store : d’autres sessions utilisent les mêmes simulateurs (rotation, autre app au premier plan, lien « ◀ autre app »
  dans la barre d’état). Utiliser le simulateur dédié `Garago-Captures` :
  `DOSSIER=docs/app-store/captures-brutes/iPhone-18-Pro-Max tools/captures.sh "Garago-Captures"`, puis **regarder chaque capture**
  (un écran pris en pleine transition sort vide ou grisé).

## Site web

`docs/index.html`, `privacy.html`, `support.html`, `style.css` : site public, servi par nginx sur le VPS (`/opt/garago-site`,
conteneur `garago-site`, `https://manaprocess.com/garago/`, par une règle Traefik plus précise que celle du site vitrine). Publication : `deploy/publier-site.sh` (accord de Bruno avant toute écriture en prod).
Version anglaise dans `docs/en/` (mêmes trois pages, feuille de style commune) : toute modification d’une page se fait dans les deux langues.
`AppLinks` ouvre la page française ou anglaise selon la langue de l’app.

## Identifiants provisoires

Voir le tableau du `README.md` et `docs/app-store/a-fournir.md`. Ils deviennent définitifs à la première soumission.
