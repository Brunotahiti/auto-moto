# Export CSV (Pro)

Deux fichiers, produits depuis **Dépenses > Analyse > Exporter en CSV** : `depenses-AAAA-MM-JJ.csv` et `releves-AAAA-MM-JJ.csv`.

## Format commun

- Encodage **UTF-8 avec BOM** (s’ouvre correctement dans Excel et Numbers).
- Séparateur **point-virgule** ; fins de ligne **CRLF**.
- Un champ qui contient un point-virgule, un guillemet ou un saut de ligne est entouré de guillemets ; les guillemets sont doublés.
- Dates au format **AAAA-MM-JJ** (calendrier et fuseau de l’iPhone).
- Nombres avec un **point décimal**, sans séparateur de milliers.
- Les noms de colonnes sont fixes (en français, sans accents) quelle que soit la langue de l’app.

## depenses-….csv

Une ligne par fiche (entretien, plein, recharge, dépense). Chaque fiche figure une seule fois.

| Colonne | Contenu |
|---|---|
| `date` | Date de la fiche |
| `vehicule` | Nom affiché du véhicule |
| `poste_code` | Code stable : `maintenance`, `fuel`, `charging`, `expense.insurance`, `expense.parking`, `expense.toll`, `expense.tax`, `expense.fine`, `expense.equipment`, `expense.cleaning`, `expense.financing`, `expense.storage`, `expense.other` |
| `poste` | Libellé du poste dans la langue de l’app |
| `libelle` | Catégorie d’entretien, « Plein complet/partiel », « Recharge » ou libellé de la dépense |
| `prestataire` | Prestataire, station ou lieu |
| `montant` | Montant payé dans la devise de la fiche (`27800`, `65.90`). **Vide = montant non renseigné** ; `0.00` = gratuit |
| `devise` | Code ISO 4217 (`XPF`, `EUR`, `USD`…). Vide si le montant est vide. Aucune conversion |
| `quantite` | Litres (plein) ou kWh (recharge), sinon vide |
| `unite_quantite` | `L` ou `kWh` |
| `fiche_id` | Identifiant unique de la fiche |

## releves-….csv

Une ligne par relevé de compteur, par ordre chronologique.

| Colonne | Contenu |
|---|---|
| `date` | Date du relevé |
| `vehicule` | Nom affiché du véhicule |
| `compteur` | `distance` ou `heures` |
| `valeur` | Valeur dans l’unité d’affichage du véhicule |
| `unite` | `km`, `mi` ou `h` |
| `valeur_normalisee` | Valeur enregistrée : kilomètres ou heures |
| `unite_normalisee` | `km` ou `h` |
| `origine` | `manual`, `service`, `fuel` ou `charge` |
| `releve_id` | Identifiant unique du relevé |
