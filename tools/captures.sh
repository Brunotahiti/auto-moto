#!/bin/bash
# Produit les cinq captures App Store (FR et EN) avec le carnet de démonstration fictif.
# Usage : tools/captures.sh ["Nom du simulateur"]   (par défaut : iPhone 18 Pro Max, 1320 × 2868)
cd "$(dirname "$0")/.." || exit 1
export SIMULATEUR="${1:-iPhone 18 Pro Max}"
DOSSIER="docs/app-store/captures-brutes/$(echo "$SIMULATEUR" | tr ' ' '-')"
tools/build.sh | tail -1
xcrun simctl boot "$SIMULATEUR" 2>/dev/null; sleep 5
xcrun simctl ui "$SIMULATEUR" appearance light
xcrun simctl status_bar "$SIMULATEUR" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 --cellularMode active
ECRANS=(garage scan cout inspection-detail apercu)
NOMS=(01-garage 02-scan 03-cout-usage 04-achat-occasion 05-dossier-pdf)
for LANGUE in fr en; do
  [ "$LANGUE" = fr ] && export REGION=fr_FR || export REGION=en_US
  export LANGUE
  mkdir -p "$DOSSIER/$LANGUE"
  for i in 0 1 2 3 4; do
    ATTENTE=8 tools/run.sh "tmp-store" -ecran "${ECRANS[$i]}" > /dev/null
    # PNG sans canal alpha, comme l'exige App Store Connect.
    sips -s format jpeg -s formatOptions 95 build/captures/tmp-store.png --out "$DOSSIER/$LANGUE/${NOMS[$i]}.jpg" > /dev/null
  done
done
xcrun simctl status_bar "$SIMULATEUR" clear
sips -g pixelWidth -g pixelHeight "$DOSSIER/fr/01-garage.jpg" | tail -2
ls "$DOSSIER"/*
