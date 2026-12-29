#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/570-storage.nix:166-209 (Inventur S051, main e0f8948; extrahiert #248 Phase 2)
# purpose: Storage-Preflight (Mount-/Pfad-Checks)
# invocation: systemd script=
# contract: Env: MEDINIX_METADATA_DIR, MEDINIX_DOWNLOAD_DIR
# used-by: 5-medinix-core/57-maintenance/570-storage.nix:481 (script=)
# issue: #248
# status: active
set -euo pipefail

check_target() {
  local path="$1"
  local name="$2"
  [ -d "$path" ] || return 0

  local dev
  dev="$(df --output=source "$path" 2>/dev/null | tail -n 1 || true)"
  [ -n "$dev" ] || return 0

  case "$dev" in
    tmpfs|ramfs|overlay|none|udev|shm) return 0 ;;
  esac

  local real
  real="$(readlink -f "$dev" 2>/dev/null || echo "$dev")"
  local base="${real##*/}"

  local blockdev="$base"
  if [ -e "/sys/class/block/$base/partition" ]; then
    blockdev="$(basename "$(readlink -f "/sys/class/block/$base/..")")"
  fi

  local rot
  rot="$(cat "/sys/block/$blockdev/queue/rotational" 2>/dev/null || echo "0")"

  if [ "$rot" = "1" ]; then
    echo "WARNUNG: [mediNix-storage] $name ($path auf /dev/$blockdev) liegt auf einer ROTIERENDEN Festplatte (HDD)! Tier-1/2 Metadaten und Scratch gehoeren zur Vermeidung von HDD-Wakes und Latenz auf SSD/NVMe." >&2
  else
    echo "OK: [mediNix-storage] $name ($path) liegt auf Non-Rotational Storage (SSD/NVMe)."
  fi
}

check_target "${MEDINIX_METADATA_DIR}" "metadataDir"
check_target "${MEDINIX_DOWNLOAD_DIR}" "downloadDir"
