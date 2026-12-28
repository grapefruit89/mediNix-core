#!/usr/bin/env python3
"""CVE-Policy-Gate (#160): Abgleich dokumentiert, Ausnahmen befristet.

Kein externer Scanner als Pflicht-Gate und kein Netzabruf im Standard:
Die Policy-Datei ist der dokumentierte Abgleich (Stand, Quellen,
WAN-CVSS-Schwelle). Gate rot bei fehlendem Dienst, fehlender Quelle,
abgelaufener oder unbegruendeter Ausnahme. Mutation inklusive.
"""
from __future__ import annotations
import copy
import datetime
import json
import sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
POLICY = ROOT / "tools/checks/cve-policy.json"
REQUIRED = {"caddy","pocket-id","oauth2-proxy","blocky","crowdsec","sabnzbd","jellyfin","audiobookshelf","navidrome","seerr","sonarr","radarr","prowlarr"}

def validate(policy: dict, today: datetime.date) -> list[str]:
    errors = []
    names = {d.get("name") for d in policy.get("dienste") or []}
    missing = REQUIRED - names
    if missing:
        errors.append(f"Dienste ohne CVE-Abgleich: {sorted(missing)}")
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
    policy = json.loads(POLICY.read_text(encoding="utf-8"))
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
    print(f"OK: CVE-Policy (#160): {len(policy['dienste'])} Dienste, Quellen {policy['quellen']}, WAN CVSS>={policy['wan_cvss_min_fail_closed']} fail-closed, Mutation rot.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
