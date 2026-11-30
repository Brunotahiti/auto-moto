# Pages produit personnalisées

Trois pages prêtes à créer dans App Store Connect. Chacune reprend les captures de l’app dans un ordre adapté à son public,
avec son propre texte promotionnel. Le nom, l’icône, le sous-titre et la description restent ceux de la page par défaut.

Les visuels sont dans `docs/app-store/pages-personnalisees/<page>/{fr,en}/`, numérotés dans l’ordre de dépôt (1320 × 2868, JPEG).
Pour les refaire : `tools/captures.sh`, puis `swift tools/visuels-app-store.swift`.

## À quoi elles servent

Une page personnalisée n’apparaît pas dans la recherche : elle s’ouvre par son **lien direct** (publicité, réseau social, e-mail, site)
ou sert de destination à une publicité Apple Ads. Sans campagne, elles n’apportent rien ; elles peuvent attendre la sortie.

## Créer une page

*App Store Connect > l’app > Pages produit personnalisées > Créer une page produit personnalisée.*

1. Donne-lui le **nom de référence** ci-dessous (visible de toi seul).
2. Pars d’une page vierge ou d’une copie de la page par défaut.
3. Pour chaque langue (français, anglais) : dépose les 5 captures dans l’ordre, colle le texte promotionnel.
4. Soumets la page : elle passe en revue séparément et peut l’être sans nouvelle version de l’app.
5. Une fois approuvée, copie son URL (elle se termine par `?ppid=…`) et utilise-la dans ta campagne.

Ces étapes et le nombre maximal de pages (70 par app, de mémoire) n’ont pas été revérifiés dans la documentation d’Apple :
suis ce qu’affiche App Store Connect s’il diffère.

## 1. Achat d’occasion

- **Nom de référence** : `Achat occasion`
- **Public** : quelqu’un qui cherche une voiture ou un deux-roues d’occasion.
- **Dossier** : `pages-personnalisees/occasion/`
- **Ordre** : inspection · garage · scan · coût d’usage · dossier PDF

Texte promotionnel FR (145 caractères) :

> Avant d’acheter d’occasion, inspectez point par point avec une liste adaptée au véhicule. Puis suivez son entretien et ses dépenses, sans compte.

Texte promotionnel EN (132 caractères) :

> Buying used? Inspect point by point with a checklist made for the vehicle. Then track its maintenance and costs. No account, no ads.

## 2. Deux-roues et bateaux

- **Nom de référence** : `Deux-roues et bateaux`
- **Public** : propriétaires de scooter, moto, bateau ou jet-ski, mal servis par les carnets pensés pour la voiture.
- **Dossier** : `pages-personnalisees/deux-roues-et-bateaux/`
- **Ordre** : garage scooter · garage bateau · garage voiture · coût d’usage · scan

Texte promotionnel FR (145 caractères) :

> Scooter, moto, bateau ou jet-ski : chaque véhicule a son compteur, en kilomètres ou en heures moteur. Rappels d’entretien, dépenses et documents.

Texte promotionnel EN (147 caractères) :

> Scooter, motorcycle, boat or jet ski: each vehicle gets its own meter, in miles or engine hours. Service reminders, costs and documents in one app.

## 3. Revente

- **Nom de référence** : `Revente`
- **Public** : quelqu’un qui prépare la vente de son véhicule.
- **Dossier** : `pages-personnalisees/revente/`
- **Ordre** : dossier PDF · garage · scan · coût d’usage · inspection

Texte promotionnel FR (153 caractères) :

> Vendez plus sereinement : un dossier d’entretien PDF propre, avec l’historique et les justificatifs. Vos informations privées restent exclues par défaut.

Texte promotionnel EN (134 caractères) :

> Sell with confidence: a clean PDF maintenance file with the full history and receipts. Your private details stay out of it by default.

## À savoir

- Le dossier de revente PDF et le scan de factures sont des fonctions **Pro** : la page « Revente » met donc en avant un achat intégré.
  La description de la page par défaut le précise déjà.
- Les longueurs indiquées sont celles des textes ci-dessus (limite Apple : 170 caractères) ; recompte si tu les modifies.
