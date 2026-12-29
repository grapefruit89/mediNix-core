#!/usr/bin/env python3
"""Negativtests CVE-Audit-Gate (#60): degraded/neu+fixbar+schwer MUSS rot.

Synthetische Fixtures (CVE-2099-*), keine echten CVE-IDs/Scores.
"""
import datetime
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import cve_audit_gate as cg  # noqa: E402

failures: list[str] = []
checks = 0
TODAY = datetime.date(2026, 12, 29)


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


def fund(**kw) -> dict:
    f = {"package": "caddy", "version": "0.0-test", "id": "CVE-2099-00001",
         "cvss": 9.0, "kev": False, "fix_available": True, "fixed_version": None}
    f.update(kw)
    return f


def bericht(findings, **kw) -> dict:
    r = {"scanner": "synthetisch-test", "status": "ok",
         "generated_at": "2026-12-29", "findings": findings}
    r.update(kw)
    return r


def code(report, ausnahmen=(), baseline=()) -> int:
    return cg.evaluate(report, list(ausnahmen), set(baseline), TODAY)[0]


# Gruen: leer, eng ausgenommen.
expect("leer-gruen", code(bericht([])) == 0)
ausnahme = {"name": "caddy", "id": "CVE-2099-00001",
            "begruendung": "Synthetische Test-Ausnahme mit Ablauf", "ablauf": "2027-01-15"}
expect("eng-ausgenommen-gruen", code(bericht([fund()]), [ausnahme]) == 0)

# Rot: neu + fixbar + CVSS>=7 / KEV; degraded; veraltet; Schema kaputt.
expect("neu-fixbar-schwer-rot", code(bericht([fund()])) == 2)
expect("neu-fixbar-kev-rot", code(bericht([fund(cvss=None, kev=True)])) == 2)
expect("degraded-rot", code(bericht([], status="degraded")) == 2)
expect("status-fehlt-rot", code(bericht([], status=None)) == 2)
expect("bericht-veraltet-rot", code(bericht([], generated_at="2026-12-01")) == 2)
expect("bericht-zukunft-rot", code(bericht([], generated_at="2027-01-05")) == 2)
expect("ohne-scanner-rot", code(bericht([], scanner="")) == 2)
kaputt = fund(); del kaputt["cvss"]
expect("schema-feld-fehlt-rot", code(bericht([kaputt])) == 2)
expect("cvss-ausserhalb-rot", code(bericht([fund(cvss=11.0)])) == 2)
expect("id-kaputt-rot", code(bericht([fund(id="CVE-XYZ")])) == 2)
expect("ausnahme-abgelaufen-rot", code(bericht([fund()]), [dict(ausnahme, ablauf="2026-12-01")]) == 2)

# Orange, nicht rot und nicht still gruen: bekannt / nicht fixbar /
# unter Schwelle / unbewertet / pauschale Ausnahme ohne ID.
expect("bekannt-orange", code(bericht([fund()]), baseline=["CVE-2099-00001"]) == 11)
expect("nicht-fixbar-orange", code(bericht([fund(fix_available=False)])) == 11)
expect("unter-schwelle-orange", code(bericht([fund(cvss=5.0)])) == 11)
expect("unbewertet-orange", code(bericht([fund(cvss=None)])) == 11)
pauschal = {"name": "caddy", "begruendung": "Synthetisch pauschal ohne ID", "ablauf": "2027-01-15"}
expect("pauschal-ausnahme-whitelistet-nicht", code(bericht([fund()]), [pauschal]) == 2)
fremd = dict(ausnahme, name="sonarr")
expect("fremdes-programm-whitelistet-nicht", code(bericht([fund()]), [fremd]) == 2)

# Bilanz-Zeile zaehlt ehrlich.
_, lines = cg.evaluate(bericht([fund(), fund(id="CVE-2099-00002", cvss=3.0)]), [], set(), TODAY)
expect("bilanz-zaehlt", any("2 Funde, 1 rot, 1 orange, 0 ausgenommen" in line for line in lines))

# Baseline-Formen.
expect("baseline-ids", cg._baseline_ids({"ids": ["CVE-2099-00001"]}) == {"CVE-2099-00001"})
expect("baseline-bericht", cg._baseline_ids(bericht([fund()])) == {"CVE-2099-00001"})
expect("baseline-kaputt", cg._baseline_ids({"x": 1}) is None)

if failures:
    print(f"FAIL cve-audit-gate-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK cve-audit-gate-tests: {checks} Checks (rot/orange/gruen, degraded nie Pass, enge Ausnahme).")
