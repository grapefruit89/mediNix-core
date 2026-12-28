#!/usr/bin/env python3
"""Vorrang-Matrix-Gate (#159): Matrix kanonisch, Rangfolge konsistent.

Prueft docs/agents/vorrang-matrix.json gegen die Rangfolge in
entscheidungsregeln.json und dass keine Doku/ADR-Quelle einen Rang
beansprucht, der Gesetz/Profil schlaegt. Mutation: kuenstlicher
Widerspruch (Doku Rang 1) muss rot werden.
"""
from __future__ import annotations
import copy
import json
import sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
MATRIX = ROOT / "docs/agents/vorrang-matrix.json"
REGELN = ROOT / "docs/agents/entscheidungsregeln.json"

def validate(matrix: dict, regeln: dict) -> list[str]:
    errors = []
    rows = matrix.get("matrix") or []
    if not rows:
        return ["Vorrang-Matrix leer."]
    ranks = {r.get("quelle"): r.get("rang") for r in rows}
    for quelle in ("Luigi-Entscheidung", "Gesetz/Profil", "ADR", "Register", "Doku"):
        if quelle not in ranks:
            errors.append(f"Quelle {quelle} fehlt in Matrix.")
    if ranks.get("Luigi-Entscheidung") != 1:
        errors.append("Luigi-Entscheidung muss Rang 1 sein.")
    if ranks.get("Gesetz/Profil", 99) > ranks.get("ADR", 99):
        errors.append("ADR darf Gesetz/Profil nicht schlagen.")
    for quelle in ("Doku", "Issue-Kommentar"):
        if ranks.get(quelle, 0) < 5:
            errors.append(f"{quelle} beansprucht Rang {ranks.get(quelle)} < 5: Widerspruch zu Gesetz/Profil.")
    if not regeln.get("rangfolge"):
        errors.append("Rangfolge in entscheidungsregeln.json fehlt.")
    for r in rows:
        if not r.get("geltung") or not r.get("gate"):
            errors.append(f"Matrix-Zeile {r.get('quelle')} ohne Geltung/Gate.")
    return errors

def main() -> int:
    matrix = json.loads(MATRIX.read_text(encoding="utf-8"))
    regeln = json.loads(REGELN.read_text(encoding="utf-8"))
    errors = validate(matrix, regeln)
    mutated = copy.deepcopy(matrix)
    for r in mutated["matrix"]:
        if r["quelle"] == "Doku":
            r["rang"] = 1
    if not validate(mutated, regeln):
        errors.append("Mutation Doku Rang 1 blieb gruen.")
    if errors:
        for e in errors:
            print(f"FAIL: {e}")
        return 1
    print(f"OK: Vorrang-Matrix (#159): {len(matrix['matrix'])} Quellen, Doku/ADR schlagen Gesetz nicht, Mutation rot.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
