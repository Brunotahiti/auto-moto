# Guide App Store Connect — première soumission avec achat intégré

Faits vérifiés sur les pages officielles Apple le **29 novembre 2026** (liens à côté de chaque point).
Les pages d’aide Apple ne sont pas datées : relis-les au moment du dépôt. Les points que je n’ai pas pu confirmer sont listés à la fin.

## 0. Version de Xcode et du SDK

- En vigueur depuis le 28 avril 2026 : app construite avec Xcode 26 ou ultérieur et un SDK iOS 26 ou ultérieur.
- Annoncé pour avril 2027 : SDK iOS 27 ou ultérieur.
- Le projet (Xcode 27.2, SDK iOS 27.2, iOS 17 minimum) répond aux deux.

Sources : https://developer.apple.com/news/upcoming-requirements/ · https://developer.apple.com/app-store/submitting/

## 1. Avant de commencer (compte)

1. Le **titulaire du compte** accepte l’accord « Paid Apps » (section Business) et renseigne banque et fiscalité.
   L’accord doit être **actif** pour proposer des achats intégrés, et aussi pour les tester en Sandbox.
   https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/overview-for-configuring-in-app-purchases/
2. Dans le portail développeur : identifiant de l’app, identifiant du widget, groupe d’apps `group.com.manaprocess.garago`.
3. Dans App Store Connect : crée l’app (*Apps > +*), identifiant `com.manaprocess.garago`, langue principale français.

## 2. Créer l’achat non consommable

*Apps > l’app > Monetization > In-App Purchases > (+) > Non-Consumable.*
https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/create-consumable-or-non-consumable-in-app-purchases/

| Champ | Valeur |
|---|---|
| Reference Name (64 caractères max, interne) | `Pro à vie` |
| Product ID (non modifiable, jamais réutilisable) | `com.manaprocess.garago.pro.lifetime` |
| Display Name (2 à 30 caractères) | FR : `Garago Pro` · EN : `Garago Pro` |
| Description (45 caractères max) | FR : `Tous vos véhicules, scan, graphiques, PDF.` · EN : `All vehicles, scanning, charts, PDF.` |
| Review Notes | voir `notes-revue.md` |
| App Review Screenshot | une capture de l’écran d’achat (à faire depuis Xcode, voir § 6) |

Champs : https://developer.apple.com/help/app-store-connect/reference/in-app-purchase-information/
Il faut aussi définir la **catégorie fiscale** et, d’après Apple, générer les clés d’achat intégré (même page « overview »).
L’identifiant doit être exactement celui de `Services/ProStore.swift`.

Statut initial : **Prepare for Submission** (il couvre aussi les métadonnées manquantes), puis Ready for Review, Waiting for Review, In Review, Approved.
https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-statuses

## 3. Prix par vitrine

*L’achat > Price Schedule > Add Pricing > pays de base > prix > écran des prix comparables > Confirm.*
https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-a-price-for-an-in-app-purchase/

- Tu choisis un pays de base et un palier ; Apple calcule les prix des autres vitrines (175 vitrines, 44 devises) et les réajuste.
  Le prix du pays de base n’est jamais modifié par Apple.
- À l’écran des prix comparables, tu peux fixer un prix personnalisé pour un pays ; Apple ne l’ajuste plus ensuite.
- **Franc pacifique** : la Polynésie française et la Nouvelle-Calédonie n’apparaissent pas dans les listes de vitrines consultées,
  et XPF ne figure pas parmi les devises des rapports financiers. Apple ne documente pas à quelle vitrine un client polynésien est rattaché.
- **Prix retenu par Bruno le 29/11/2026 : 14,99 €** (14,99 $ aux États-Unis), soit environ 1 790 F CFP à la parité fixe
  (1 € = 119,33 F CFP). La cible d’origine, « environ 1 990 F CFP », ne pouvait probablement pas être saisie telle quelle.
  Choisis le palier 14,99 € comme prix de base et laisse Apple calculer les autres pays.
  Prends la France comme pays de base, puis regarde dans *Pricing and Availability* ce qui est proposé pour la Polynésie française.
- L’app affiche toujours le prix renvoyé par StoreKit (`Product.displayPrice`), jamais un prix écrit en dur.

