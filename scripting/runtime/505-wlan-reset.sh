#!/bin/sh
# medinix-script: v1
# id: 505-wlan-reset
# owner: 505-network-recovery
# world: runtime
# origin: 5-medinix-core/50-foundation/505-network-recovery.nix (main e0f8948), extrahiert #243/#248; Ursprung defekter WLAN-Stick
# purpose: networkd-dispatcher no-carrier/off/dormant: Recovery fuer das Interface anstossen + Dienst starten
# invocation: 505-wlan-reset [<iface>]; IFACE-Env hat Vorrang, ohne Interface Exit 0
# contract: Env IFACE/MEDINIX_SYSFS_ROOT/MEDINIX_SYSTEMCTL/MEDINIX_RECOVERY_SCRIPT/MEDINIX_SYSTEMCTL_DEFAULT; Exit immer 0
# used-by: services.networkd-dispatcher.rules.wlan-reset (505-network-recovery.nix)
# issue: #243 (Scripting #248)
# status: active
MEDINIX_RECOVERY_SCRIPT="${MEDINIX_RECOVERY_SCRIPT:-medinix-wlan-recovery}"
# networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
IFACE="${IFACE:-${1:-}}"
[ -n "$IFACE" ] || exit 0
SYSFS_ROOT="${MEDINIX_SYSFS_ROOT:-/sys}"
[ -e "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
if [ -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/device" ]; then
  "$MEDINIX_RECOVERY_SCRIPT" "$IFACE" || true
  SYSTEMCTL="${MEDINIX_SYSTEMCTL_DEFAULT:-systemctl}"
  if [ -n "${MEDINIX_SYSTEMCTL:-}" ]; then SYSTEMCTL="$MEDINIX_SYSTEMCTL"; fi
  "$SYSTEMCTL" --no-block start medinix-wlan-recovery.service >/dev/null 2>&1 || true
fi
exit 0
