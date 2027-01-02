#!/usr/bin/env python3
"""CVE-Abgleich-Gate (#160): Stand-Frische und Ausnahme-Disziplin.

Ergaenzt tools/checks/cve_policy.py, doppelt es nicht: cve_policy
prueft Programm-Praesenz, WAN-Klasse und CVSS-Schwelle. Hier steht
der Rest aus #160, den cve_policy nicht prueft und PR #259
(Register v2, lastMeasured-Staleness) nicht abdeckt:

  * Der Abgleich-Stand (cve_politik.stand gegen NVD/OSV/GHSA/
    NixOS-Security-Tracker) veraltet nie still gruen: aelter als
    MAX_STAND_AGE_DAYS oder in der Zukunft = rot. Neuer Abgleich =
    stand ehrlich hochsetzen, nie Datum erfinden.
  * Ausnahmen sind befristet und eng: bekanntes Programm, Begruendung,
    Ablauf nicht abgelaufen und hoechstens MAX_AUSNAHME_TAGE voraus,
    keine Duplikate. Eine Ausnahme mit `id` gilt genau fuer diese
    Schwachstelle (siehe cve_audit_gate.py, #60); ohne `id` ist sie
    eine Policy-Ausnahme und whitelistet keinen Scanner-Fund.
  * cve_policy-Status ist ein Enum, kein Freitext; WAN-Programme
    duerfen keinen schwaecheren Status als die Mindestversion-Ratsche
    tragen (kein stiller Fall unter ein CVE-Minimum).

Liest Register v1 (main) und v2 (PR #259: ratchet.cve_politik,
ratchet.cve_policy, declared.wan), damit die Merge-Reihenfolge egal
ist. Nach Merge von #259 kann dieses Gate in cve_policy.py aufgehen;
bis dahin ist es der kollisionsfreie Teilschnitt. Keine CVE-IDs,
Scores oder Mindestversionen werden hier erfunden: Der Gate prueft
nur Form, Frische und Disziplin der kuratierten Register-Daten.
"""
from __future__ import annotations

import argparse
import datetime
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTER = ROOT / "5-medinix-core/50-foundation/programm-register.json"

MAX_STAND_AGE_DAYS = 45
MAX_AUSNAHME_TAGE = 90
MIN_BEGRUENDUNG = 20
PFLICHT_QUELLEN = frozenset({"NVD", "OSV", "GHSA", "NixOS-Security-Tracker"})
STATUS_ENUM = frozenset({"mindestversion-ratsche"})
WAN_STATUS = "mindestversion-ratsche"
ID_MUSTER = re.compile(r"^(CVE-\d{4}-\d{4,}|GHSA-[0-9a-z]{4}-[0-9a-z]{4}-[0-9a-z]{4})$")


def normalize_register(register: dict) -> dict:
    """Register v1/v2 auf eine Policy-Sicht normalisieren (nur Lesen)."""
    politik = register.get("cve_politik") or (register.get("ratchet") or {}).get("cve_politik") or {}
    dienste = []
    for name, eintrag in sorted((register.get("programs") or {}).items()):
        eintrag = eintrag or {}
        ratchet = eintrag.get("ratchet") or {}
        declared = eintrag.get("declared") or {}
        wan = eintrag.get("wan")
        if not isinstance(wan, bool):
            wan = declared.get("wan")
        dienste.append({
            "name": name,
            "status": eintrag.get("cve_policy") or ratchet.get("cve_policy"),
            "wan": wan,
        })
    return {
        "dienste": dienste,
        "stand": politik.get("stand"),
        "quellen": politik.get("quellen") or [],
        "ausnahmen": politik.get("ausnahmen") or [],
    }


def _parse_date(value: object) -> datetime.date | None:
    if not isinstance(value, str):
        return None
    try:
        return datetime.date.fromisoformat(value)
    except ValueError:
        return None


