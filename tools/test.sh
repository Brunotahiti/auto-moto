#!/bin/bash
# Lance les tests de l'app sur simulateur, avec un délai maximum par test.
# Usage : tools/test.sh [NomDeClasse[/nomDuTest]]
cd "$(dirname "$0")/.." || exit 1
xcodegen generate --quiet || exit 1
SEUL=()
# Sans argument : tests unitaires de l'app. « interface » : parcours principal dans l'interface. Sinon : une classe.
if [ "$1" = "interface" ]; then SEUL=(-only-testing:GaragoUITests)
elif [ -n "$1" ]; then SEUL=(-only-testing:"GaragoTests/$1")
else SEUL=(-only-testing:GaragoTests); fi
mkdir -p build
xcodebuild -project Garago.xcodeproj -scheme Garago \
  -destination "platform=iOS Simulator,name=${SIMULATEUR:-iPhone 17}" \
  -derivedDataPath build/DerivedData -test-timeouts-enabled YES \
  -default-test-execution-time-allowance 120 -maximum-test-execution-time-allowance 240 \
  "${SEUL[@]}" test > build/test.log 2>&1
grep -E "error:|Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)|BUILD FAILED|exceeded|Restarting after" build/test.log \
  | grep -v "^Test Suite" | sed -E "s#$(pwd)/##" | cut -c1-500 | sort -u | head -${LIGNES:-40}
echo "Réussis : $(grep -c "' passed" build/test.log) · Échoués : $(grep -c "' failed" build/test.log)"
