#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/509-installer.nix:73-101 (main e0f8948, extrahiert #244)
# purpose: Nicht-geheime Onboarding-Schritte ausgeben (Binary medinix-onboard-guide)
# invocation: medinix-install-Menuepunkt 4 und Abschluss-Checkliste; keine Argumente
# contract: Args: keine (ignoriert). Env: keine. Exit: 0 (cat). State: nur stdout. Secrets: keine (Text warnt ausdruecklich davor)
# used-by: 509-installer-install.sh via MEDINIX_INSTALL_ONBOARD_GUIDE_BIN; environment.systemPackages
# issue: #244 (Scripting-Umbau #248)
# status: active
cat <<'GUIDEEOF'
mediNix Onboarding (nicht-geheime Schritte)

1. Host-Modul im privaten Host-Repo anlegen:
   hosts/<name>/default.nix, hardware-configuration.nix, disko.nix
2. Host-Daten im privaten Inventar pflegen (Workstation):
   im privaten mediNix-hosts-Repo: `nix run .#onboard`
   -> Schritt-fuer-Schritt-TUI fuer Rolle, Tier, Hardware, Netzwerk, Deploy.
3. Falls der Host im USB-Installer erscheinen soll:
   Installer-Preset im Inventar setzen und `medinix-usb build` ausfuehren.
4. Nach der Installation per SSH pruefen:
   ssh medinix@<host-ip>
5. Secrets erst NACH dem Erstboot versiegeln:
   medinix-onboard -> "Secret nach Erstboot versiegeln"
   oder: medinix-secrets <host> seal <key> --cred-name <name>
   Der Wert wird verborgen per stdin uebertragen und mit systemd-creds
   auf dem Ziel versiegelt.

WICHTIG: Keine Tokens, Passwoerter oder privaten Schluessel auf den
USB-Stick (MEDINIX_CFG), in Git, inventory.json oder den Nix-Store legen.
Auf MEDINIX_CFG gehoeren nur nicht-geheime Werte wie Public Keys oder
WLAN-Zugangsdaten fuer den Installer.
GUIDEEOF
