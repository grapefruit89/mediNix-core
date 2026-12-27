#!/usr/bin/env python3
"""Negativtests der Versions-Ratsche: Rueckfall MUSS rot werden."""
import copy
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

# Positiv: Ist-Baseline ist schema- und verdrahtungs-sauber.
expect("schema-ok", vr.check_schema(data) == [])
expect("wiring-ok", vr.check_wiring(data) == [])
expect("diff-identisch-ok", vr.check_diff(data, copy.deepcopy(data)) == [])
expect("diff-erst-einfuehrung-ok", vr.check_diff(data, None) == [])

# Negativ 1: Baseline senken (Pocket 3.0 -> 2.0) muss rot werden.
lowered = copy.deepcopy(data)
lowered["programs"]["pocket-id"]["minVersion"] = "2.0"
lowered["programs"]["pocket-id"]["minMajor"] = "2"
expect("senken-rot", any("gesenkt" in e for e in vr.check_diff(lowered, data)))

# Negativ 2: Eintrag loeschen muss rot werden.
deleted = copy.deepcopy(data)
del deleted["programs"]["sonarr"]
expect("loeschen-rot", any("geloescht" in e for e in vr.check_diff(deleted, data)))

# Negativ 3: 0.x-Minor-Rueckfall (Navidrome 0.66 -> 0.60) muss rot werden.
zero_x = copy.deepcopy(data)
zero_x["programs"]["navidrome"]["minVersion"] = "0.60"
zero_x["programs"]["navidrome"]["minMajor"] = "0.60"
expect("0x-rueckfall-rot", vr.check_diff(zero_x, data) != [])

# Negativ 4: minMajor passt nicht zu minVersion.
bad_major = copy.deepcopy(data)
bad_major["programs"]["jellyfin"]["minMajor"] = "10"
expect("minmajor-mismatch-rot", vr.check_schema(bad_major) != [])

# Negativ 5: gepinnte Version unter Baseline.
below = copy.deepcopy(data)
below["programs"]["sabnzbd"]["pinnedVersion"] = "5.1.3"
expect("pin-unter-baseline-rot", vr.check_schema(below) != [])

# Positiv: Baseline anheben ist erlaubt.
raised = copy.deepcopy(data)
raised["programs"]["pocket-id"]["minVersion"] = "3.3"
expect("anheben-ok", vr.check_diff(raised, data) == [])

# Versionsvergleich-Grundlagen.
expect("cmp-major", vr.version_at_least("5.0.0.2997", "5.0"))
expect("cmp-rueckfall", not vr.version_at_least("4.0", "5.0"))
expect("cmp-0x", not vr.version_at_least("0.60.0", "0.66"))

if failures:
    print(f"FAIL version-ratchet-tests: {failures} ({checks} Checks)")
    sys.exit(1)
print(f"OK version-ratchet-tests: {checks} Checks, Rueckfall wird rot.")
