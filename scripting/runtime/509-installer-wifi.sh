#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/509-installer.nix:103-160 (main e0f8948, extrahiert #244)
# purpose: WLAN interaktiv einrichten: Interface/SSID/Passphrase, iwd-PSK schreiben und auf MEDINIX_CFG sichern (Binary medinix-wifi)
# invocation: Interaktiv auf dem Live-Installer (Menue w/W oder direkt); keine Argumente, Eingaben per stdin/tty
# contract: Args: keine. Env: keine. Exit: 1 kein WLAN-Interface/ungueltige Auswahl, 0 Abbruch bei leerer SSID/Passphrase und Erfolg (set -eu). State: /var/lib/iwd/<ssid>.psk (0600), Kopie auf MEDINIX_CFG. Secrets: Passphrase nur interaktiv gelesen, nie in argv/Env/Log
# used-by: 509-installer-install.sh (Menue), environment.systemPackages
# issue: #244 (Scripting-Umbau #248)
# status: active
set -eu
mapfile -t wdevs < <(iw dev 2>/dev/null | awk '$1=="Interface"{print $2}')
if [ "${#wdevs[@]}" -eq 0 ]; then
  echo "Kein WLAN-Interface gefunden." >&2
  exit 1
fi
echo "WLAN-Interfaces:"
i=1
for w in "${wdevs[@]}"; do
  echo "  $i) $w"
  i=$((i + 1))
done
if [ "${#wdevs[@]}" -eq 1 ]; then
  wdev="${wdevs[0]}"
else
  read -r -p "Interface [Nummer]: " wi
  case "$wi" in
    ''|*[!0-9]*)
      echo "Ungueltige Auswahl." >&2
      exit 1
      ;;
  esac
  if [ "$wi" -lt 1 ] || [ "$wi" -gt "${#wdevs[@]}" ]; then
    echo "Ungueltige Auswahl." >&2
    exit 1
  fi
  wdev="${wdevs[$((wi - 1))]}"
fi
iwctl station "$wdev" get-networks 2>/dev/null || true
read -r -p "SSID: " ssid
if [ -z "$ssid" ]; then
  echo "Abgebrochen."
  exit 0
fi
read -r -s -p "Passphrase: " pass
echo
if [ -z "$pass" ]; then
  echo "Abgebrochen."
  exit 0
fi
sudo mkdir -p /var/lib/iwd
sudo chmod 0700 /var/lib/iwd
printf '[Security]\nPassphrase=%s\n' "$pass" | sudo tee "/var/lib/iwd/$ssid.psk" >/dev/null
sudo chmod 0600 "/var/lib/iwd/$ssid.psk"
cfg_dev="/dev/disk/by-label/MEDINIX_CFG"
if [ -b "$cfg_dev" ]; then
  sudo mkdir -p /run/medinix-cfg-rw
  trap 'sudo umount /run/medinix-cfg-rw 2>/dev/null || true' EXIT
  sudo mount -o rw "$cfg_dev" /run/medinix-cfg-rw
  sudo cp "/var/lib/iwd/$ssid.psk" "/run/medinix-cfg-rw/$ssid.psk"
  sync
  sudo umount /run/medinix-cfg-rw || true
  trap - EXIT
fi
sudo systemctl reload-or-restart iwd || true
sudo iwctl station "$wdev" connect "$ssid" || true
