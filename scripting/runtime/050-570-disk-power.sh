#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/570-storage.nix:103-144 (Inventur S050, main e0f8948; extrahiert #248 Phase 2)
# purpose: HDD-Power-Logging (Spin-up/down)
# invocation: systemd script=
# contract: Env: 048-Snippet (MEDINIX_DISK_DEVICES); State /run/medinix-disk-power
# used-by: 5-medinix-core/57-maintenance/570-storage.nix:504 (script=)
# issue: #248
# status: active
set -euo pipefail
STATE_DIR="/run/medinix-disk-power"
mkdir -p "$STATE_DIR"
. "$MEDINIX_DISCOVER_DISKS"
now="$(date +%s)"

for disk in "${disks[@]}"; do
  real="$(readlink -f "$disk" 2>/dev/null || echo "$disk")"
  state_file="$STATE_DIR/${real##*/}.state"

  out="$(hdparm -C "$real" 2>/dev/null || true)"
  case "$out" in
    *active/idle*) cur="ACTIVE" ;;
    *standby*|*sleeping*) cur="STANDBY" ;;
    *) continue ;;
  esac

  if [ -r "$state_file" ]; then
    read -r prev prev_ts < "$state_file" || { prev=""; prev_ts="$now"; }
    if [ "$prev" = "STANDBY" ] && [ "$cur" = "ACTIVE" ]; then
      elapsed=$(( now > prev_ts ? now - prev_ts : 0 ))
      printf '[SPIN-UP] %s woke up after %d hours %d minutes in standby\n' \
        "$disk" "$(( elapsed / 3600 ))" "$(( (elapsed % 3600) / 60 ))"
      printf '%s %s\n' "$cur" "$now" > "$state_file"
    elif [ "$prev" = "ACTIVE" ] && [ "$cur" = "STANDBY" ]; then
      elapsed=$(( now > prev_ts ? now - prev_ts : 0 ))
      printf '[SPINDOWN] %s entered standby after %d hours %d minutes active runtime\n' \
        "$disk" "$(( elapsed / 3600 ))" "$(( (elapsed % 3600) / 60 ))"
      printf '%s %s\n' "$cur" "$now" > "$state_file"
    fi
  else
    printf '%s %s\n' "$cur" "$now" > "$state_file"
  fi
done
