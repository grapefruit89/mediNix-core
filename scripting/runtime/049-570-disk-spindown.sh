#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/570-storage.nix:87-100 (Inventur S049, main e0f8948; extrahiert #248 Phase 2)
# purpose: HDD-Spindown (hdparm -S)
# invocation: systemd script=
# contract: Env: MEDINIX_SPINDOWN_ARG + 048-Snippet (MEDINIX_DISK_DEVICES)
# used-by: 5-medinix-core/57-maintenance/570-storage.nix:494 (script=)
# issue: #248
# status: active
set -euo pipefail
. "$MEDINIX_DISCOVER_DISKS"
for disk in "${disks[@]}"; do
  real="$(readlink -f "$disk" 2>/dev/null || echo "$disk")"
  hdparm -S "$MEDINIX_SPINDOWN_ARG" "$real" >/dev/null 2>&1 || true
done
