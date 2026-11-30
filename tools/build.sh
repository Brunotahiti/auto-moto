#!/bin/bash
# Compile l'app pour le simulateur et n'affiche que les erreurs et le résultat.
cd "$(dirname "$0")/.." || exit 1
xcodegen generate --quiet || exit 1
xcodebuild -project Garago.xcodeproj -scheme Garago \
  -destination "platform=iOS Simulator,name=${SIMULATEUR:-iPhone 17}" \
  -derivedDataPath build/DerivedData "${@:-build}" 2>&1 \
  | grep -E "error:|error |BUILD|TEST|Executed|failed|warning: unre|passed" \
  | sed -E "s#$(pwd)/##" | sort -u | head -${LIGNES:-60}
