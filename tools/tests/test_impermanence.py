#!/usr/bin/env python3
"""Tests fuer Impermanence-ready (#59/#89): State deklariert, Liste generiert, kein Wipe."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTRACT = (ROOT / "5-medinix-core/lib/service-contract.nix").read_text(encoding="utf-8")
BASE = (ROOT / "5-medinix-core/50-foundation/500-host-baseline.nix").read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("manifest-persist-option", "persist = lib.mkOption" in CONTRACT and "default = true;" in CONTRACT)
expect("state-zu-persistenzliste", "persistPaths" in BASE and "meta.persist" in BASE and "meta.stateDir" in BASE)
expect("generierte-datei", 'environment.etc."medinix/persist-paths.json"' in BASE)
expect("kein-wipe-im-core", "wipe = false" in BASE and "wipeRoot" not in BASE and "rm -rf /persist" not in BASE)
expect("extra-paths-beruecksichtigt", "cfg.persist.extraPaths" in BASE)

if failures:
    print(f"FAIL impermanence-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK impermanence-tests: {checks} Checks (State am Dienst, generierte Liste, kein Wipe).")
