#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/509-installer.nix:24-71 (main e0f8948, extrahiert #244)
# purpose: Boot-MOTD: Host, SSHD-Status, IPs/SSID und SSH-Hinweis anzeigen (Binary medinix-motd)
# invocation: Login-Shell (programs.bash.loginShellInit) und medinix-install-Hauptmenue; keine Argumente
# contract: Args: keine (ignoriert). Env: keine. Exit: 0 im Normalfall (set -u, kein set -e; Aufrufer nutzt || true). State: nur lesend (hostname/systemctl/ip/iw). Secrets: keine
# used-by: 509-installer.nix (Installer + generisches Bootstrap-Zielsystem via /mnt/etc/nixos/medinix-motd.sh, eine Quelle)
# issue: #244 (Scripting-Umbau #248)
# status: active
set -u
host="$(hostname)"
sshd_state="$(systemctl is-active sshd 2>/dev/null || echo inactive)"
echo "mediNix — $host ($host.local)"
echo "SSHD: $sshd_state"
first_ip=""
found=0
while read -r iface addr; do
  case "$iface" in lo|docker*|veth*|wg*) continue ;; esac
  case "$addr" in 127.*|169.254.*) continue ;; esac
  ip="${addr%%/*}"
  found=1
  [ -n "$first_ip" ] || first_ip="$ip"
  line="  $iface: $ip (dhcp)"
  case "$iface" in
    wl*)
      ssid="$(iw dev "$iface" link 2>/dev/null | awk '/SSID:/ {sub(/^.*SSID: /, ""); print}')"
      [ -n "$ssid" ] && line="$line SSID: $ssid"
      ;;
  esac
  echo "$line"
done < <(ip -4 -o addr show scope global dynamic 2>/dev/null | awk '{print $2, $4}')
if [ "$found" -eq 0 ]; then
  while read -r iface addr; do
    case "$iface" in lo|docker*|veth*|wg*) continue ;; esac
    case "$addr" in 127.*|169.254.*) continue ;; esac
    ip="${addr%%/*}"
    found=1
    [ -n "$first_ip" ] || first_ip="$ip"
    line="  $iface: $ip (static)"
    case "$iface" in
      wl*)
        ssid="$(iw dev "$iface" link 2>/dev/null | awk '/SSID:/ {sub(/^.*SSID: /, ""); print}')"
        [ -n "$ssid" ] && line="$line SSID: $ssid"
        ;;
    esac
    echo "$line"
  done < <(ip -4 -o addr show scope global 2>/dev/null | awk '{print $2, $4}')
fi
if [ -n "$first_ip" ]; then
  echo "SSH: ssh medinix@$first_ip"
else
  echo "Netz: Kein DHCP-Lease vorhanden (Taste [w] fuer WLAN)"
fi
