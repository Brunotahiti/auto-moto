# Sauvegarde et restauration

La sauvegarde est gratuite. C’est un fichier unique `Garago-AAAA-MM-JJ.garago` qui contient
tout le carnet : véhicules, relevés, entretiens et lignes de détail, dépenses, pleins, recharges, rappels, documents,
inspections, pièces jointes et photos. **Les droits d’achat n’y figurent pas** : ils restent gérés par StoreKit
(« Restaurer mes achats » est une action distincte de « Restaurer une sauvegarde »).

Le fichier n’est pas chiffré : l’app prévient qu’il contient des données privées avant de le partager.

## Format (version 1)

```
8 octets   signature « MCVBAK01 »
4 octets   longueur de l’en-tête (entier non signé, gros-boutiste)
n octets   en-tête JSON (manifeste)
d octets   données JSON (tout le carnet)
…          fichiers joints, bout à bout, dans l’ordre du manifeste
```

- **Manifeste** : identifiant du format, version, version de l’app, date, nombre de fiches par type,
  taille et empreinte SHA-256 des données, et pour chaque fichier son nom, sa taille et son empreinte SHA-256.
- **Dates** : nombre de secondes depuis le 1er janvier 2001 UTC, écrit par le motif binaire du nombre (entier de 64 bits),
  pour une restitution exacte.
- **Argent** : entiers en unités mineures + code ISO. Un montant absent est `null`, jamais zéro.
- Un champ ajouté dans une version future doit être optionnel, pour que les anciens fichiers restent lisibles.

Code : `CarnetCore/Sources/CarnetCore/BackupModel.swift` et `BackupArchive.swift`.

## Vérifications avant tout remplacement

À l’ouverture d’un fichier (`BackupArchive.open`), avant de proposer la restauration :

1. signature et version (une version plus récente que l’app est refusée) ;
2. limites de taille : en-tête 8 Mo, données 64 Mo, 40 Mo par fichier, 5 000 fichiers, 2 Go au total, 200 000 fiches ;
3. taille réelle du fichier égale à la somme annoncée (fichier tronqué refusé) ;
4. empreinte des données ;
5. identifiants uniques, relations (chaque fiche a son véhicule, chaque pièce son propriétaire), valeurs valides ;
6. noms de fichiers sûrs : un seul composant, jamais de chemin ni de `..` ;
7. tous les fichiers référencés sont présents, aucun fichier en trop.

L’app présente ensuite le contenu (date, version, nombre de fiches) et demande de confirmer le remplacement.

## Stratégie de bascule et de récupération

Le carnet vit dans `Application Support/Carnet/` :

```
actif.json            {"active": "carnet-<uuid>"}   ← pointeur
carnet-<uuid>/        le carnet en service : carnet.store (SwiftData) + pieces/
preparation-<uuid>/   une restauration en cours de préparation
conserve-…/           un carnet mis de côté à la demande après une erreur d’ouverture
```

Restauration (`BackupService.restore`) :

1. création de `preparation-<uuid>/` ;
2. extraction des pièces, avec vérification de l’empreinte de chacune ;
3. création d’une base SwiftData neuve dans ce dossier, insertion de toutes les fiches, enregistrement ;
4. relecture : le nombre de fiches doit être exactement celui de la sauvegarde, chaque pièce doit exister ;
5. renommage en `carnet-<uuid>` puis **écriture atomique de `actif.json`** : c’est le seul point de non-retour ;
6. suppression de l’ancien carnet, rechargement de l’app, reprogrammation des notifications.

Tout échec aux étapes 1 à 5 supprime la préparation : **le carnet antérieur n’a jamais été touché**.
Si l’app est fermée en cours de route, le pointeur désigne toujours l’ancien carnet ; les dossiers non référencés
sont nettoyés au lancement suivant (`StoreLocation.cleanOrphans`).

Cas particuliers :

- **Pointeur perdu ou illisible** : il est reconstruit à partir du carnet le plus récent ; rien n’est supprimé.
- **Carnet introuvable ou illisible** : l’app affiche une erreur avec « Réessayer ». Elle ne réinitialise rien.
  « Démarrer un carnet vide » (confirmation demandée) met l’ancien dossier de côté sous `conserve-…` sans le supprimer.
- **Suppression du carnet** (Réglages) : même mécanisme, avec un carnet vide.

Tests : `BackupRestoreTests` (échec provoqué après l’extraction, après l’insertion et juste avant la bascule, puis relance ;
pièce altérée ; fichier invalide ; interruption ; pointeur perdu ; carnet introuvable) et `BackupTests` dans le cœur.

## Compatibilité « Moto Carnet »

Aucun projet ni sauvegarde « Moto Carnet » n’a été trouvé : il n’y a pas de migration à assurer.
Le format étant versionné, une lecture d’anciens formats pourra être ajoutée dans `BackupArchive.open`.

## Protection des fichiers

- Pièces jointes et photos : protection iOS « complète » (lisibles seulement iPhone déverrouillé), posée à l’écriture.
- Base SwiftData : protection iOS par défaut (accessible après le premier déverrouillage).
- Sauvegardes, PDF et CSV sont écrits dans un dossier temporaire et supprimés à la fermeture de la feuille de partage.
- Aucune facture, aucun document, VIN ou immatriculation n’est écrit dans les journaux.
