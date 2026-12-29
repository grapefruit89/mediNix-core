#!/usr/bin/env python3
"""Negativ-/Mutationstests der Register-Ratsche (#119, #255a).

Rueckfall MUSS rot werden: Versions-Downgrade (min/pinned), Score-
Verschlechterung, Hand-Edit nach unten, geloeschte Eintraege/Units,
cve_policy-Wechsel, veraltetes lastMeasured. Verbesserung ist erlaubt
und hebt die Ratsche. Auch die Migration v1 (Altstand) -> v2 darf keine
Senkung verstecken.
"""
import copy
import datetime
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "checks"))
import version_ratchet as vr  # noqa: E402

failures = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


data = vr.load_baseline()
R = lambda d, n: d["programs"][n]["ratchet"]  # noqa: E731
D = lambda d, n: d["programs"][n]["declared"]  # noqa: E731

# Positiv: Ist-Baseline ist schema- und verdrahtungs-sauber.
expect("schema-ok", vr.check_schema(data) == [])
expect("wiring-ok", vr.check_wiring(data) == [])
expect("diff-identisch-ok", vr.check_diff(data, copy.deepcopy(data)) == [])
expect("diff-erst-einfuehrung-ok", vr.check_diff(data, None) == [])

# Migration v1 -> v2: flacher Altstand, identische Werte = gruen.
v1 = copy.deepcopy(data)
v1["schema"] = "medinix-programm-register/v1"
v1["nixpkgsRev"] = v1["ratchet"]["nixpkgsRev"]
v1["cve_politik"] = v1["ratchet"]["cve_politik"]
v1["securitySystemUnits"] = v1["ratchet"]["securitySystemUnits"]
del v1["ratchet"]
for name, e in v1["programs"].items():
    flat = {**e["declared"], **e["ratchet"]}
    flat.pop("cve_id", None)
    v1["programs"][name] = flat
expect("migration-v1-v2-ok", vr.check_diff(data, v1) == [])

# Negativ: Senkung schon in der Migration versteckt (v1-Altstand hoeher).
v1_hoeher = copy.deepcopy(v1)
v1_hoeher["programs"]["pocket-id"]["minVersion"] = "3.3"
expect("migration-senkung-rot", vr.check_diff(data, v1_hoeher) != [])

# Negativ 1: Baseline senken (Pocket 3.0 -> 2.0) muss rot werden.
lowered = copy.deepcopy(data)
R(lowered, "pocket-id")["minVersion"] = "2.0"
R(lowered, "pocket-id")["minMajor"] = "2"
expect("senken-rot", any("gesenkt" in e for e in vr.check_diff(lowered, data)))

# Negativ 2: Eintrag loeschen muss rot werden.
deleted = copy.deepcopy(data)
del deleted["programs"]["sonarr"]
expect("loeschen-rot", any("geloescht" in e for e in vr.check_diff(deleted, data)))

# Negativ 3: 0.x-Minor-Rueckfall (Navidrome 0.66 -> 0.60) muss rot werden.
zero_x = copy.deepcopy(data)
R(zero_x, "navidrome")["minVersion"] = "0.60"
R(zero_x, "navidrome")["minMajor"] = "0.60"
expect("0x-rueckfall-rot", vr.check_diff(zero_x, data) != [])

# Negativ 4: minMajor passt nicht zu minVersion.
bad_major = copy.deepcopy(data)
R(bad_major, "jellyfin")["minMajor"] = "10"
expect("minmajor-mismatch-rot", vr.check_schema(bad_major) != [])

# Negativ 5: gepinnte Version unter Baseline (Schema) und Downgrade (Diff).
below = copy.deepcopy(data)
R(below, "sabnzbd")["pinnedVersion"] = "5.1.3"
expect("pin-unter-baseline-rot", vr.check_schema(below) != [])
pin_down = copy.deepcopy(data)
R(pin_down, "audiobookshelf")["pinnedVersion"] = "3.0.0"  # war 3.0.1, >= min
expect("pin-downgrade-rot", vr.check_diff(pin_down, data) != [])
expect("pin-downgrade-schema-allein-gruen", vr.check_schema(pin_down) == [])

