#!/usr/bin/env python3
"""Tests fuer Backup #90: harter Kern-State, Manifest-Liste und Restore-Drill."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BACKUP = (ROOT / "5-medinix-core/57-maintenance/576-backup.nix").read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("state-liste-aus-manifest", "paths = mediaStateDirs" in BACKUP and "backup-state-list.json" in BACKUP)
expect("state-liste-leer-bricht-ab", "keine stateful Dienste aus dem Manifest" in BACKUP)
expect("restore-drill-verify-und-live-schutz", "restore latest --target" in BACKUP and "--verify" in BACKUP and "Live-Pfade" in BACKUP)

if failures:
    print(f"FAIL backup-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK backup-tests: {checks} Checks (Manifest-Liste, Restore-Drill mit Live-Schutz).")
