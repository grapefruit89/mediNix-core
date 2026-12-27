#!/usr/bin/env python3
"""tools/checks/wan_policy.py — WAN-Ausnahmen-Policy (Issue #121/#125).

Liest ``5-medinix-core/51-access/wan-policy.json`` und erzwingt:

* ``edgeExceptions`` enthaelt genau die zentral benannten Edge-/IdP-Ausnahmen
  Caddy (511) und Pocket ID (512), jeweils mit Begruendung.
* ``gateExceptions`` (zeitlich befristete Ausnahmen der Homepage-/Pocket-ID-
  Gruppen-Invariante) enthalten je Dienst eine nicht-leere Begruendung und ein
  gueltiges Ablaufdatum ``YYYY-MM-DD``; abgelaufene Eintraege machen das Gate rot.

Die Nix-Seite (``lib/ingress-access.nix`` / 519) prueft dieselbe Datei auf
Struktur und Manifest-Regeln; die Datumspruefung gegen "heute" kann nur hier
erfolgen (pure Nix-Evaluation hat keine Uhr).
"""

from __future__ import annotations

import copy
import datetime as dt
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_POLICY = ROOT / "5-medinix-core" / "51-access" / "wan-policy.json"
EXPECTED_EDGE = {("caddy", 511), ("pocket-id", 512)}
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def load_policy(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def validate_policy(data: object, today: dt.date) -> list[str]:
    """Gibt eine Liste von Fehlern zurueck (leer = gruen)."""
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["Policy muss ein JSON-Objekt sein."]
    if data.get("schemaVersion") != 1:
        errors.append("schemaVersion muss 1 sein.")
    edge = data.get("edgeExceptions")
    if not isinstance(edge, list):
        errors.append("edgeExceptions muss eine Liste sein.")
        edge = []
    seen_edge: set[tuple[str, int]] = set()
    for idx, entry in enumerate(edge):
        if not isinstance(entry, dict):
            errors.append(f"edgeExceptions[{idx}] muss ein Objekt sein.")
            continue
        service = entry.get("service")
        num = entry.get("num")
        reason = entry.get("reason")
        if not isinstance(service, str) or not service:
            errors.append(f"edgeExceptions[{idx}].service fehlt.")
        if not isinstance(num, int):
            errors.append(f"edgeExceptions[{idx}].num muss eine Zahl sein.")
        if not isinstance(reason, str) or not reason.strip():
            errors.append(f"edgeExceptions[{idx}].reason fehlt.")
        if isinstance(service, str) and isinstance(num, int):
            seen_edge.add((service, num))
    if seen_edge != EXPECTED_EDGE:
        errors.append(
            "edgeExceptions muessen genau Caddy (caddy/511) und Pocket ID "
            f"(pocket-id/512) enthalten; gefunden: {sorted(seen_edge)}."
        )

    gates = data.get("gateExceptions")
    if not isinstance(gates, list):
        errors.append("gateExceptions muss eine Liste sein.")
        gates = []
    seen_services: set[str] = set()
    for idx, entry in enumerate(gates):
        if not isinstance(entry, dict):
            errors.append(f"gateExceptions[{idx}] muss ein Objekt sein.")
            continue
        service = entry.get("service")
        reason = entry.get("reason")
        expires = entry.get("expires")
        if not isinstance(service, str) or not service.strip():
            errors.append(f"gateExceptions[{idx}].service fehlt.")
        elif service in seen_services:
            errors.append(f"gateExceptions[{idx}].service '{service}' doppelt.")
        else:
            seen_services.add(service)
        if not isinstance(reason, str) or not reason.strip():
            errors.append(f"gateExceptions[{idx}].reason fehlt (Begruendung Pflicht).")
        if not isinstance(expires, str) or not DATE_RE.match(expires):
            errors.append(
                f"gateExceptions[{idx}].expires fehlt oder ist nicht YYYY-MM-DD."
            )
            continue
        try:
            expiry = dt.date.fromisoformat(expires)
        except ValueError:
            errors.append(f"gateExceptions[{idx}].expires ist kein gueltiges Datum.")
            continue
        if expiry < today:
            errors.append(
                f"gateExceptions[{idx}] ({service}) ist abgelaufen am {expires}."
            )
    return errors


def validate_file(path: Path, today: dt.date | None = None) -> list[str]:
    today = today or dt.date.today()
    try:
        data = load_policy(path)
    except (OSError, ValueError) as exc:
        return [f"Policy nicht lesbar: {exc}"]
    return validate_policy(data, today)


def self_test() -> list[str]:
    """"Mutationen: jede muss rot werden, Bestand gruen bleiben."""
    failures: list[str] = []
    today = dt.date(2026, 12, 27)
    base = load_policy(DEFAULT_POLICY)
    if validate_policy(base, today):
        failures.append("Baseline-Policy ist nicht gruen.")

    def expect_fail(name: str, mutate) -> None:
        data = copy.deepcopy(base)
        mutate(data)
        if not validate_policy(data, today):
            failures.append(f"Mutation '{name}' wurde nicht rot.")

    expect_fail("abgelaufene Ausnahme", lambda d: d["gateExceptions"].append({
        "service": "jellyfin",
        "reason": "test",
        "expires": "2026-12-26",
    }))
    expect_fail("Ausnahme ohne Begruendung", lambda d: d["gateExceptions"].append({
        "service": "jellyfin",
        "reason": "  ",
        "expires": "2099-01-01",
    }))
    expect_fail("Ausnahme ohne Ablaufdatum", lambda d: d["gateExceptions"].append({
        "service": "jellyfin",
        "reason": "test",
    }))
    expect_fail("unbekannte Edge-Ausnahme", lambda d: d["edgeExceptions"].append({
        "service": "sonarr",
        "num": 533,
        "reason": "test",
    }))
    expect_fail("Edge-Ausnahme ohne Begruendung", lambda d: d["edgeExceptions"][0].__setitem__("reason", ""))

    # Positiv: gueltige, nicht abgelaufene Ausnahme darf gruen sein.
    valid = copy.deepcopy(base)
    valid["gateExceptions"].append({
        "service": "jellyfin",
        "reason": "temporaerer Umbau",
        "expires": "2026-12-27",
    })
    if validate_policy(valid, today):
        failures.append("Gueltige befristete Ausnahme wurde faelschlich rot.")
    return failures


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        failures = self_test()
        if failures:
            for failure in failures:
                print(f"FAIL: {failure}")
            return 1
        print("OK: WAN-Policy-Selbsttest (5 Mutationen rot, gueltige Ausnahme gruen)")
    today = None
    override = os.environ.get("WAN_POLICY_TODAY")
    if override:
        try:
            today = dt.date.fromisoformat(override)
        except ValueError:
            print(f"FAIL: WAN_POLICY_TODAY ungueltig: {override}")
            return 1
    errors = validate_file(DEFAULT_POLICY, today)
    if errors:
        for error in errors:
            print(f"FAIL: {error}")
        return 1
    print("OK: WAN-Policy gueltig (Edge-Ausnahmen 511/512, keine abgelaufenen Ausnahmen).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
