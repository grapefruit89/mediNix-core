#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/576-backup.nix:179-203 (Inventur S060, main e0f8948; extrahiert #248 Phase 2)
# purpose: Restic-Restore-Drill
# invocation: CLI (systemPackages)
# contract: Env: MEDINIX_REPOSITORY, MEDINIX_PRIMARY_PASSWORD_FILE (Pfad, kein Secret-Wert)
# used-by: 5-medinix-core/57-maintenance/576-backup.nix:292 (systemPackages)
# issue: #248
# status: active
set -euo pipefail
target="${MEDINIX_RESTORE_DRILL_TARGET:?MEDINIX_RESTORE_DRILL_TARGET fehlt}"
case "$target" in
  /|/var|/var/lib|/nix|/nix/store)
    echo "FAIL: Restore-Drill darf nicht in Live-Pfade schreiben: $target" >&2
    exit 1
    ;;
esac
mkdir -p "$target"
restic -r "${MEDINIX_REPOSITORY}" --password-file "${MEDINIX_PRIMARY_PASSWORD_FILE}" \
  restore latest --target "$target" --verify
count="$(find "$target" -type f | wc -l)"
if [ "$count" -lt 1 ]; then
  echo "FAIL: Restore-Drill hat keine Dateien wiederhergestellt" >&2
  exit 1
fi
echo "OK: Restore-Drill: $count Dateien wiederhergestellt und verifiziert (Ziel $target)"