# Negativ 6: securityScores-Verschlechterung (Hand-Edit rauf) wird rot,
# Verbesserung (runter) ist ok und hebt die Ratsche.
score_up = copy.deepcopy(data)
unit = next(iter(R(score_up, "audiobookshelf")["securityScores"]))
R(score_up, "audiobookshelf")["securityScores"][unit] += 0.1
expect("score-verschlechterung-rot", vr.check_diff(score_up, data) != [])
score_down = copy.deepcopy(data)
R(score_down, "audiobookshelf")["securityScores"][unit] -= 0.1
expect("score-verbesserung-ok", vr.check_diff(score_down, data) == [])
score_gone = copy.deepcopy(data)
del R(score_gone, "audiobookshelf")["securityScores"][unit]
expect("score-unit-geloescht-rot", vr.check_diff(score_gone, data) != [])
sys_up = copy.deepcopy(data)
sys_unit = next(iter(sys_up["ratchet"]["securitySystemUnits"]))
sys_up["ratchet"]["securitySystemUnits"][sys_unit] += 0.1
expect("system-score-verschlechterung-rot", vr.check_diff(sys_up, data) != [])

# Negativ 7: cve_policy geaendert/entfernt und CVSS-Schwelle rauf.
cve_off = copy.deepcopy(data)
R(cve_off, "caddy")["cve_policy"] = "aus"
expect("cve-policy-wechsel-rot", vr.check_diff(cve_off, data) != [])
cvss_up = copy.deepcopy(data)
cvss_up["ratchet"]["cve_politik"]["wan_cvss_min_fail_closed"] = 9.0
expect("cvss-schwelle-rauf-rot", vr.check_diff(cvss_up, data) != [])

# Negativ 8: Zonen-Drift / unbekannte Felder / flaches v1 im neuen Stand.
drift = copy.deepcopy(data)
R(drift, "caddy")["wan"] = True
expect("ratchet-unbekanntes-feld-rot", vr.check_schema(drift) != [])
flat_new = copy.deepcopy(data)
flat_new["programs"]["caddy"] = {**D(flat_new, "caddy"), **R(flat_new, "caddy")}
expect("flach-statt-zonen-rot", vr.check_schema(flat_new) != [])

# Staleness: veraltet rot, fehlend offen ausgewiesen, frisch ok.
today = datetime.date(2026, 12, 29)
stale = copy.deepcopy(data)
R(stale, "caddy")["lastMeasured"] = "2026-01-01"
errs, offen = vr.check_staleness(stale, today)
expect("stale-rot", errs != [])
expect("fehlend-offen-ausgewiesen", "caddy" not in offen and len(offen) >= 1)
fresh = copy.deepcopy(data)
for e in fresh["programs"].values():
    e["ratchet"]["lastMeasured"] = "2026-12-28"
errs, offen = vr.check_staleness(fresh, today)
expect("frisch-ok", errs == [] and offen == [])
future = copy.deepcopy(data)
R(future, "caddy")["lastMeasured"] = "2999-01-01"
expect("lastmeasured-zukunft-rot", vr.check_schema(future, today) != [])
backwards = copy.deepcopy(fresh)
R(backwards, "caddy")["lastMeasured"] = "2026-12-01"
expect("lastmeasured-rueckwaerts-rot", vr.check_diff(backwards, fresh) != [])

# lastMeasured: explizit null = offen/WARN (Toleranz), fehlend = rot.
expect("lastmeasured-null-alle", all(
    e["ratchet"].get("lastMeasured", "FEHLT") is None
    for e in data["programs"].values()))
errs, offen = vr.check_staleness(data, today)
expect("lastmeasured-null-offen-warn", errs == [] and len(offen) == len(data["programs"]))
expect("lastmeasured-null-schema-ok", vr.check_schema(data, today) == [])
lm_geloescht = copy.deepcopy(data)
del R(lm_geloescht, "caddy")["lastMeasured"]
expect("lastmeasured-feld-geloescht-schema-rot",
       any("lastMeasured" in e for e in vr.check_schema(lm_geloescht, today)))
errs, offen = vr.check_staleness(lm_geloescht, today)
expect("lastmeasured-feld-geloescht-stale-rot",
       errs != [] and "caddy" not in offen)
