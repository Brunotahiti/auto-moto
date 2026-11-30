# Captures d’écran App Store

## Ce qui est livré

**À déposer dans App Store Connect :** `docs/app-store/captures/iPhone-18-Pro-Max/fr/` et `…/en/` — cinq visuels par langue,
**1320 × 2868 px**, JPEG sans transparence : la capture de l’app dans un cadre de téléphone, sur un décor bleu pétrole (Higgsfield),
avec un titre. Les **trois premiers** s’affichent dans les résultats de recherche.

**Source :** `docs/app-store/captures-brutes/iPhone-18-Pro-Max/fr/` et `…/en/` — les captures brutes, mêmes dimensions,
prises sur simulateur avec le carnet de démonstration **entièrement fictif** (prestataires, immatriculation et VIN inventés).

| Fichier | Écran | État |
|---|---|---|
| `01-garage.jpg` | Garage | Berline hybride, sélecteur de véhicules, échéance dépassée, actions rapides |
| `02-scan.jpg` | Scan et confirmation | Facture fictive lue, étapes terminées, champs « Détecté » |
| `03-cout-usage.jpg` | Coût d’usage | Consommation, énergie rechargée, coût aux 100 km (FR) ou par mile (EN) |
| `04-achat-occasion.jpg` | Mode achat d’occasion | Inspection d’un scooter, progression « 8 sur 26 » |
| `05-dossier-pdf.jpg` | Dossier de revente | Aperçu du PDF |

Pour les refaire : `tools/captures.sh` (captures brutes), puis `swift tools/visuels-app-store.swift` (visuels à déposer). Captures brutes seules : `tools/captures.sh` (ou `tools/captures.sh "iPhone 17"` pour 1206 × 2622).

## Dimensions (vérifié le 29/11/2026)

Source : https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/

- 1 à 10 captures par taille d’écran ; formats JPEG ou PNG ; ni canal alpha ni transparence.
- 1320 × 2868 fait partie des tailles acceptées pour « iPhone with Dynamic Island (large display) » (avec 1290 × 2796 et 1260 × 2736).
- « iPhone with Dynamic Island (medium display) » accepte 1206 × 2622 et 1179 × 2556.
- Si l’interface est identique entre tailles, la plus haute résolution requise suffit : App Store Connect réduit pour les autres.

À vérifier dans App Store Connect au moment du dépôt (la documentation est ambiguë sur ce point) :
quelle taille est strictement obligatoire — Apple cite « au moins une capture pour iPhone avec Dynamic Island (medium display) ».
En cas de demande, génère la série 1206 × 2622 avec `tools/captures.sh "iPhone 17"`.

## iPhone Duo — à faire avant avril 2027

Apple annonce des captures **iPhone Duo** obligatoires à partir d’avril 2027 pour les apps construites avec le SDK iOS 27.1 ou ultérieur
(écran externe 1398 × 2034, écran interne 2007 × 2853). La capture sur le simulateur « iPhone Duo » n’a pas abouti pendant cette session
(l’app ne s’y est pas installée à temps) : l’affichage sur iPhone Duo **n’a donc pas été vérifié**. À refaire : `tools/captures.sh "iPhone Duo"`.

## Pages produit personnalisées

Trois jeux de visuels (achat d’occasion, deux-roues et bateaux, revente) et leurs textes promotionnels : voir `pages-personnalisees.md`.

## Bannière

`docs/app-store/banniere/banniere-garago-{fr,en}.jpg` : bannière large 2688 × 1152 px (site, réseaux, e-mail). L’App Store n’a pas
d’emplacement d’en-tête pour une app standard : elle n’est pas à déposer dans App Store Connect.

## Ressource « Résultats de recherche »

`docs/app-store/recherche/` : images **3840 × 2560 px**, JPEG sans transparence, pour l’emplacement « Résultats de recherche »
d’App Store Connect. Une seule est à déposer :

- `recherche-garago-titre-fr-3840x2560.jpg` et `…-titre-en-…` : « Garago » et le sous-titre au-dessus des véhicules ;
- `recherche-garago-3840x2560.jpg` : sans texte.

Constaté le 29/11/2026 : App Store Connect liste 5244 × 2950, 3840 × 2560 et 1920 × 1280, mais a refusé un JPEG 5244 × 2950
(« dimensions non valides ») et accepté le 3840 × 2560. Son aperçu affiche l’image en bandeau d’environ 1,9:1 calé en haut : le bas
disparaît. Le contenu tient donc entre 10,5 % et 79 % de la hauteur.
Source Higgsfield : `docs/visuels/recherche.png` ; composition : `swift tools/visuels-app-store.swift`.
Sans cette ressource, Apple utilise les captures.
