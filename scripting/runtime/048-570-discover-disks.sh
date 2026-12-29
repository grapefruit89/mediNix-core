#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/570-storage.nix:61-85 (Inventur S048, main e0f8948; extrahiert #248 Phase 2)
# purpose: Rotierende Disks entdecken (Snippet, setzt disks-Array)
# invocation: gesourct von 049/050 via $MEDINIX_DISCOVER_DISKS
# contract: Env: MEDINIX_DISK_DEVICES (space-separiert oder DEVICESCAN); setzt disks=() im aufrufenden Shell-Kontext
# used-by: 5-medinix-core/57-maintenance/570-storage.nix:95 (interpoliert); 5-medinix-core/57-maintenance/570-storage.nix:113 (interpoliert)
# issue: #248
# status: active
# Hinweis: Snippet, wird gesourct (kein exec); setzt disks-Array.
disks=()
if [ "$MEDINIX_DISK_DEVICES" = "DEVICESCAN" ]; then
  for sysdev in /sys/block/sd*; do
    [ -e "$sysdev/queue/rotational" ] || continue
    [ "$(cat "$sysdev/queue/rotational" 2>/dev/null || echo 0)" = "1" ] || continue
    disks+=("/dev/${sysdev##*/}")
  done
else
  # shellcheck disable=SC2206 # Wort-Splitting ist der Vertrag (Pfade ohne Leerzeichen, wie bisher escapeShellArgs-Liste)
  raw_devices=($MEDINIX_DISK_DEVICES)
  for d in "${raw_devices[@]}"; do
    [ -b "$d" ] || continue
    real="$(readlink -f "$d" 2>/dev/null || true)"
    [ -b "$real" ] || continue
    rot="$(cat "/sys/block/${real##*/}/queue/rotational" 2>/dev/null || echo 1)"
    [ "$rot" = "1" ] || continue
    disks+=("$d")
  done
fi
