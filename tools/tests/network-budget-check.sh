#!/usr/bin/env bash
# tools/tests/network-budget-check.sh — liest die Systemjournale auf dem Zielhost
# und misst interne Reaktionszeiten sowie externe Verbindungszeiten getrennt.
#
# Aufruf auf dem Zielhost:
#   bash tools/tests/network-budget-check.sh [--since "-30min"] [--budget-ms 1000]
#
# Budgetiert wird nur die interne Reaktionszeit (Ereignis -> Recovery-Aktion bzw.
# Dispatcher-Aufruf -> Recovery-Aktion). DHCP, Authentifizierung und Funkstrecke
# sind externe Zeiten und werden ausschliesslich gemessen/dokumentiert.
set -euo pipefail

SINCE="-30min"
BUDGET_MS=1000
while [ "$#" -gt 0 ]; do
  case "$1" in
    --since)
      SINCE="${2:?--since braucht einen Wert}"
      shift 2
      ;;
    --budget-ms)
      BUDGET_MS="${2:?--budget-ms braucht einen Wert}"
      shift 2
      ;;
    *)
      echo "unbekanntes Argument: $1" >&2
      exit 2
      ;;
  esac
done

if ! command -v journalctl >/dev/null 2>&1; then
  echo "SKIP: journalctl nicht verfuegbar"
  exit 0
fi

journalctl -u networkd-dispatcher -u medinix-wlan-recovery -u wpa_supplicant -u systemd-networkd \
  --since "$SINCE" --no-pager -o short-unix 2>/dev/null \
| awk -v budget_ms="$BUDGET_MS" '
function record_dispatch(iface, now) {
  if (!(iface in disp)) return
  ms = (now - disp[iface]) * 1000
  delete disp[iface]
  if (ms < 0) return
  # Ein Dispatcher-Aufruf, der ohne unmittelbare Aktion endet (z.B. Healthy
  # oder Cooldown), darf nicht mit einem spaeteren manuellen/Timer-Lauf
  # verpaart werden.
  if (ms > 5000) return
  dispatch_n++
  dispatch_sum += ms
  if (dispatch_n == 1 || ms < dispatch_min) dispatch_min = ms
  if (ms > dispatch_max) dispatch_max = ms
  if (ms > budget_ms) {
    dispatch_bad++
    printf "FAIL internal dispatch latency %.0f ms > %.0f ms\n", ms, budget_ms
  }
}
function add_sweep(ms) {
  if (ms < 0) return
  sweep_n++
  sweep_sum += ms
  if (sweep_n == 1 || ms < sweep_min) sweep_min = ms
  if (ms > sweep_max) sweep_max = ms
  if (ms > budget_ms) {
    sweep_bad++
    printf "FAIL internal sweep start latency %.0f ms > %.0f ms\n", ms, budget_ms
  }
}
function add_external(kind, iface, ms) {
  if (ms < 0) return
  external_n++
  external_sum += ms
  if (external_n == 1 || ms < external_min) external_min = ms
  if (ms > external_max) external_max = ms
  printf "MEASURE external %s iface=%s ms=%.0f (nicht budgetiert)\n", kind, iface, ms
}
{
  now = $1 + 0
  if ($0 ~ /networkd-dispatcher.*INFO:Invoking .*wlan-reset.* for interface /) {
    iface = $0
    sub(/.* for interface /, "", iface)
    gsub(/[[:space:]]+$/, "", iface)
    disp[iface] = now
  }
  if ($0 ~ /\[wlan-recovery\] .* unhealthy; attempt=/) {
    iface = $0
    sub(/.*\[wlan-recovery\] /, "", iface)
    sub(/ .*/, "", iface)
    if (iface in disp) {
      record_dispatch(iface, now)
    } else if (last_sweep > 0) {
      add_sweep((now - last_sweep) * 1000)
      last_sweep = 0
    }
  }
  if ($0 ~ /systemd\[1\]: Starting mediNix generic WLAN recovery sweep/) {
    last_sweep = now
  }
  if ($0 ~ /\[wlan-recovery\] .* attempt-action=/) {
    iface = $0
    sub(/.*\[wlan-recovery\] /, "", iface)
    sub(/ .*/, "", iface)
    action[iface] = now
    record_dispatch(iface, now)
  }
  if ($0 ~ /\[wlan-recovery\] .* healthy; clearing recovery state/) {
    iface = $0
    sub(/.*\[wlan-recovery\] /, "", iface)
    sub(/ .*/, "", iface)
    delete disp[iface]
  }
  if ($0 ~ /wpa_supplicant.*: .*Trying to authenticate/) {
    iface = $0
    sub(/.*wpa_supplicant(\[[0-9]+\])?: /, "", iface)
    sub(/[: ].*/, "", iface)
    auth_start[iface] = now
  }
  if ($0 ~ /wpa_supplicant.*CTRL-EVENT-CONNECTED/) {
    iface = $0
    sub(/.*wpa_supplicant(\[[0-9]+\])?: /, "", iface)
    sub(/[: ].*/, "", iface)
    if (iface in auth_start) {
      add_external("auth-to-connected", iface, (now - auth_start[iface]) * 1000)
      delete auth_start[iface]
    }
    if (iface in action) {
      add_external("recovery-action-to-connected", iface, (now - action[iface]) * 1000)
      delete action[iface]
    }
  }
  if ($0 ~ /systemd-networkd.*Gained carrier/) {
    iface = $0
    sub(/.*systemd-networkd(\[[0-9]+\])?: /, "", iface)
    sub(/[: ].*/, "", iface)
    carrier[iface] = now
  }
  if ($0 ~ /systemd-networkd.*DHCPv4 address .* acquired/) {
    iface = $0
    sub(/.*systemd-networkd(\[[0-9]+\])?: /, "", iface)
    sub(/[: ].*/, "", iface)
    if (iface in carrier) {
      add_external("carrier-to-dhcp4", iface, (now - carrier[iface]) * 1000)
      delete carrier[iface]
    }
  }
}
END {
  if (dispatch_n + sweep_n + external_n == 0) {
    print "NOT APPLICABLE: keine passenden Ereignisse im Zeitfenster"
    exit 0
  }
  printf "INTERNAL dispatch latency: n=%d min=%.0fms max=%.0fms budget=%dms\n", dispatch_n, (dispatch_n ? dispatch_min : 0), dispatch_max, budget_ms
  printf "INTERNAL sweep-start latency: n=%d min=%.0fms max=%.0fms budget=%dms\n", sweep_n, (sweep_n ? sweep_min : 0), sweep_max, budget_ms
  printf "EXTERNAL connection latency (informativ, n=%d): min=%.0fms max=%.0fms\n", external_n, (external_n ? external_min : 0), external_max
  if (dispatch_bad + sweep_bad > 0) exit 1
  exit 0
}
'
