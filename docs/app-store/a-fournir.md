# Ce que Bruno doit fournir ou confirmer

## Coordonnées et adresses (`Garago/App/AppLinks.swift`)

| Élément | Valeur provisoire | À faire |
|---|---|---|
| E-mail d’assistance | `sav@manaprocess.com` | Confirmé par Bruno le 29/11/2026. |
| URL de la politique de confidentialité | `https://manaprocess.com/garago/privacy.html` | En ligne et vérifiée le 30/11/2026. Version anglaise : `https://manaprocess.com/garago/en/privacy.html`. |
| URL d’assistance | `https://manaprocess.com/garago/support.html` | En ligne et vérifiée le 30/11/2026. Version anglaise : `https://manaprocess.com/garago/en/support.html`. |
| URL marketing | `https://manaprocess.com/garago/` | Facultative. |

Le site est en français à la racine et en anglais sous `en/` ; l’app ouvre la version qui correspond à sa langue.
Dans App Store Connect, saisis l’URL anglaise dans la fiche anglaise.

Pour republier le site après une modification de `docs/*.html` ou `docs/en/*.html` : `deploy/publier-site.sh`.

## App Store Connect

- Nom légal de l’éditeur et mention de copyright (ex. « © 2026 ManaProcess »).
- Contact pour la revue : nom, e-mail, téléphone au format international (`+689…`).
- Classification d’âge (questionnaire : aucun contenu sensible).
- Catégorie principale et secondaire.
- Accord « Paid Apps » accepté par le titulaire du compte, coordonnées bancaires et fiscales (nécessaires même pour tester en Sandbox).
- Catégorie fiscale de l’achat intégré.
- Prix : voir `guide-app-store-connect.md` (le franc pacifique n’est pas une devise App Store documentée).

## Décisions à confirmer

- **Nom** : « Garago », retenu par Bruno le 29/11/2026, identique dans toutes les langues. Une recherche web n’a trouvé aucune app de ce nom, mais ce n’est ni une vérification de marque ni une réservation : crée la fiche dans App Store Connect pour réserver le nom, et vérifie la marque (INPI, EUIPO) avant de communiquer.
- **Identifiants** : `com.manaprocess.garago` et `…pro.lifetime` sont provisoires ; ils deviennent définitifs à la première soumission
  (l’identifiant d’un achat intégré ne peut plus être modifié ni réutilisé une fois enregistré).
- **Équipe de signature** : `95B46VW3ZB` est reprise de Scooter Power (compte `com.brunotahiti…`). Si ManaProcess publie sous un autre compte, change `DEVELOPMENT_TEAM` dans `project.yml`.
- **Groupe d’apps** `group.com.manaprocess.garago` à créer dans le compte développeur (pour le widget).
