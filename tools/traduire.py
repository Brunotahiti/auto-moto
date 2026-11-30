#!/usr/bin/env python3
"""Applique les traductions anglaises aux catalogues de chaînes.

Les clés sont les textes français du code. `tools/traductions/en.json` associe chaque
clé à sa traduction anglaise. Avec `--manquantes`, affiche les clés sans traduction.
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
translations = json.loads((ROOT / "tools/traductions/en.json").read_text(encoding="utf-8"))
# Pluriels : formes « one » et « other » en français et en anglais, pour les clés à un seul nombre.
plurals = json.loads((ROOT / "tools/traductions/pluriels.json").read_text(encoding="utf-8"))


def plural(forms):
    return {"variations": {"plural": {name: {"stringUnit": {"state": "translated", "value": text}} for name, text in forms.items()}}}

missing = []
stale = set(translations)
for path in CATALOGS:
    catalog = json.loads(path.read_text(encoding="utf-8"))
    for key, entry in catalog["strings"].items():
        if not key.strip() or entry.get("shouldTranslate") is False:
            continue
        stale.discard(key)
        if key not in translations:
            missing.append(key)
            continue
        if key in plurals:
            entry["localizations"] = {language: plural(forms) for language, forms in plurals[key].items()}
        else:
            entry.setdefault("localizations", {})["en"] = {"stringUnit": {"state": "translated", "value": translations[key]}}
        entry.pop("extractionState", None) if entry.get("extractionState") == "stale" else None
    # Les clés qui ne figurent plus dans le code sont retirées.
    catalog["strings"] = {k: v for k, v in catalog["strings"].items() if v.get("extractionState") != "stale"}
    path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")

if "--manquantes" in sys.argv:
    print(json.dumps({key: "" for key in sorted(set(missing))}, ensure_ascii=False, indent=1))
print(f"{len(set(missing))} clé(s) sans traduction anglaise, {len(stale)} traduction(s) inutilisée(s).", file=sys.stderr)
sys.exit(1 if missing else 0)
