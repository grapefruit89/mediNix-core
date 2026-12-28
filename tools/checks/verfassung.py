#!/usr/bin/env python3
"""Verfassungsseite und Invarianten-Gate (#201 P0).

Eine Wahrheit, eine Ableitungsstufe: ``docs/agents/invarianten.json``
ist das maschinenlesbare Invarianten-Register (SSO). Daraus wird
``docs/VERFASSUNG.md`` generiert, nie von Hand editiert. Hand-Edit
oder geaenderte Eingabe ohne Regenerierung ist rot (``--check``).

Deterministisch: kanonische Sortierung, kein Zeitstempel,
Input-Hash ueber die Eingabedatei. Jede Invariante braucht
Eigentuemer, Quelle, Gate, Beweisstufe, Messgroesse, Schwelle und
Mutation; jede Ausnahme Ablaufdatum und Scharfschalt-Kriterium.
Fehlt eines davon, ist das Gate rot.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

REGISTER = "docs/agents/invarianten.json"
OUTPUT = "docs/VERFASSUNG.md"
PFLICHT = ("id", "titel", "eigentuemer", "quelle", "gate",
           "beweisstufe", "messgroesse", "schwelle", "mutation")
STUFEN = ("code", "ci", "host", "betrieb")


class Fehler(Exception):
    pass


def lade(root: Path) -> dict:
    pfad = root / REGISTER
    if not pfad.is_file():
        raise Fehler(f"Eingabe fehlt: {REGISTER}")
    return json.loads(pfad.read_text(encoding="utf-8"))


def pruefe(daten: dict) -> None:
    if daten.get("schema") != "medinix-invarianten/v1":
        raise Fehler("schema muss medinix-invarianten/v1 sein")
    inv = daten.get("invarianten", [])
    if not inv:
        raise Fehler("keine Invarianten")
    ids = [i.get("id") for i in inv]
    if len(ids) != len(set(ids)):
        raise Fehler("doppelte Invarianten-ID")
    for eintrag in inv:
        for feld in PFLICHT:
            if not eintrag.get(feld):
                raise Fehler(f"{eintrag.get('id')}: Feld fehlt: {feld}")
        if eintrag["beweisstufe"] not in STUFEN:
            raise Fehler(f"{eintrag['id']}: Beweisstufe ungueltig")
    for ausnahme in daten.get("ausnahmen", []):
        for feld in ("id", "titel", "expires", "kriterium"):
            if not ausnahme.get(feld):
                raise Fehler(f"Ausnahme {ausnahme.get('id')}: {feld} fehlt")


def rendere(root: Path) -> str:
    daten = lade(root)
    pruefe(daten)
    roh = (root / REGISTER).read_bytes()
    digest = hashlib.sha256(roh).hexdigest()[:16]
    zeilen = [
        "---",
        "title: Verfassung",
        "status: active",
        "---",
        "",
        "# Verfassung",
        "",
        "Generiert aus `docs/agents/invarianten.json`, nie von Hand",
        f"editieren. Input-Hash: `{digest}`. Gate: "
        "`tools/checks/verfassung.py --check` (#201).",
        "",
        "mediNix ist eine deklarative Appliance: jede Tatsache hat",
        "genau einen Eigentuemer in der SSO, alles andere ist",
        "abgeleitete Sicht direkt daraus, maximal eine Stufe.",
        "",
        "## Invarianten",
        "",
        "| ID | Invariante | Eigentuemer | Gate | Beweis | Messgroesse | Schwelle |",
        "|---|---|---|---|---|---|---|",
    ]
    for eintrag in sorted(daten["invarianten"], key=lambda x: int(x["id"][1:])):
        zeilen.append(
            f"| {eintrag['id']} | {eintrag['titel']} | "
            f"{eintrag['eigentuemer']} | {eintrag['gate']} | "
            f"{eintrag['beweisstufe']} | {eintrag['messgroesse']} | "
            f"{eintrag['schwelle']} |"
        )
    zeilen += ["", "## Ausnahmen mit Verfall", "",
               "| ID | Ausnahme | Ablauf | Scharfschalt-Kriterium |",
               "|---|---|---|---|"]
    for ausnahme in sorted(daten.get("ausnahmen", []), key=lambda x: x["id"]):
        zeilen.append(
            f"| {ausnahme['id']} | {ausnahme['titel']} | "
            f"{ausnahme['expires']} | {ausnahme['kriterium']} |"
        )
    zeilen += [
        "",
        "## Regeln",
        "",
        "- Eine Stufe: SSO zu Sicht, nie Sicht aus Sicht.",
        "- Jede Schicht beweist Wert oder wird Loeschkandidat.",
        "- Messbar und deterministisch: Zahl, Gate, Beweisstufe,",
        "  Input-Hash, Zwei-Lauf bytegleich.",
        "- Beweisstufen getrennt: code, ci, host, betrieb.",
        "- Security-Baseline: Verschlechterung sofort rot,",
        "  Verbesserung hebt die Baseline, Senken ist selbst rot.",
        "",
    ]
    return "\n".join(zeilen)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--root", default=".")
    args = parser.parse_args(argv)
    root = Path(args.root)
    try:
        text = rendere(root)
    except Fehler as fehler:
        print(f"FAIL verfassung: {fehler}", file=sys.stderr)
        return 1
    ziel = root / OUTPUT
    if args.write:
        ziel.parent.mkdir(parents=True, exist_ok=True)
        ziel.write_text(text, encoding="utf-8")
        print(f"OK verfassung: {OUTPUT} geschrieben")
        return 0
    if args.check:
        if not ziel.is_file() or ziel.read_text(encoding="utf-8") != text:
            print("FAIL verfassung: Drift, regenerieren mit --write",
                  file=sys.stderr)
            return 1
        print("OK verfassung: kein Drift")
        return 0
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
