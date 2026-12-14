# Host-Pflichtenheft: Futro S740 (`media-player`)

## 1. Rollenprofil & Zielbild
- **Rolle:** Dedizierter TV-Medienplayer (Fire-TV-Ersatz) im `mediNix-core`-Flake.
- **Software-Minimum:** Exakt ein GUI-Dienst (`cage-tty1.service` -> `jellyfin-desktop --fullscreen --tv`), kein X11, kein Desktop-Manager, kein Kodi, kein PipeWire/Avahi/nscd/oomd-Overhead.
- **Konfigurations-Hoheit:** Sämtliche Host-Dateien liegen ausschließlich unter `5-medinix-core/host-examples/s740/` (`local.nix` und `hardware-configuration.nix` bleiben gitignored). `/etc/nixos/` auf dem Zielgerät bleibt leer.

## 2. Netzwerk-Invarianten (`WiFi-First > LAN-Debug`)
- **Primärweg:** WLAN (`rtl8xxxu`, USB `0bda:8179`) mit Route-Metrik `100` und `RequiredForOnline = "routable"`.
- **Debug-Fallback:** Onboard-LAN (`eno1`) mit Route-Metrik `1024` und `RequiredForOnline = "no"` (darf den Boot ohne Kabel niemals blockieren).
- **Stabilität:**
  - `networking.useDHCP = false` (ausschließlich `systemd-networkd`, kein `dhcpcd`).
  - USB-Autosuspend für `0bda:8179` per udev gesperrt (`power/control="on"`).
  - WLAN-Powersave deaktiviert (`iw set power_save off`).
  - Selbstheilender WiFi-Watchdog (`90s`-Intervall): Stuft von Dienst-Neustart (`wpa_supplicant` + `networkd`) auf maximal einen Reboot pro 30 Minuten hoch.
- **Split-DNS:** `jellyfin.m7c5.de` und `id.m7c5.de` zeigen per `networking.extraHosts` direkt auf die lokale Reverse-Proxy-IP (kein NAT-Hairpinning).

## 3. Energie & Wakeup-Verhalten
- **Idle-Ziel:** ~4,0–4,7 W (`powersave`-Governor, `nowatchdog`, `zramSwap` 50 %, SATA ALPM `med_power_with_dipm`, VA-API `iHD` Hardware-Decode für H.264/HEVC/VP9).
- **Standby-Ziel (S3 / `deep`):** ~0,8 W.
- **Remote-Wakeup:** OSMC-RF-Dongle (`2017:1688`) inkl. Parent-USB-Hub und Root-Hub dauerhaft per udev auf `power/wakeup="enabled"`.
- **S3-Resume-Pflicht:** `powerManagement.resumeCommands` setzt `power_save off` neu und startet `wpa_supplicant` + `systemd-networkd`, damit WLAN nach dem Aufwachen innerhalb weniger Sekunden steht.

## 4. Eingabe & Client-Persistenz
- **OSMC-Remote (`2017:1688`):**
  - Mouse-Subdevice per udev (`ENV{LIBINPUT_IGNORE_DEVICE}="1"`) deaktiviert, damit Wayland keinen Cursor einblendet.
  - Sondertasten (Back, Home, Info, Context-Menu, Play/Pause) über `/var/lib/medinix/jellyfin-desktop/inputmaps/osmc-remote.json` gemappt.
- **Auto-Login:** Persistentes Jellyfin-Device-Token in `/var/lib/medinix/jellyfin-desktop` (einmalig per Quick Connect autorisiert; kein Passkey/Pocket-ID-Prompt am TV).

## 5. Aussperrschutz & Deploy-Regel
- **SSH:** Port 22, `PermitRootLogin = "no"`, `PasswordAuthentication = false`, `mutableUsers = false`, Admin-User `medinix` (UID 1000, passwortloses `sudo`), mindestens 2 autorisierte SSH-Keys, abgesichert durch Compile-Time-`assertions`.
- **Deploy-Standard (NIEMALS auf dem S740 bauen, NIEMALS unkomprimierten Voll-Export nutzen):**
  ```bash
  nixos-rebuild switch --flake "path:$PWD#s740" --target-host medinix@192.168.2.164 --use-remote-sudo
  ```