def validate(policy: dict, today: datetime.date) -> list[str]:
    errors: list[str] = []
    dienste = policy.get("dienste") or []
    namen = {d.get("name") for d in dienste}

    stand = _parse_date(policy.get("stand"))
    if stand is None:
        errors.append(f"Abgleich-Stand fehlt oder ist kein ISO-Datum: {policy.get('stand')!r}")
    elif stand > today:
        errors.append(f"Abgleich-Stand {stand} liegt in der Zukunft (Datum nicht erfinden).")
    elif (today - stand).days > MAX_STAND_AGE_DAYS:
        errors.append(
            f"Abgleich-Stand {stand} ist {(today - stand).days} Tage alt "
            f"(max. {MAX_STAND_AGE_DAYS}): CVE-Abgleich erneuern, nicht still gruen."
        )

    quellen = set(policy.get("quellen") or [])
    fehlend = sorted(PFLICHT_QUELLEN - quellen)
    if fehlend:
        errors.append(f"Abgleich-Quellen unvollstaendig, fehlt: {', '.join(fehlend)}")

    for d in dienste:
        if d.get("status") not in STATUS_ENUM:
            errors.append(f"Dienst {d.get('name')}: cve_policy-Status {d.get('status')!r} nicht im Enum {sorted(STATUS_ENUM)}.")
        elif d.get("wan") is True and d.get("status") != WAN_STATUS:
            errors.append(f"WAN-Dienst {d.get('name')} ohne Mindestversion-Ratsche (stiller Fall unter CVE-Minimum).")

    gesehen: set[tuple[object, object]] = set()
    for a in policy.get("ausnahmen") or []:
        name = a.get("name")
        if name not in namen:
            errors.append(f"Ausnahme fuer unbekanntes Programm: {name!r}")
        if len(str(a.get("begruendung") or "")) < MIN_BEGRUENDUNG:
            errors.append(f"Ausnahme {name}: Begruendung fehlt oder kuerzer als {MIN_BEGRUENDUNG} Zeichen.")
        if a.get("id") is not None and not ID_MUSTER.match(str(a["id"])):
            errors.append(f"Ausnahme {name}: id {a['id']!r} ist keine CVE-/GHSA-ID.")
        schluessel = (name, a.get("id"))
        if schluessel in gesehen:
            errors.append(f"Ausnahme doppelt: {name} / {a.get('id')}")
        gesehen.add(schluessel)
        ablauf = _parse_date(a.get("ablauf"))
        if ablauf is None:
            errors.append(f"Ausnahme {name}: Ablauf fehlt oder ist kein ISO-Datum: {a.get('ablauf')!r}")
        elif ablauf < today:
            errors.append(f"Ausnahme {name} abgelaufen ({ablauf}).")
        elif (ablauf - today).days > MAX_AUSNAHME_TAGE:
            errors.append(
                f"Ausnahme {name}: Ablauf {ablauf} mehr als {MAX_AUSNAHME_TAGE} Tage voraus "
                "(keine Dauer-Ausnahme, befristet erneuern)."
            )
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="CVE-Abgleich-Gate (#160)")
    parser.add_argument("--register", default=str(REGISTER))
    parser.add_argument("--today", default=None, help="ISO-Datum, nur fuer Tests/Reproduktion")
    args = parser.parse_args(argv)
    today = _parse_date(args.today) if args.today else datetime.date.today()
    if today is None:
        print(f"FAIL CVE-Abgleich (#160): --today {args.today!r} ist kein ISO-Datum.")
        return 2
    try:
        register = json.loads(Path(args.register).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"FAIL CVE-Abgleich (#160): Register nicht lesbar: {exc}")
        return 2
    policy = normalize_register(register)
    errors = validate(policy, today)
    if errors:
        for error in errors:
            print(f"FAIL CVE-Abgleich (#160): {error}")
        return 1
    wan = sum(1 for d in policy["dienste"] if d.get("wan") is True)
    alter = (today - _parse_date(policy["stand"])).days
    print(
        f"OK CVE-Abgleich (#160): Stand {policy['stand']} ({alter} Tage alt, max. {MAX_STAND_AGE_DAYS}), "
        f"{len(policy['dienste'])} Programme, {wan} WAN mit Mindestversion-Ratsche, "
        f"{len(policy['ausnahmen'])} Ausnahmen befristet."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
