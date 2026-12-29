#!/usr/bin/env python3
"""tools/checks/wan_policy.py — WAN-Ausnahmen-Policy (Issue #121/#125/#257).

Liest ``5-medinix-core/51-access/wan-policy.json`` und erzwingt:

* ``edgeExceptions`` enthaelt genau die zentral benannten Edge-/IdP-Ausnahmen
  Caddy (511) und Pocket ID (512), jeweils mit Begruendung.
* ``gateExceptions`` (zeitlich befristete Ausnahmen der Homepage-/Pocket-ID-
  Gruppen-Invariante) enthalten je Dienst eine nicht-leere Begruendung und ein
  gueltiges Ablaufdatum ``YYYY-MM-DD``; abgelaufene Eintraege machen das Gate rot.

Zusaetzlich Querschnitt gegen ``50-foundation/programm-register.json``
(#257): ``wan = true`` darf exakt bei den Edge-/IdP-Ausnahmen 511/512 und
den 55-core-Diensten 551-556 stehen (das Register speist den
``wanAllowed``-Manifest-Default in ``lib/service-contract.nix``); 517
oauth2-proxy und alles andere muessen ``wan = false`` sein
(LAN/WireGuard-only, fail-closed).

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
DEFAULT_REGISTER = (
    ROOT / "5-medinix-core" / "50-foundation" / "programm-register.json"
)
# #257: einziger WAN-Zielscope 55-core (551-556) plus Edge/IdP 511/512.
WAN_NUMS = {511, 512} | set(range(551, 557))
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


def validate_register(data: object) -> list[str]:
    """Register-Querschnitt (#257): wan=true exakt bei 511/512 + 551-556."""
    if not isinstance(data, dict) or not isinstance(data.get("programs"), dict):
        return ["Programm-Register muss ein Objekt mit 'programs' sein."]
    errors: list[str] = []
    wan_nums: set[int] = set()
    for name, entry in sorted(data["programs"].items()):
        if not isinstance(entry, dict):
            errors.append(f"Register '{name}' muss ein Objekt sein.")
            continue
        num, wan = entry.get("num"), entry.get("wan")
        if not isinstance(wan, bool):
            errors.append(f"Register '{name}': wan muss bool sein.")
            continue
        if wan:
            if isinstance(num, int):
                wan_nums.add(num)
            if num not in WAN_NUMS:
                errors.append(
                    f"Register '{name}' (num={num}) hat wan=true ausserhalb "
                    "des WAN-Zielscopes 55-core (551-556) + Edge/IdP "
                    "(511/512); alles andere bleibt LAN/WireGuard-only (#257)."
                )
        elif num in WAN_NUMS:
            errors.append(
                f"Register '{name}' (num={num}) hat wan=false, gehoert aber "
                "zum WAN-Zielscope 55-core (551-556) + Edge/IdP (511/512) "
                "und muss WAN-faehig bleiben (#257)."
            )
    if wan_nums != WAN_NUMS:
        errors.append(
            "Register-WAN-Nummern muessen exakt "
            f"{sorted(WAN_NUMS)} sein; gefunden: {sorted(wan_nums)}."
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

    register = load_policy(DEFAULT_REGISTER)
    if validate_register(register):
        failures.append("Baseline-Register ist nicht gruen (WAN-Scope #257).")

    def expect_register_fail(name: str, mutate) -> None:
        data = copy.deepcopy(register)
        mutate(data)
        if not validate_register(data):
            failures.append(f"Register-Mutation '{name}' wurde nicht rot.")

    expect_register_fail(
        "Nicht-55-Dienst wan=true",
        lambda d: d["programs"]["sonarr"].__setitem__("wan", True),
    )
    expect_register_fail(
        "517 direkt WAN",
        lambda d: d["programs"]["oauth2-proxy"].__setitem__("wan", True),
    )
    expect_register_fail(
        "55-core-Dienst wan=false",
        lambda d: d["programs"]["jellyfin"].__setitem__("wan", False),
    )
    expect_register_fail(
        "Edge-Ausnahme wan=false",
        lambda d: d["programs"]["pocket-id"].__setitem__("wan", False),
    )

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
        print("OK: WAN-Policy-Selbsttest (5 Policy- + 4 Register-Mutationen rot, gueltige Ausnahme gruen)")
    today = None
    override = os.environ.get("WAN_POLICY_TODAY")
    if override:
        try:
            today = dt.date.fromisoformat(override)
        except ValueError:
            print(f"FAIL: WAN_POLICY_TODAY ungueltig: {override}")
            return 1
    errors = validate_file(DEFAULT_POLICY, today)
    try:
        errors += validate_register(load_policy(DEFAULT_REGISTER))
    except (OSError, ValueError) as exc:
        errors.append(f"Programm-Register nicht lesbar: {exc}")
    if errors:
        for error in errors:
            print(f"FAIL: {error}")
        return 1
    print("OK: WAN-Policy gueltig (Edge-Ausnahmen 511/512, Register-WAN exakt 511/512+551-556, keine abgelaufenen Ausnahmen).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
