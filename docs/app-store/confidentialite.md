# Confidentialité — brouillon de politique et réponses au formulaire App Store

Ce brouillon correspond au code livré : l’app ne fait **aucune requête réseau** de son propre chef, n’embarque **aucun SDK tiers**
et ne contient ni publicité ni mesure d’audience. À faire relire avant publication, puis à publier à l’URL indiquée dans `a-fournir.md`.

---

## Politique de confidentialité — Garago

*Dernière mise à jour : [DATE À COMPLÉTER]*

Garago est édité par ManaProcess ([RAISON SOCIALE ET ADRESSE À COMPLÉTER]). Contact : [E-MAIL À COMPLÉTER].

### En résumé

Nous ne collectons aucune donnée. Tout ce que vous saisissez dans l’app reste sur votre iPhone.

### Les données que vous saisissez

Véhicules, relevés de compteur, entretiens, dépenses, pleins, recharges, rappels, documents, photos, factures et inspections
sont enregistrés uniquement dans l’app, sur votre appareil. Il n’y a ni compte utilisateur ni serveur : nous n’y avons pas accès.

Si la sauvegarde iCloud ou la sauvegarde sur ordinateur de votre iPhone est activée, ces données font partie de la sauvegarde de votre
appareil, gérée par Apple selon vos réglages.

### Lecture des factures et des documents

La reconnaissance de texte est réalisée par iOS, sur votre appareil, sans connexion. Aucun document n’est envoyé à un service en ligne.

### Appareil photo et photothèque

L’app demande l’accès à l’appareil photo uniquement lorsque vous choisissez de photographier une facture, un document ou votre véhicule.
Les photos choisies dans votre photothèque le sont par le sélecteur du système : l’app n’accède qu’aux photos que vous sélectionnez.

### Notifications

Si vous l’autorisez, l’app programme des notifications locales pour vos rappels datés. Elles sont créées sur votre appareil ;
aucun serveur n’est utilisé.

### Ce qui peut quitter l’app

Uniquement ce que vous décidez de partager avec la feuille de partage d’iOS : un fichier de sauvegarde, un dossier PDF, un export CSV.
Ces fichiers peuvent contenir des données privées (immatriculation, numéro de série, factures). Le dossier de revente exclut par défaut
les notes privées, l’immatriculation, le numéro de série et les pièces jointes.

### Achat intégré

L’achat « Pro » est traité par Apple, via l’App Store. Nous ne recevons ni votre identité, ni vos coordonnées, ni vos moyens de paiement.
Apple nous transmet des rapports de ventes agrégés.

### Publicité, suivi et mesure d’audience

L’app ne contient ni publicité, ni outil de suivi, ni mesure d’audience, ni bibliothèque tierce.

### Suppression de vos données

« Réglages > Supprimer le carnet » efface toutes vos données de l’app. Supprimer l’app les efface aussi.

### Enfants

L’app ne s’adresse pas spécifiquement aux enfants et ne collecte aucune donnée.

### Modifications

Toute modification de cette politique sera publiée sur cette page, avec sa date.

---

## Privacy Policy — Garago (English)

*Last updated: [DATE]*

Garago is published by ManaProcess ([LEGAL NAME AND ADDRESS]). Contact: [EMAIL].

**In short:** we collect no data. Everything you enter stays on your iPhone.

- **Your entries** (vehicles, readings, services, expenses, fill-ups, charges, reminders, documents, photos, invoices, inspections) are stored only in the app, on your device. There is no account and no server; we have no access to them. If your iPhone’s iCloud or computer backup is on, they are part of your device backup, managed by Apple under your settings.
- **Invoice and document reading** uses iOS text recognition on your device, without a connection. No document is sent to an online service.
- **Camera and photos:** camera access is requested only when you choose to photograph an invoice, a document or your vehicle. Photos are picked with the system picker; the app only receives the photos you select.
- **Notifications:** with your permission, the app schedules local notifications for dated reminders, on your device.
- **What can leave the app:** only what you choose to share through the iOS share sheet — a backup file, a PDF file, a CSV export. These files may contain private data. The resale file excludes private notes, license plate, serial number and attachments by default.
- **In-app purchase:** the Pro purchase is processed by Apple through the App Store. We receive neither your identity nor your payment details, only aggregated sales reports.
- **Ads, tracking, analytics:** none, and no third-party library.
- **Deleting your data:** “Settings > Delete the logbook” erases everything; deleting the app does too.

---

## Réponses au formulaire « App Privacy » d’App Store Connect

*App Privacy > Get Started > **« No, we do not collect data from this app »** > Save.* Aucune autre question n’est posée.

Justification, d’après la définition d’Apple (https://developer.apple.com/app-store/app-privacy-details/, lue le 29/11/2026) :

- « Collecter » signifie transmettre des données hors de l’appareil de façon à ce que le développeur ou ses partenaires y aient accès.
  Les données traitées uniquement sur l’appareil ne sont pas « collectées ».
- Le développeur n’a pas à déclarer les données collectées par Apple.
- Une information de paiement saisie hors de l’app, à laquelle le développeur n’a jamais accès, n’est pas collectée.
  (Apple ne nomme pas explicitement les achats intégrés sur cette page : c’est une application de la règle générale.)

Vérification dans le code :

| Question | Réponse | Preuve |
|---|---|---|
| Requêtes réseau de l’app | Aucune | Pas d’`URLSession` ; seuls StoreKit (Apple) et les liens ouverts dans Safari à la demande |
| SDK tiers | Aucun | Une seule dépendance : le paquet local `CarnetCore` |
| Publicité, suivi | Aucun | `NSPrivacyTracking = false` dans `PrivacyInfo.xcprivacy` |
| Données envoyées au widget | Nom du véhicule, prochaine échéance, dernier relevé | `WidgetSnapshot` ; ni immatriculation, ni VIN, ni facture, ni prix (test `testInstantaneDuWidgetSansDonneesPrivees`) |
| Journalisation | Aucune facture, document, VIN ou immatriculation | Aucun `print`/`Logger` sur ces données |

À cocher aussi : l’app **n’utilise pas** l’identifiant publicitaire (IDFA).
L’URL de politique de confidentialité reste obligatoire, et Apple demande un lien dans l’app : il est dans **Réglages > Confidentialité**.
