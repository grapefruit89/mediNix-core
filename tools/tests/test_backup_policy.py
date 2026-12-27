#!/usr/bin/env python3
"""Tests fuer Backup #90/#91: Kern-State, Restore-Drill, Offsite-Policy."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT = (ROOT / "5-medinix-core/default.nix").read_text(encoding="utf-8")
BACKUP = (ROOT / "5-medinix-core/57-maintenance/576-backup.nix").read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("kein-scaleway-zwang-im-core", 'lib.types.enum [ "scaleway" ]' not in DEFAULT and 'default = "scaleway";' not in DEFAULT)
expect("provider-freier-bezeichner", 'provider = lib.mkOption' in DEFAULT and 'type = lib.types.str;' in DEFAULT)
expect("object-lock-und-kosten-optionen", all(
    x in DEFAULT for x in ("objectLock =", "encryption =", "objectLockRetentionDays =", "costCapEur =", "maxStorageGb =")
))
expect("object-lock-und-verschluesselung-pflicht", "bkp.offsite.objectLock" in BACKUP and "bkp.offsite.encryption" in BACKUP)
expect("kein-endpoint-zwang", "scw.cloud" not in BACKUP and "s3:https://" not in BACKUP)
expect("kosten-deckel-hart", "bkp.offsite.costCapEur > 0" in BACKUP)
expect("10gb-nur-warnung", "warnings =" in BACKUP and "maxStorageGb > 10" in BACKUP and "maxStorageGb <= 10" not in BACKUP)
expect("state-liste-aus-manifest", "paths = mediaStateDirs" in BACKUP and "backup-state-list.json" in BACKUP)
expect("restore-drill-verify-und-live-schutz", "restore latest --target" in BACKUP and "--verify" in BACKUP and "Live-Pfade" in BACKUP)

if failures:
    print(f"FAIL backup-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK backup-tests: {checks} Checks (kein Anbieterzwang, Object Lock/Verschluesselung Pflicht, 10-GB-Warnung, Manifest-Liste, Restore-Drill).")
