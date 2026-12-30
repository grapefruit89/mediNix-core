#!/usr/bin/env python3
"""57-maintenance fail-closed regression tests (string/structure checks).

Run from repo root: python3 -B tools/tests/test_57_fail_closed.py
These pin the repaired invariants; host proof (timer runs on q958) is
separate and must not be claimed from this file.
"""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
M = ROOT / "5-medinix-core" / "57-maintenance"


def read(name):
    return (M / name).read_text(encoding="utf-8")


def check(cond, msg):
    if not cond:
        print(f"FAIL: {msg}")
        sys.exit(1)
    print(f"ok: {msg}")


def main():
    sqlite = read("571-sqlite-wal.nix")
    check("|| true" not in sqlite, "571: kein || true")
    check("FAILED=1" in sqlite and "exit 1" in sqlite, "571: Fehler machen Lauf rot")

    doctor = read("574-doctor.nix")
    check("systemd.timers.medinix-doctor" in doctor, "574: Doctor-Timer existiert")
    check("OnFailure" in doctor, "574: Doctor alarmiert bei Fehler")

    notifier = read("575-update-notifier.nix")
    check("|| true" not in notifier, "575: kein || true")
    check('echo "0"' not in notifier, "575: unbekannte Version wird nicht maskiert")

    backup = read("576-backup.nix")
    check("systemctl stop ${" in backup and "mediaServices} || true" not in backup,
          "576: Writer-Stop fail-closed")
    check("bkp.passwordFile" in backup, "576: passwordFile-Fallback verdrahtet")
    check('systemd.timers."mediNix-backup-restore-drill"' in backup,
          "576: Restore-Drill ist Timer, nicht nur Kommando")
    check("MEDINIX_RESTORE_DRILL_TARGET" in backup, "576: Drill-Ziel gesetzt")

    hygiene = read("577-hygiene.nix")
    check("DRIFT=1" in hygiene and "FAIL: Drift gefunden" in hygiene,
          "577: Drift macht Lauf rot")
    check("FAIL: $ORPHANS_FOUND" in hygiene, "577: Orphans machen Lauf rot")

    agents = read("AGENTS.md")
    check("574` Provisioning" not in agents and "Recyclarr-Sync" not in agents,
          "AGENTS.md: keine 574-Provisioning/Recyclarr-Drift")
    readme = read("README.md")
    check("574" in readme and "578" in readme and "579" in readme,
          "README: 574/578/579 gelistet")
    check("wrapped in `|| true`" not in readme, "README: kein ||-true-Lob mehr")
    storage = read("STORAGE-PANZERBAND.md")
    check("587-disk-health" not in storage and "minfreespace=50G" in storage,
          "STORAGE: kein 587, minfreespace 50G")
    print("ALL OK")


if __name__ == "__main__":
    main()
