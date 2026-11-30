#!/bin/bash
# Met à jour les catalogues de chaînes à partir du code compilé, puis applique les traductions (en, es, it, de).
#   1. compile l'app (les chaînes sont extraites par le compilateur) ;
#   2. synchronise Localizable.xcstrings (app et widget) ;
#   3. applique tools/traductions/<langue>.json et liste ce qui manque.
cd "$(dirname "$0")/.." || exit 1
tools/build.sh > /dev/null
BASE=build/DerivedData/Build/Intermediates.noindex/Garago.build/Debug-iphonesimulator
APP=$(find "$BASE/Garago.build" -name "*.stringsdata" | sed 's/^/--stringsdata /' | tr '\n' ' ')
WID=$(find "$BASE/GaragoWidgets.build" -name "*.stringsdata" | sed 's/^/--stringsdata /' | tr '\n' ' ')
xcrun xcstringstool sync Garago/Resources/Localizable.xcstrings $APP || exit 1
xcrun xcstringstool sync GaragoWidgets/Localizable.xcstrings $WID || exit 1
python3 tools/traduire.py "$@"
