#!/usr/bin/env python3
"""Negativtests CVE-Abgleich-Gate (#160): veralteter Stand MUSS rot.

Synthetische Fixtures, keine echten CVE-IDs/Scores/Versionen.
"""
import copy
import datetime
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import cve_abgleich as ca  # noqa: E402

failures: list[str] = []
checks = 0
TODAY = datetime.date(2026, 12, 29)


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


def basis() -> dict:
    return {
        "dienste": [
            {"name": "caddy", "status": "mindestversion-ratsche", "wan": True},
            {"name": "sonarr", "status": "mindestversion-ratsche", "wan": False},
        ],
        "stand": "2026-12-27",
        "quellen": ["NVD", "OSV", "GHSA", "NixOS-Security-Tracker"],
        "ausnahmen": [],
    }


expect("basis-ok", ca.validate(basis(), TODAY) == [])

# Stand: veraltet, Zukunft, kaputt, fehlend = rot (nie still gruen).
for name, stand in [("stand-veraltet", "2026-11-01"), ("stand-zukunft", "2027-01-01"),
                    ("stand-kaputt", "27.12.2026"), ("stand-fehlt", None)]:
    p = basis(); p["stand"] = stand
    expect(f"{name}-rot", ca.validate(p, TODAY) != [])
p = basis(); p["stand"] = "2026-11-14"  # exakt 45 Tage: noch gruen (Grenze)
expect("stand-grenze-45-ok", ca.validate(p, TODAY) == [])
p = basis(); p["stand"] = "2026-11-13"  # 46 Tage: rot
expect("stand-46-rot", ca.validate(p, TODAY) != [])

# Quellen unvollstaendig, Status-Freitext = rot.
p = basis(); p["quellen"] = ["NVD"]
expect("quellen-unvollstaendig-rot", ca.validate(p, TODAY) != [])
p = basis(); p["dienste"][0]["status"] = "banana"
expect("status-freitext-rot", ca.validate(p, TODAY) != [])
p = basis(); p["dienste"][1]["status"] = None
expect("status-fehlt-rot", ca.validate(p, TODAY) != [])

# Ausnahmen: nur befristet, begruendet, bekannt, eng, einmalig.
gueltig = {"name": "sonarr", "id": "CVE-2099-00001",
           "begruendung": "Synthetische Test-Ausnahme mit Ablauf", "ablauf": "2027-01-15"}
p = basis(); p["ausnahmen"] = [copy.deepcopy(gueltig)]
expect("ausnahme-gueltig-ok", ca.validate(p, TODAY) == [])
for name, mut in [
    ("ausnahme-abgelaufen", {"ablauf": "2026-12-01"}),
    ("ausnahme-dauer", {"ablauf": "2028-01-01"}),
    ("ausnahme-ohne-ablauf", {"ablauf": None}),
    ("ausnahme-unbekannt", {"name": "gibtesnicht"}),
    ("ausnahme-unbegruendet", {"begruendung": "ok"}),
    ("ausnahme-id-kaputt", {"id": "CVE-XYZ"}),
]:
    a = copy.deepcopy(gueltig); a.update(mut)
    p = basis(); p["ausnahmen"] = [a]
    expect(f"{name}-rot", ca.validate(p, TODAY) != [])
p = basis(); p["ausnahmen"] = [copy.deepcopy(gueltig), copy.deepcopy(gueltig)]
expect("ausnahme-doppelt-rot", ca.validate(p, TODAY) != [])

# Normalisierung: v1 (main) und v2 (PR #259) ergeben dieselbe Sicht.
v1 = {"cve_politik": {"stand": "2026-12-27", "quellen": basis()["quellen"], "ausnahmen": []},
      "programs": {"caddy": {"cve_policy": "mindestversion-ratsche", "wan": True}}}
v2 = {"ratchet": {"cve_politik": {"stand": "2026-12-27", "quellen": basis()["quellen"], "ausnahmen": []}},
      "programs": {"caddy": {"declared": {"wan": True}, "ratchet": {"cve_policy": "mindestversion-ratsche"}}}}
expect("v1-v2-gleich", ca.normalize_register(v1) == ca.normalize_register(v2))
expect("v2-validiert-ok", ca.validate(ca.normalize_register(v2), TODAY) == [])

if failures:
    print(f"FAIL cve-abgleich-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK cve-abgleich-tests: {checks} Checks (Stand-Frische, Ausnahme-Disziplin, v1/v2-Normalisierung).")
