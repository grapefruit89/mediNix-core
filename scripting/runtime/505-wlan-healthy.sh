#!/bin/sh
# medinix-script: v1
# id: 505-wlan-healthy
# owner: 505-network-recovery
# world: runtime
# origin: 5-medinix-core/50-foundation/505-network-recovery.nix (main e0f8948), extrahiert #243/#248; Ursprung defekter WLAN-Stick
# purpose: networkd-dispatcher routable/configured: Recovery-State loeschen, Powersave aus, Health-Sweep + Dienst starten
# invocation: 505-wlan-healthy [<iface>]; IFACE-Env hat Vorrang, ohne Interface Exit 0
# contract: Env IFACE/MEDINIX_EXTRA_PATH/MEDINIX_TOOL_PATH/MEDINIX_SYSFS_ROOT/MEDINIX_RUN_DIR/MEDINIX_SYSTEMCTL/MEDINIX_RECOVERY_SCRIPT/MEDINIX_SYSTEMCTL_DEFAULT; Exit 0 bzw. Exit des letzten Kommandos
# used-by: services.networkd-dispatcher.rules.wlan-healthy (505-network-recovery.nix)
# issue: #243 (Scripting #248)
# status: active
MEDINIX_RECOVERY_SCRIPT="${MEDINIX_RECOVERY_SCRIPT:-medinix-wlan-recovery}"
if [ -n "${MEDINIX_EXTRA_PATH:-}" ]; then
  export PATH="${MEDINIX_EXTRA_PATH}:${MEDINIX_TOOL_PATH:-$PATH}:/run/current-system/sw/bin"
elif [ -n "${MEDINIX_TOOL_PATH:-}" ]; then
  export PATH="${MEDINIX_TOOL_PATH}:/run/current-system/sw/bin"
fi
# networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
IFACE="${IFACE:-${1:-}}"
[ -n "$IFACE" ] || exit 0
SYSFS_ROOT="${MEDINIX_SYSFS_ROOT:-/sys}"
[ -e "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
is_wlan=0
if [ -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ]; then
  is_wlan=1
fi
if [ "$is_wlan" = "1" ]; then
  RUN_ROOT="${MEDINIX_RUN_DIR:-/run}"
  rm -f "$RUN_ROOT/wlan-recovery/$IFACE.last" "$RUN_ROOT/wlan-recovery/$IFACE.count" "$RUN_ROOT/wlan-recovery/$IFACE.diag" "$RUN_ROOT/wlan-recovery/$IFACE.transient" 2>/dev/null || true
  iw dev "$IFACE" set power_save off 2>/dev/null || true
elif [ ! -e "$SYSFS_ROOT/class/net/$IFACE/device" ]; then
  exit 0
fi
"$MEDINIX_RECOVERY_SCRIPT" --health || true
SYSTEMCTL="${MEDINIX_SYSTEMCTL_DEFAULT:-systemctl}"
if [ -n "${MEDINIX_SYSTEMCTL:-}" ]; then SYSTEMCTL="$MEDINIX_SYSTEMCTL"; fi
"$SYSTEMCTL" --no-block start medinix-wlan-recovery.service >/dev/null 2>&1 || true
