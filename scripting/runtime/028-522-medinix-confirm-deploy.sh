#!/usr/bin/env bash
# origin: 5-medinix-core/52-security/522-deploy-lockdown.nix:94-142 (Inventur S028, main e0f8948; extrahiert #248 Phase 2)
# purpose: Deploy-Bestaetigung / Anti-Replay
# invocation: CLI/systemd
# contract: Env: keine Nix-Werte; Args/Exit wie bisher
# used-by: 5-medinix-core/52-security/522-deploy-lockdown.nix:191
# issue: #248
# status: active
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then
  echo "FATAL: medinix-confirm-deploy muss als root laufen." >&2
  exit 1
fi
/run/current-system/sw/bin/systemctl stop medinix-deadman.timer medinix-deadman.service 2>/dev/null || true
/run/current-system/sw/bin/systemctl reset-failed medinix-deadman.timer medinix-deadman.service 2>/dev/null || true

current="$(/run/current-system/sw/bin/readlink -f /run/current-system)"
if [[ ! "$current" =~ ^/nix/store/[a-z0-9]{32}-nixos-system-[A-Za-z0-9._-]+$ ]]; then
  echo "FATAL: Aktuelles System ungueltig: $current" >&2
  exit 1
fi
current_stage="$(/run/current-system/sw/bin/cat "$current/etc/medinix-deploy-stage" 2>/dev/null || echo unknown)"

# Anti-Replay: unpraefixierte Uebergangs- und Altgenerationen entfernen;
# von der aktuellen Stufe bleiben zwei Fallback-Generationen erhalten.
keep=0
prune_nums=()
for link in $(/run/current-system/sw/bin/ls -1d /nix/var/nix/profiles/system-*-link 2>/dev/null | /run/current-system/sw/bin/sort -Vr); do
  target="$(/run/current-system/sw/bin/readlink -f "$link")"
  [ "$target" = "$current" ] && continue
  num="$(/run/current-system/sw/bin/basename "$link" | /run/current-system/sw/bin/sed -e 's/^system-//' -e 's/-link$//')"
  [ -z "$num" ] && continue
  case "$num" in
    *[!0-9]*) continue ;;
  esac
  gen_stage="$(/run/current-system/sw/bin/cat "$target/etc/medinix-deploy-stage" 2>/dev/null || echo unknown)"
  if [ "$gen_stage" = "$current_stage" ] && [ "$keep" -lt 2 ]; then
    keep=$((keep + 1))
    continue
  fi
  prune_nums+=("$num")
done

for num in "${prune_nums[@]}"; do
  /run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --delete-generations "$num"
  for conf in /boot/loader/entries/nixos-*.conf; do
    [ -e "$conf" ] || continue
    if /run/current-system/sw/bin/grep -qx "version $num" "$conf"; then
      /run/current-system/sw/bin/rm -f "$conf"
    fi
  done
done
if [ "${#prune_nums[@]}" -gt 0 ]; then
  /run/current-system/sw/bin/nix-collect-garbage
fi
