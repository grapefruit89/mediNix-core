#!/usr/bin/env bash
# origin: 5-medinix-core/58-observability/584-post-boot-watchdog.nix:36-71 (Inventur S067, main e0f8948; extrahiert #248 Phase 2)
# purpose: Post-Boot-Watchdog (Units pruefen/neustarten)
# invocation: systemd ExecStart
# contract: Env: MEDINIX_NTFY, MEDINIX_NTFY_UDS_PATH, MEDINIX_UNIT_LIST (space-separiert, Wort-Splitting wie bisher)
# used-by: 5-medinix-core/58-observability/584-post-boot-watchdog.nix:75; 5-medinix-core/58-observability/584-post-boot-watchdog.nix:79; Unit: systemd.timers.mediNix-boot-
# issue: #248
# status: active
set -euo pipefail
NTFY="${MEDINIX_NTFY}"
NTFY_SOCK="${MEDINIX_NTFY_UDS_PATH}"
REPORT=""

# Check all known mediNix services
for unit in $MEDINIX_UNIT_LIST; do
  if systemctl is-enabled --quiet "$unit.service" 2>/dev/null; then
    state="$(systemctl show "$unit.service" -p ActiveState --value || true)"
    
    # ONLY restart if explicitly failed! Not if merely inactive (e.g. missing mount)
    if [ "$state" = "failed" ]; then
      echo "Post-Boot: $unit failed, restarting..."
      if systemctl restart "$unit.service" 2>/dev/null; then
        REPORT="$REPORT $unit(restarted)"
      else
        echo "Error restarting $unit" >&2
        REPORT="$REPORT $unit(FAILED)"
      fi
    fi
  fi
done

if [ -n "$REPORT" ]; then
  curl --fail -s --unix-socket "$NTFY_SOCK" -d "Boot-Watchdog: Services restarted:$REPORT" "$NTFY" || echo "NTFY Notification failed" >&2
else
  curl --fail -s --unix-socket "$NTFY_SOCK" -d "Boot-Watchdog: All services OK after 180s" "$NTFY" || echo "NTFY Notification failed" >&2
fi
