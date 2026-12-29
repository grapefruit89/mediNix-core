#!/usr/bin/env python3
"""CVE-Policy-Gate (#160): Abgleich aus dem Programmregister, Ausnahmen befristet.

Kein externer Scanner als Pflicht-Gate und kein Netzabruf im Standard:
Die CVE-Politik steht im Programmregister
(5-medinix-core/50-foundation/programm-register.json v2: ratchet.cve_politik,
je Programm ratchet.cve_policy + declared.wan, #255a). Gate rot bei fehlendem Programm, fehlender Quelle,
abgelaufener oder unbegruendeter Ausnahme. Mutation inklusive.
"""
from __future__ import annotations

import copy
import datetime
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTER = ROOT / "5-medinix-core/50-foundation/programm-register.json"


def policy_from_register(register: dict) -> dict:
    """Policy-Sicht (dienste/cve_politik) aus dem Programmregister ableiten."""
    politik = (register.get("ratchet") or {}).get("cve_politik") or {}
    dienste = []
    for name, eintrag in sorted((register.get("programs") or {}).items()):
        dienste.append({
            "name": name,
            "status": (eintrag.get("ratchet") or {}).get("cve_policy"),
            "wan": (eintrag.get("declared") or {}).get("wan"),
        })
    return {
        "dienste": dienste,
        "quellen": politik.get("quellen"),
        "stand": politik.get("stand"),
        "wan_cvss_min_fail_closed": politik.get("wan_cvss_min_fail_closed"),
        "ausnahmen": politik.get("ausnahmen") or [],
    }


def validate(policy: dict, today: datetime.date) -> list[str]:
    errors = []
    dienste = policy.get("dienste") or []
    if not dienste:
        errors.append("Keine Programme in der CVE-Policy.")
    for d in dienste:
        if not d.get("name"):
            errors.append("Dienst ohne Name.")
        if not d.get("status"):
            errors.append(f"Dienst {d.get('name')} ohne CVE-Policy-Status.")
        if not isinstance(d.get("wan"), bool):
            errors.append(f"Dienst {d.get('name')} ohne WAN-Klasse (bool).")
    if not policy.get("stand") or not policy.get("quellen"):
        errors.append("Stand/Quellen des Abgleichs fehlen.")
    if float(policy.get("wan_cvss_min_fail_closed") or 99) > 7.0:
        errors.append("WAN-CVSS-Schwelle muss <= 7.0 fail-closed sein.")
    for a in policy.get("ausnahmen") or []:
        if not a.get("begruendung") or not a.get("ablauf"):
            errors.append(f"Ausnahme {a.get('name')} ohne Begruendung/Ablauf.")
            continue
        if datetime.date.fromisoformat(a["ablauf"]) < today:
            errors.append(f"Ausnahme {a.get('name')} abgelaufen ({a['ablauf']}).")
    return errors


def main() -> int:
    register = json.loads(REGISTER.read_text(encoding="utf-8"))
    policy = policy_from_register(register)
    today = datetime.date.today()
    errors = validate(policy, today)
    mutated = copy.deepcopy(policy)
    mutated["ausnahmen"] = [{"name": "test", "begruendung": "x", "ablauf": "2000-01-01"}]
    if not validate(mutated, today):
        errors.append("Mutation abgelaufene Ausnahme blieb gruen.")
    if errors:
        for e in errors:
            print(f"FAIL: {e}")
        return 1
    print(f"OK: CVE-Policy (#160): {len(policy['dienste'])} Programme, Quellen {policy['quellen']}, WAN CVSS>={policy['wan_cvss_min_fail_closed']} fail-closed, Mutation rot.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
