#!/bin/bash
# Produit les captures brutes (FR et EN) avec le carnet de démonstration fictif.
# Usage : tools/captures.sh ["Nom du simulateur"]   (par défaut : iPhone 18 Pro Max, 1320 × 2868)
# DOSSIER=… impose le dossier de sortie (utile avec un simulateur dédié, voir CLAUDE.md).
cd "$(dirname "$0")/.." || exit 1
export SIMULATEUR="${1:-iPhone 18 Pro Max}"
DOSSIER="${DOSSIER:-docs/app-store/captures-brutes/$(echo "$SIMULATEUR" | tr ' ' '-')}"
tools/build.sh | tail -1
xcrun simctl boot "$SIMULATEUR" 2>/dev/null; sleep 5
xcrun simctl ui "$SIMULATEUR" appearance light
xcrun simctl status_bar "$SIMULATEUR" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --cellularMode active
ECRANS=("garage" "scan" "cout" "inspection-detail" "apercu" "garage -vehicule 1" "garage -vehicule 2")
NOMS=(01-garage 02-scan 03-cout-usage 04-achat-occasion 05-dossier-pdf 06-garage-scooter 07-garage-bateau)
for LANGUE in fr en; do
  [ "$LANGUE" = fr ] && export REGION=fr_FR || export REGION=en_US
  export LANGUE
  mkdir -p "$DOSSIER/$LANGUE"
  for i in 0 1 2 3 4 5 6; do
    # Sans guillemets : l'entrée peut porter des arguments supplémentaires (« garage -vehicule 1 »).
    ATTENTE=10 tools/run.sh "tmp-store" -ecran ${ECRANS[$i]} > /dev/null
    [ "$(sips -g pixelWidth build/captures/tmp-store.png | tail -1 | awk '{print $2}')" -gt 2000 ] && echo "ATTENTION : ${NOMS[$i]} ($LANGUE) est en paysage"
    # PNG sans canal alpha, comme l'exige App Store Connect.
    sips -s format jpeg -s formatOptions 95 build/captures/tmp-store.png --out "$DOSSIER/$LANGUE/${NOMS[$i]}.jpg" > /dev/null
  done
done
xcrun simctl status_bar "$SIMULATEUR" clear
sips -g pixelWidth -g pixelHeight "$DOSSIER/fr/01-garage.jpg" | tail -2
ls "$DOSSIER"/*
