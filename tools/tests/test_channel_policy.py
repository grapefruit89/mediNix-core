#!/usr/bin/env python3
"""Tests fuer die Kanalregel (#92): kein Downgrade, kein pauschales 26.11-Verbot."""
import copy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
import release_policy as rp  # noqa: E402

base = rp.load_policy()
flake = rp.FLAKE.read_text(encoding="utf-8")
failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


def rejected(data: dict, text: str) -> bool:
    try:
        rp.check_channel(data, text)
        return False
    except ValueError:
        return True


expect("bestand-no-downgrade-gruen", not rejected(base, flake))
allow_down = copy.deepcopy(base)
allow_down["channelPolicy"] = "allow-downgrade"
expect("downgrade-erlaubt-rot", rejected(allow_down, flake))
stable = copy.deepcopy(base)
stable["nixosChannel"] = "nixos-26.11"
expect("flake-pin-mismatch-rot", rejected(stable, flake))
flat_policy = copy.deepcopy(base)
flat_policy["channelPolicy"] = ""
expect("policy-leer-rot", rejected(flat_policy, flake))
expect("kein-26.11-verbot", "26.11" in base["channelPolicy"] and "verboten" not in base["channelPolicy"])

if failures:
    print(f"FAIL channel-policy-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK channel-policy-tests: {checks} Checks (no-downgrade, kein pauschales Kanalverbot).")
