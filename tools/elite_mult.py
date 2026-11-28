#!/usr/bin/env python3
"""Recomputes elite units' hp, damage and armour from their base units.

Usage: tools/elite_mult.py '{"light":[1.165,1.12], "orcs":[1.4,1.4], ...}'   (race -> [hp_mult, damage_mult])
Races left out keep their elites as they are. Armour = base + 1. Other elite values (abilities, costs) are not
touched. Current multipliers: docs/units.md ("Ulepszone jednostki"). Run from the repo root.
"""
import json
import sys

PATH = "data/units.json"
units = json.load(open(PATH, encoding="utf-8"))
mults = json.loads(sys.argv[1])
for key, d in units.items():
    if key.startswith("_") or not d.get("elite"):
        continue
    base = units[d["upgrade_of"]]
    if base["race"] not in mults:
        continue
    hp_mult, dmg_mult = mults[base["race"]]
    d["hp"] = int(round(base["hp"] * hp_mult))
    if base["damage"] > 0:
        d["damage"] = int(round(base["damage"] * dmg_mult))
    d["armor"] = base.get("armor", 0) + 1
with open(PATH, "w", encoding="utf-8") as f:
    json.dump(units, f, indent=1, ensure_ascii=False)
    f.write("\n")
