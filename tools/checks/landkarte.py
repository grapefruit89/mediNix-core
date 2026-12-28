#!/usr/bin/env python3
"""Generierte Landkarte, Register-Lebenszyklus, Beweisstufen (#201 P1).

Eine Wahrheit, eine Ableitungsstufe: Diese Sicht liest direkt aus
den SSO-Quellen und nie aus einer generierten Datei.

- ``docs/agents/entscheidungsregeln.json``: Entscheidungsregister
  mit Lebenszyklus ``proposed/accepted/superseded`` samt
  ``superseded_by`` und Mindest-Beweisstufe je Eintrag.
- ``docs/agents/invarianten.json``: Invarianten und Ausnahmen (P0).
- ``tools/gate/registry.json``: Gate-Inventar (Verify-Zaehler).

Daraus wird ``docs/LANDKARTE.md`` generiert, nie von Hand editiert.
Hand-Edit oder geaenderte Eingabe ohne Regenerierung ist rot
(``--check``). Deterministisch: kanonische Sortierung, kein
Zeitstempel, Input-Hash ueber alle Eingaben, Zwei-Lauf bytegleich.

Keine Handzaehler: Jede Zahl auf der Landkarte ist aus einer
SSO-Quelle gezaehlt. Live-Zahlen (offene Issues/PRs) stehen nicht
in der Datei; Meta #97 ist nur Zeiger hierher und auf die
GitHub-Live-Abfrage, kein Pflegeort fuer Zahlen.

Beweisstufen getrennt: ``code != ci != host != betrieb``. Ein
Eintrag oder Issue ist erst erledigt, wenn seine Mindeststufe
erreicht ist; eine niedrigere Stufe schliesst nichts.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

REGISTER = "docs/agents/entscheidungsregeln.json"
INVARIANTEN = "docs/agents/invarianten.json"
GATE_REGISTRY = "tools/gate/registry.json"
OUTPUT = "docs/LANDKARTE.md"
EINGABEN = (REGISTER, INVARIANTEN, GATE_REGISTRY)
STATUS = ("proposed", "accepted", "superseded")
STUFEN = ("code", "ci", "host", "betrieb")
STUFEN_TEXT = {
    "code": "im Repo gebaut, lokal geprueft",
    "ci": "in CI auf dem gemergten Stand gruen",
    "host": "auf dem Ziel-Host deployt und dort gemessen",
    "betrieb": "im laufenden Betrieb ueber Zeit bewiesen",
}
PFLICHT = ("id", "datum", "entscheidung", "grundlage", "quellen",
           "status", "beweisstufe")


class Fehler(Exception):
    pass


def lade(root: Path, rel: str) -> dict:
    pfad = root / rel
    if not pfad.is_file():
        raise Fehler(f"Eingabe fehlt: {rel}")
    try:
        return json.loads(pfad.read_text(encoding="utf-8"))
    except json.JSONDecodeError as fehler:
        raise Fehler(f"{rel}: kein gueltiges JSON: {fehler}") from fehler


def pruefe_register(daten: dict) -> list[dict]:
    """Lebenszyklus: Status, superseded_by-Kette, Beweisstufe."""
    eintraege = daten.get("register", [])
    if not eintraege:
        raise Fehler("Register leer")
    ids = [e.get("id") for e in eintraege]
    if len(ids) != len(set(ids)):
        raise Fehler("doppelte Register-ID")
    for eintrag in eintraege:
        for feld in PFLICHT:
            if not eintrag.get(feld):
                raise Fehler(f"{eintrag.get('id')}: Feld fehlt: {feld}")
        if not re.fullmatch(r"D\d+", eintrag["id"]):
            raise Fehler(f"{eintrag['id']}: ID muss D<Zahl> sein")
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", eintrag["datum"]):
            raise Fehler(f"{eintrag['id']}: datum muss YYYY-MM-DD sein")
        if eintrag["status"] not in STATUS:
            raise Fehler(f"{eintrag['id']}: Status ungueltig: "
                         f"{eintrag['status']}")
        if eintrag["beweisstufe"] not in STUFEN:
            raise Fehler(f"{eintrag['id']}: Beweisstufe ungueltig: "
                         f"{eintrag['beweisstufe']}")
        if "superseded_by" not in eintrag:
            raise Fehler(f"{eintrag['id']}: superseded_by fehlt "
                         "(explizit null oder D<Zahl>)")
        ziel = eintrag["superseded_by"]
        if eintrag["status"] == "superseded":
            if ziel not in ids:
                raise Fehler(f"{eintrag['id']}: superseded ohne "
                             f"existierendes superseded_by: {ziel!r}")
            if ziel == eintrag["id"]:
                raise Fehler(f"{eintrag['id']}: superseded_by zeigt "
                             "auf sich selbst")
        elif ziel is not None:
            raise Fehler(f"{eintrag['id']}: {eintrag['status']} darf "
                         f"kein superseded_by haben: {ziel!r}")
    # Kette darf nicht im Kreis laufen (A ersetzt B ersetzt A).
    nachfolger = {e["id"]: e["superseded_by"] for e in eintraege
                  if e["status"] == "superseded"}
    for start in nachfolger:
        gesehen, aktuell = set(), start
        while aktuell in nachfolger:
            if aktuell in gesehen:
                raise Fehler(f"superseded-Kette im Kreis ab {start}")
            gesehen.add(aktuell)
            aktuell = nachfolger[aktuell]
    return sorted(eintraege, key=lambda e: int(e["id"][1:]))


def zaehle(werte: list[str], reihenfolge: tuple[str, ...]) -> str:
    return ", ".join(f"{name}={werte.count(name)}"
                     for name in reihenfolge)


def rendere(root: Path) -> str:
    register = lade(root, REGISTER)
    invarianten = lade(root, INVARIANTEN)
    gates = lade(root, GATE_REGISTRY)
    eintraege = pruefe_register(register)
    inv = invarianten.get("invarianten", [])
    ausnahmen = invarianten.get("ausnahmen", [])
    for eintrag in inv:
        if eintrag.get("beweisstufe") not in STUFEN:
            raise Fehler(f"{eintrag.get('id')}: Beweisstufe "
                         "ungueltig (Invarianten-Register)")
    inventar = gates.get("inventory", {}).get("verify", {})
    try:
        fast = len(inventar["fast"])
        eval_zahl = fast + len(inventar["eval"])
        full = len(inventar["full"])
    except (KeyError, TypeError) as fehler:
        raise Fehler("Gate-Registry ohne inventory.verify") from fehler
    digest = hashlib.sha256()
    for rel in EINGABEN:
        digest.update(rel.encode())
        digest.update((root / rel).read_bytes())
    status_zaehler = zaehle([e["status"] for e in eintraege], STATUS)
    stufen_register = zaehle([e["beweisstufe"] for e in eintraege],
                             STUFEN)
    stufen_inv = zaehle([e["beweisstufe"] for e in inv], STUFEN)
    zeilen = [
        "---",
        "title: Landkarte",
        "status: active",
        "---",
        "",
        "# Landkarte",
        "",
        "Generiert aus `docs/agents/entscheidungsregeln.json`,",
        "`docs/agents/invarianten.json` und",
        "`tools/gate/registry.json`, nie von Hand editieren.",
        f"Input-Hash: `{digest.hexdigest()[:16]}`. Gate:",
        "`tools/checks/landkarte.py --check` (#201 P1).",
        "",
        "Jede Zahl hier ist aus ihrer SSO-Quelle gezaehlt,",
        "keine ist von Hand gepflegt. Live-Zahlen (offene",
        "Issues/PRs/Branches) stehen bewusst nicht in dieser",
        "Datei: Sie kommen aus der GitHub-Live-Abfrage.",
        "Meta #97 ist Zeiger hierher, kein Zahlen-Pflegeort.",
        "Fortschritt wird netto berichtet (gemergt/geschlossen",
        "gegen neu eroeffnet, blockierter Anteil benannt),",
        "nicht als Rohzahl.",
        "",
        "## Ebenen: SSO zu Sicht, eine Stufe",
        "",
        "| Ebene | SSO-Eigentuemer | Abgeleitete Sicht |",
        "|---|---|---|",
        "| Verfassung/Gesetz | `docs/gesetz/`, `AGENTS.md` | `docs/VERFASSUNG.md` |",
        "| Manifest | `medinix.manifest.*` | Route-Cards, Registry-Sicht |",
        "| Entscheidungen | `docs/agents/entscheidungsregeln.json` | Register unten |",
        "| Invarianten | `docs/agents/invarianten.json` | `docs/VERFASSUNG.md` |",
        "| Gates | `tools/gate/registry.json` | `docs/gate-inventory.md` |",
        "| Issues/Meta | GitHub-Live-Stand | Meta #97 als Zeiger |",
        "",
        "## Entscheidungsregister: Lebenszyklus",
        "",
        f"Stand gezaehlt: {len(eintraege)} Eintraege "
        f"({status_zaehler}); Mindest-Beweisstufen: "
        f"{stufen_register}.",
        "",
        "| ID | Status | Ersetzt durch | Beweis | Quellen |",
        "|---|---|---|---|---|",
    ]
    for eintrag in eintraege:
        zeilen.append(
            f"| {eintrag['id']} | {eintrag['status']} | "
            f"{eintrag['superseded_by'] or '-'} | "
            f"{eintrag['beweisstufe']} | "
            f"{', '.join(eintrag['quellen'])} |"
        )
    zeilen += [
        "",
        "Lebenszyklus-Regeln, vom Gate erzwungen:",
        "",
        "- `proposed`: vorgeschlagen, noch nicht entschieden;",
        "  schwebt nicht in PRs, steht hier im Register.",
        "- `accepted`: entschieden und tragend.",
        "- `superseded`: ersetzt; `superseded_by` muss auf",
        "  einen existierenden Eintrag zeigen, nie auf sich",
        "  selbst, Kette nie im Kreis.",
        "- `proposed`/`accepted` haben `superseded_by: null`.",
        "- Entscheidungstext und Grundlage stehen nur im",
        "  Register (SSO), hier steht nur die Sicht.",
        "",
        "## Invarianten und Gates, gezaehlt",
        "",
        f"- Invarianten: {len(inv)} ({stufen_inv}); "
        f"Ausnahmen mit Ablauf: {len(ausnahmen)}.",
        f"- Verify-Jobs aus der Gate-Registry: fast={fast}, "
        f"eval={eval_zahl}, full={full}.",
        "- Details: `docs/VERFASSUNG.md` (Invarianten),",
        "  `docs/gate-inventory.md` (Gates).",
        "",
        "## Beweisstufen",
        "",
        "| Stufe | Bedeutung |",
        "|---|---|",
    ]
    for stufe in STUFEN:
        zeilen.append(f"| {stufe} | {STUFEN_TEXT[stufe]} |")
    zeilen += [
        "",
        "- `code != ci != host != betrieb`: Eine niedrigere",
        "  Stufe beweist die hoehere nie.",
        "- Geschlossen wird nur, wenn die Mindest-Beweisstufe",
        "  des Issues/Eintrags erreicht und im Abschluss-",
        "  kommentar mit Zahl/Link belegt ist.",
        "- Jeder Bericht nennt seine Stufe (`Beweis: ci`),",
        "  damit ein Code-Stand nie als Host-Beweis liest.",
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
        print(f"FAIL landkarte: {fehler}", file=sys.stderr)
        return 1
    ziel = root / OUTPUT
    if args.write:
        ziel.parent.mkdir(parents=True, exist_ok=True)
        ziel.write_text(text, encoding="utf-8")
        print(f"OK landkarte: {OUTPUT} geschrieben")
        return 0
    if args.check:
        if not ziel.is_file() or ziel.read_text(
                encoding="utf-8") != text:
            print("FAIL landkarte: Drift, regenerieren mit --write",
                  file=sys.stderr)
            return 1
        print("OK landkarte: kein Drift, Register-Lebenszyklus "
              "und Beweisstufen gueltig")
        return 0
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
