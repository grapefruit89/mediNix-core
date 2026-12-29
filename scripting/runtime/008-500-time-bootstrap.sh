#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/500-host-baseline.nix:51-69 (Inventur S008, main e0f8948; extrahiert #248 Phase 2)
# purpose: Zeit-Floor beim Boot setzen (Anti-Rollback)
# invocation: systemd ExecStart (500-host-baseline)
# contract: Env: MEDINIX_TIME_FLOOR_FILE, MEDINIX_COREUTILS; Args: keine; Exit: date/mkdir-Fehler propagieren (set -euo pipefail)
# used-by: 5-medinix-core/50-foundation/500-host-baseline.nix:1469 (ExecStart); 5-medinix-core/50-foundation/500-host-baseline.nix:1470 (interpoliert)
# issue: #248
# status: active
set -eu
floor_file="$MEDINIX_TIME_FLOOR_FILE"
now="$(${MEDINIX_COREUTILS}/bin/date +%s)"
floor=0
if [ -r "$floor_file" ]; then
  floor="$(${MEDINIX_COREUTILS}/bin/cat "$floor_file" 2>/dev/null || true)"
  case "$floor" in ""|*[!0-9]*) floor=0 ;; esac
fi
action="${1:-boot}"
if [ "$action" = "boot" ] && [ "$floor" -gt "$now" ]; then
  "$MEDINIX_COREUTILS"/bin/date -u -s "@$floor"
  now="$floor"
fi
if [ "$action" = "save" ] || [ "$now" -gt "$floor" ]; then
  "$MEDINIX_COREUTILS"/bin/mkdir -p "$(${MEDINIX_COREUTILS}/bin/dirname "$floor_file")"
  "$MEDINIX_COREUTILS"/bin/printf '%s\n' "$now" > "$floor_file"
fi