## 4. Soumettre le premier achat intégré

Règle Apple : le **premier** achat intégré de chaque type doit être soumis **avec une nouvelle version de l’app**.
https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase/

1. Envoie le build (Xcode : *Product > Archive > Distribute App > App Store Connect*).
2. Remplis la fiche de la version 1.0 (textes : `fiche-fr.md`, `fiche-en.md` ; captures : `captures.md`), sélectionne le build.
3. *Monetization > In-App Purchases > l’achat > **Add for Review*** : ajoute-le à la soumission brouillon de la version 1.0
   (ou « Create New Submission », en choisissant la plateforme et la version).
4. Vérifie que la version **et** l’achat sont dans la même soumission, puis **Submit for Review**.

Rôle nécessaire : titulaire du compte, Admin ou App Manager.

## 5. Formulaires

- **App Privacy** : *App Privacy > Get Started > « No, we do not collect data from this app »*. Voir `confidentialite.md`.
  https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/
- **Export compliance** : l’app déclare `ITSAppUsesNonExemptEncryption = NO` dans son Info.plist (elle n’utilise aucun chiffrement propre ; elle ne fait aucune requête réseau).
  https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations
- **Manifeste de confidentialité** : `Garago/Resources/PrivacyInfo.xcprivacy` déclare UserDefaults (CA92.1) et les dates de fichiers du conteneur de l’app (C617.1).
  https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
- **Classification d’âge**, **copyright**, **URL d’assistance** et **URL de confidentialité** : obligatoires. Voir `a-fournir.md`.

## 6. Tester l’achat

Comparatif Apple : https://developer.apple.com/documentation/storekit/testing-at-all-stages-of-development-with-xcode-and-the-sandbox

### a) StoreKit local dans Xcode (aucun compte, aucun réseau)

Le schéma `Garago` utilise `Garago/Resources/Produits.storekit`.
Lance l’app depuis Xcode, ouvre une fonction Pro, achète. *Debug > StoreKit > Manage Transactions* permet de supprimer,
rembourser (révocation) ou approuver un achat en attente. C’est ici que tu prends la capture de l’écran d’achat avec le prix.
Les tests automatiques `ProStoreTests` utilisent ce même fichier.

### b) Sandbox (iPhone, build de développement)

1. Produit créé dans App Store Connect avec au minimum nom de référence, identifiant, nom localisé et prix ; accord Paid Apps actif.
2. *Users and Access > Sandbox* : crée un compte testeur.
3. Sur l’iPhone (mode développeur) : *Réglages > Développeur > Compte Sandbox*.
4. Dans Xcode, retire le fichier StoreKit du schéma (*Edit Scheme > Run > Options > StoreKit Configuration : None*), puis lance sur l’iPhone.
5. Parcours à vérifier : achat, annulation, « Restaurer mes achats », relance de l’app, puis effacement de l’historique et nouvelle vérification.

Effacer l’historique d’un testeur : *Users and Access > Sandbox > le testeur > Clear Purchase History* (irréversible), ou sur l’iPhone
*Réglages > Développeur > compte Sandbox > Manage > Clear Purchase History*, puis déconnexion et reconnexion.
https://developer.apple.com/help/app-store-connect/test-in-app-purchases/manage-sandbox-apple-account-settings/

### c) TestFlight

TestFlight utilise l’environnement Sandbox : aucun débit réel.
https://developer.apple.com/help/app-store-connect/test-a-beta-version/testing-subscriptions-and-in-app-purchases-in-testflight/

## 7. Points non confirmés (à vérifier dans l’interface)

- Les tailles de capture strictement obligatoires (voir `captures.md`).
- Le caractère obligatoire de la capture de revue et des notes de revue de l’achat : Apple demande de les fournir sans écrire qu’elles sont obligatoires. Fournis-les.
- L’emplacement exact du bouton « Add for Review » et l’existence d’une section « In-App Purchases and Subscriptions » sur la page de version.
- Le rattachement de la Polynésie française à une vitrine et la devise affichée.
- Le jour exact de l’échéance d’avril 2027 (SDK iOS 27, captures iPhone Duo).