lm_falsch = copy.deepcopy(data)
R(lm_falsch, "caddy")["lastMeasured"] = 20261229
expect("lastmeasured-kein-datum-rot", vr.check_schema(lm_falsch, today) != [])
# Altstand mit Datum, neuer Stand null = Rueckwaerts/Loeschung rot.
lm_null_neu = copy.deepcopy(fresh)
R(lm_null_neu, "caddy")["lastMeasured"] = None
expect("lastmeasured-datum-zu-null-rot", vr.check_diff(lm_null_neu, fresh) != [])

# securitySystemUnits: Eintrag loeschen (Scope-Filter) ist Monotonie-rot.
sys_geloescht = copy.deepcopy(data)
del sys_geloescht["ratchet"]["securitySystemUnits"]["nftables.service"]
expect("system-unit-geloescht-rot",
       any("nftables" in e for e in vr.check_diff(sys_geloescht, data)))

# cve_id: github-only offen (nicht OSV-matchbar), Vertrag generisch.
expect("cve-github-only-offen", len(vr.cve_osv_offen(data)) == len(data["programs"]))
cve_eco = copy.deepcopy(data)
D(cve_eco, "caddy")["cve_id"] = {
    "github": D(cve_eco, "caddy")["cve_id"]["github"],
    "ecosystem": "Beispiel", "package": "example.invalid/demo",  # nur Test-Fixture
}
expect("cve-ecosystem-ok", vr.check_schema(cve_eco, today) == []
       and "caddy" not in vr.cve_osv_offen(cve_eco))
cve_purl = copy.deepcopy(data)
D(cve_purl, "caddy")["cve_id"]["purl"] = "pkg:beispiel/example.invalid/demo"
expect("cve-purl-ok", vr.check_schema(cve_purl, today) == []
       and "caddy" not in vr.cve_osv_offen(cve_purl))
for name_mut, mut in [
    ("cve-ecosystem-ohne-package-rot", {"ecosystem": "Go"}),
    ("cve-purl-ohne-pkg-rot", {"purl": "golang/example"}),
    ("cve-unbekannter-schluessel-rot", {"osv": "x"}),
    ("cve-ecosystem-kein-string-rot", {"ecosystem": 7, "package": "x"}),
    ("cve-leer-rot", {}),
]:
    m = copy.deepcopy(data)
    D(m, "caddy")["cve_id"] = {**D(m, "caddy")["cve_id"], **mut} if mut else {}
    expect(name_mut, vr.check_schema(m, today) != [])

# CVSS-Meldung: Schwelle rauf = schwaecher (nicht "gesenkt"), entfernt rot.
expect("cvss-meldung-richtung", any(
    "angehoben" in e and "schwaecher" in e
    for e in vr.check_diff(cvss_up, data)))
cvss_weg = copy.deepcopy(data)
cvss_weg["ratchet"]["cve_politik"]["wan_cvss_min_fail_closed"] = None
expect("cvss-entfernt-rot", vr.check_diff(cvss_weg, data) != [])

# Positiv: Baseline anheben ist erlaubt (hebt die Ratsche).
raised = copy.deepcopy(data)
R(raised, "pocket-id")["minVersion"] = "3.3"
R(raised, "pocket-id")["pinnedVersion"] = "3.3.0"
expect("anheben-ok", vr.check_diff(raised, data) == [])

# Versionsvergleich: 4-teilig, 0.x, v-Praefix, Prerelease, ungueltig.
expect("cmp-major", vr.version_at_least("5.0.0.2997", "5.0"))
expect("cmp-rueckfall", not vr.version_at_least("4.0", "5.0"))
expect("cmp-0x", not vr.version_at_least("0.60.0", "0.66"))
expect("cmp-v-praefix", vr.version_at_least("v3.0.1", "3.0.1"))
expect("cmp-prerelease-kleiner", not vr.version_at_least("3.0.0-rc.1", "3.0.0"))
expect("cmp-release-groesser", vr.version_at_least("3.0.0", "3.0.0-rc.1"))
expect("cmp-build-ignoriert", vr.version_at_least("3.0.0+build5", "3.0.0"))
try:
    vr.parse_version("latest")
    expect("cmp-ungueltig-rot", False)
except ValueError:
    expect("cmp-ungueltig-rot", True)

if failures:
    print(f"FAIL version-ratchet-tests: {failures} ({checks} Checks)")
    sys.exit(1)
print(f"OK version-ratchet-tests: {checks} Checks, Rueckfall wird rot.")
