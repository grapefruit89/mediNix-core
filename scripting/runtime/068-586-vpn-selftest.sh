#!/usr/bin/env bash
# origin: 5-medinix-core/58-observability/586-vpn-selftest.nix:34-100 (Inventur S068, main e0f8948; extrahiert #248 Phase 2)
# purpose: VPN-Selftest (Interface/Route/ntfy)
# invocation: systemd ExecStart
# contract: Env: MEDINIX_VPN_INTERFACE, MEDINIX_NTFY_URL, MEDINIX_NTFY_SOCK, MEDINIX_ROUTING_TABLE
# used-by: 5-medinix-core/58-observability/586-vpn-selftest.nix:123 (ExecStart); Unit: systemd.services.medinix-vpn-selftest = {
# issue: #248
# status: active
set -euo pipefail

VPN_IF="${MEDINIX_VPN_INTERFACE}"
NTFY="${MEDINIX_NTFY_URL}"
NTFY_SOCK="${MEDINIX_NTFY_SOCK}"
FAILED=0
ERR_MSG=""

# 1. Interface-Check: Ist das VPN-Interface vorhanden und UP?
if ! ip link show dev "$VPN_IF" up >/dev/null 2>&1; then
  FAILED=1
  ERR_MSG="VPN Interface $VPN_IF ist DOWN oder nicht vorhanden!"
fi

# 2. Routing-Check: Routet Traffic unter mark/table korrekt ueber das VPN-Interface?
if [ "$FAILED" -eq 0 ]; then
  ROUTE_DEV="$(ip route show table ${MEDINIX_ROUTING_TABLE} default 2>/dev/null | grep -o 'dev [^ ]*' | cut -d' ' -f2 || true)"
  if [ "$ROUTE_DEV" != "$VPN_IF" ]; then
    FAILED=1
    ERR_MSG="Routing-Table ${MEDINIX_ROUTING_TABLE} routet Default nicht ueber $VPN_IF (Gefunden: '$ROUTE_DEV')!"
  fi
fi

# 3. Handshake-Check: Wenn Peers konfiguriert sind, pruefe auf frischen Handshake (max. 180s)
if [ "$FAILED" -eq 0 ]; then
  PEER_COUNT="$(wg show "$VPN_IF" peers 2>/dev/null | wc -w || echo 0)"
  if [ "$PEER_COUNT" -gt 0 ]; then
    LATEST_HS="$(wg show "$VPN_IF" latest-handshakes 2>/dev/null | awk '{print $2}' | sort -nr | head -n1 || echo 0)"
    NOW="$(date +%s)"
    if [ "$LATEST_HS" -eq 0 ]; then
      FAILED=1
      ERR_MSG="VPN-Peer hat noch NIE einen Handshake aufgebaut!"
    elif [ "$((NOW - LATEST_HS))" -gt 180 ]; then
      FAILED=1
      ERR_MSG="VPN-Handshake abgerissen (letzter vor $((NOW - LATEST_HS))s > 180s)! Tunnel ist tot."
    fi
  fi
fi

# 4. Alerting bei Fehlschlag
if [ "$FAILED" -ne 0 ]; then
  echo "VPN-Selftest FEHLGESCHLAGEN: $ERR_MSG" >&2
  curl -s --unix-socket "$NTFY_SOCK" -d "VPN Killswitch Alarm: $ERR_MSG" \
    -H "Title: VPN Killswitch Failure" \
    -H "Priority: urgent" \
    -H "Tags: warning,firewall,vpn" \
    "$NTFY" || true
  exit 1
fi

echo "VPN-Selftest ERFOLGREICH: Killswitch, Interface $VPN_IF und Peer-Handshake sind aktiv und konsistent."
