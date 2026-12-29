#!/bin/sh
# medinix-script: v1
# id: 505-wlan-resume
# owner: 505-network-recovery
# world: runtime
# origin: 5-medinix-core/50-foundation/505-network-recovery.nix (main e0f8948), extrahiert #243/#248; Ursprung defekter WLAN-Stick
# purpose: S3-Resume: Powersave aus, Link up, bssid_ignore clear + reassociate je WLAN-Interface, Recovery-Dienst starten (Fragment, kein eigenstaendiger Dienst)
# invocation: powerManagement.resumeCommands (in Nix eingebettet, Shebang ist dort Kommentar)
# contract: Env MEDINIX_SYSTEMCTL + Nix-Toolpfade MEDINIX_BASENAME/MEDINIX_IW/MEDINIX_IP/MEDINIX_WPA_CLI/MEDINIX_SYSTEMCTL_DEFAULT (Defaults: PATH-Namen); Fehler je Kommando mit || true abgefangen
# used-by: powerManagement.resumeCommands (505-network-recovery.nix)
# issue: #243 (Scripting #248)
# status: active
MEDINIX_BASENAME="${MEDINIX_BASENAME:-basename}"
MEDINIX_IW="${MEDINIX_IW:-iw}"
MEDINIX_IP="${MEDINIX_IP:-ip}"
MEDINIX_WPA_CLI="${MEDINIX_WPA_CLI:-wpa_cli}"
for p in /sys/class/net/*; do
  [ -d "$p/wireless" ] || [ -e "$p/phy80211" ] || continue
  iface=$("$MEDINIX_BASENAME" "$p")
  "$MEDINIX_IW" dev "$iface" set power_save off || true
  "$MEDINIX_IP" link set "$iface" up || true
  "$MEDINIX_WPA_CLI" -p /run/wpa_supplicant -i "$iface" bssid_ignore clear || true
  "$MEDINIX_WPA_CLI" -p /run/wpa_supplicant -i "$iface" reassociate || true
done
SYSTEMCTL="${MEDINIX_SYSTEMCTL_DEFAULT:-systemctl}"
if [ -n "${MEDINIX_SYSTEMCTL:-}" ]; then SYSTEMCTL="$MEDINIX_SYSTEMCTL"; fi
"$SYSTEMCTL" --no-block start medinix-wlan-recovery.service || true
