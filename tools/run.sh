#!/bin/bash
# Installe et lance l'app de démonstration sur un simulateur, puis prend une capture.
# Usage : tools/run.sh <nom-capture> [arguments de lancement supplémentaires]
cd "$(dirname "$0")/.." || exit 1
SIM="${SIMULATEUR:-iPhone 17}"
LANGUE="${LANGUE:-fr}"
REGION="${REGION:-fr_FR}"
NOM="$1"; shift
xcrun simctl boot "$SIM" 2>/dev/null
xcrun simctl terminate "$SIM" com.manaprocess.garago 2>/dev/null
xcrun simctl install "$SIM" build/DerivedData/Build/Products/Debug-iphonesimulator/Garago.app || exit 1
xcrun simctl launch "$SIM" com.manaprocess.garago -demo oui -AppleLanguages "($LANGUE)" -AppleLocale "$REGION" "$@" >/dev/null
sleep "${ATTENTE:-4}"
mkdir -p build/captures
xcrun simctl io "$SIM" screenshot "build/captures/$NOM.png" >/dev/null 2>&1 && echo "build/captures/$NOM.png"
