#!/usr/bin/env python3
"""Applique les traductions aux catalogues de chaînes.

Les clés sont les textes français du code. `tools/traductions/<langue>.json` associe chaque
clé à sa traduction (anglais, espagnol, italien, allemand). Avec `--manquantes`, affiche les
clés sans traduction, par langue.
Le script échoue (code 1) s'il reste des clés non traduites.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOGS = [
    ROOT / "Garago/Resources/Localizable.xcstrings",
    ROOT / "GaragoWidgets/Localizable.xcstrings",
]
LANGUAGES = ["en", "es", "it", "de"]
translations = {
    language: json.loads((ROOT / f"tools/traductions/{language}.json").read_text(encoding="utf-8"))
    for language in LANGUAGES
}
# Pluriels : formes « one » et « other » dans chaque langue, pour les clés à un seul nombre.
plurals = json.loads((ROOT / "tools/traductions/pluriels.json").read_text(encoding="utf-8"))


def plural(forms):
    return {"variations": {"plural": {name: {"stringUnit": {"state": "translated", "value": text}} for name, text in forms.items()}}}

missing = {language: set() for language in LANGUAGES}
stale = set().union(*translations.values())
for path in CATALOGS:
    catalog = json.loads(path.read_text(encoding="utf-8"))
    for key, entry in catalog["strings"].items():
        if not key.strip() or entry.get("shouldTranslate") is False:
            continue
        stale.discard(key)
        if key in plurals:
            entry["localizations"] = {language: plural(forms) for language, forms in plurals[key].items()}
        for language in LANGUAGES:
            if key not in translations[language] or (key in plurals and language not in plurals[key]):
                missing[language].add(key)
            elif key not in plurals:
                entry.setdefault("localizations", {})[language] = {"stringUnit": {"state": "translated", "value": translations[language][key]}}
        entry.pop("extractionState", None) if entry.get("extractionState") == "stale" else None
    # Les clés qui ne figurent plus dans le code sont retirées.
    catalog["strings"] = {k: v for k, v in catalog["strings"].items() if v.get("extractionState") != "stale"}
    path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")

if "--manquantes" in sys.argv:
    print(json.dumps({language: sorted(keys) for language, keys in missing.items() if keys}, ensure_ascii=False, indent=1))
for language in LANGUAGES:
    print(f"{language} : {len(missing[language])} clé(s) sans traduction.", file=sys.stderr)
print(f"{len(stale)} traduction(s) inutilisée(s).", file=sys.stderr)
sys.exit(1 if any(missing.values()) else 0)
