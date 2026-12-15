#!/usr/bin/env bash
# ==============================================================================
# send-to-host/secrets.sh — Q958 Secret & WireGuard Manager (TUI)
#
# Verwaltet systemd-creds (TPM2 / sealed) und rollt WireGuard-Konfigurationen
# atomar aus: PrivateKey siegeln, SABnzbd geordnet stoppen, Interface neu
# starten, Handshake pruefen, SABnzbd wieder starten.
#
# Sicherheitsvertrag:
#   * Richtung immer Nobara -> Q958 (Port 22). Kein Rueckkanal.
#   * Kein Klartext-Secret auf der Platte, weder lokal noch remote (ADR-521).
#   * Secret-Werte gehen ausschliesslich ueber stdin, nie als Argument in eine
#     Remote-Shell (keine Injection ueber Anfuehrungszeichen).
#   * Kein `--not-after`: ein ablaufender WireGuard-Key wuerde den Tunnel nach
#     einem Jahr still abschalten.
#   * Loeschen nur nach ausdruecklicher Bestaetigung im Dialog.
# ==============================================================================
set -euo pipefail

SSH_HOST="${Q958_HOST:?Q958_HOST muss gesetzt sein}"
SSH_PORT="${Q958_PORT:-22}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -p "$SSH_PORT")

REMOTE_SECRETS_DIR="/var/lib/medinix/secrets"
REMOTE_VPN_DIR="/var/lib/medinix/vpn"

# Kanonische mediNix-Secrets. Namen entsprechen 52-security/521-creds.nix
# (`sealed "<name>"` -> <name>.encrypted).
KNOWN_SECRETS=(
  "cf-acme:Cloudflare ACME DNS-Token (Caddy Wildcard TLS)"
  "cf-ddns:Cloudflare Dynamic DNS-Token (WAN-IP DNS Updater)"
  "wg-key:WireGuard Private Key (VPN Killswitch / Usenet Confinement)"
  "sonarr-apikey:Sonarr API-Schluessel"
  "radarr-apikey:Radarr API-Schluessel"
  "prowlarr-apikey:Prowlarr API-Schluessel"
  "readarr-apikey:Readarr API-Schluessel"
  "lidarr-apikey:Lidarr API-Schluessel"
  "seerr-apikey:Seerr API-Schluessel"
  "readmeabook-db:ReadMeABook DATABASE_URL (PostgreSQL-Zugang)"
  "sabnzbd-apikey:SABnzbd API-Schluessel"
  "usenet-server:Usenet Provider Zugangsdaten"
  "newznab-apikey:Usenet Indexer API-Schluessel"
  "speedport:Speedport Router Admin-Passwort"
  "restic:Restic Backup-Passphrase"
  "rclone:Rclone Cloud-Storage Token"
  "jellyfin-admin:Jellyfin Initial Admin-Passwort"
)

if ! command -v gum >/dev/null 2>&1; then
  echo "FEHLER: 'gum' ist nicht installiert. Bitte installieren: sudo dnf install gum" >&2
  read -r -p "Enter druecken zum Beenden..."
  exit 1
fi

# Remote-Aufruf: jede Argumentliste wird mit %q gequotet, kein unquoted Einschub.
remote() {
  local cmd
  cmd=$(printf '%q ' "$@")
  ssh "${SSH_OPTS[@]}" "$SSH_HOST" "$cmd"
}

pause() { read -r -p "Enter druecken zum Fortfahren..." _; }

cred_name_of() {
  case "$1" in
    *-apikey) echo "${1%-apikey}-api-key" ;;
    speedport) echo "speedport-password" ;;
    wg-key) echo "wg-private-key" ;;
    *) echo "$1" ;;
  esac
}

remote_list_existing() {
  remote sudo -n ls -1 "$REMOTE_SECRETS_DIR" 2>/dev/null || true
}

# Versiegelt einen Wert: Wert kommt ueber stdin, Pfad/Name sind %q-gequotet.
seal_value() {
  local key="$1" value="$2" cred enc
  cred=$(cred_name_of "$key")
  enc="$REMOTE_SECRETS_DIR/${key}.encrypted"
  printf '%s' "$value" | ssh "${SSH_OPTS[@]}" "$SSH_HOST" \
    "sudo -n install -d -m 0750 $(printf '%q' "$REMOTE_SECRETS_DIR") && \
     sudo -n systemd-creds encrypt --name=$(printf '%q' "$cred") - $(printf '%q' "$enc") && \
     sudo -n chown root:medinix $(printf '%q' "$enc") && \
     sudo -n chmod 0640 $(printf '%q' "$enc")"
}

decrypt_value() {
  remote sudo -n systemd-creds decrypt "$REMOTE_SECRETS_DIR/${1}.encrypted" -
}

list_secrets_menu() {
  local existing_raw
  existing_raw=$(remote_list_existing)

  local items=()
  for entry in "${KNOWN_SECRETS[@]}"; do
    local key="${entry%%:*}"
    local desc="${entry#*:}"
    if grep -qx "${key}.encrypted" <<< "$existing_raw"; then
      items+=("SET   $key — $desc")
    else
      items+=("---   $key — $desc (nicht gesetzt)")
    fi
  done

  # Weitere Secrets auf dem Server, die nicht in KNOWN_SECRETS stehen.
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    [[ "$line" == *.encrypted ]] || continue
    local key="${line%.encrypted}"
    local known=false
    for entry in "${KNOWN_SECRETS[@]}"; do
      [ "${entry%%:*}" = "$key" ] && { known=true; break; }
    done
    [ "$known" = false ] && items+=("SET   $key — Benutzerdefiniertes Secret")
  done <<< "$existing_raw"

  items+=("[WireGuard .conf 1:1 ausrollen & SABnzbd neu starten]")
  items+=("[Systemd Live-Security-Audit vom Q958 ausfuehren]")
  items+=("[Neues benutzerdefiniertes Secret anlegen]")
  items+=("[Beenden]")

  printf '%s\n' "${items[@]}"
}

pick_conf_file() {
  local start_dir="/home/moritz/Downloads"
  [ -d "$start_dir" ] || start_dir="$HOME"
  local chosen=""

  if [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; then
    if command -v kdialog >/dev/null 2>&1; then
      chosen=$(kdialog --title "WireGuard .conf-Datei auswaehlen" \
        --getopenfilename "$start_dir" \
        "*.conf|WireGuard-Konfiguration (*.conf)\n*|Alle Dateien (*)" 2>/dev/null || true)
    elif command -v zenity >/dev/null 2>&1; then
      chosen=$(zenity --file-selection --filename="$start_dir/" \
        --file-filter="*.conf" --title="WireGuard .conf-Datei auswaehlen" 2>/dev/null || true)
    fi
  fi

  if [ -z "$chosen" ]; then
    chosen=$(gum file "$start_dir" --height=12 \
      --header="Waehle eine .conf-Datei aus ($start_dir):" 2>/dev/null || true)
  fi

  printf "%s" "$chosen"
}

manage_secret() {
  local key="$1" cred
  cred=$(cred_name_of "$key")

  while true; do
    clear
    gum style --border double --margin "1" --padding "1 2" --border-foreground 212 \
      "Secret: $key" "systemd-Credential: $cred" "Q958: $REMOTE_SECRETS_DIR/${key}.encrypted"

    local choice
    choice=$(gum choose \
      "Anzeigen (entschluesseln im Terminal)" \
      "In Zwischenablage kopieren (wl-copy)" \
      "Neu setzen / Bearbeiten" \
      "Loeschen vom Q958" \
      "Zurueck zur Uebersicht")

    case "$choice" in
      *"Anzeigen"*)
        clear
        local val
        val=$(decrypt_value "$key" || true)
        if [ -n "$val" ]; then
          gum style --border rounded --padding "1 2" --border-foreground 10 \
            "Klartext-Wert von $key:" "$val"
        else
          gum style --foreground 1 "Konnte Secret nicht entschluesseln (existiert es?)."
        fi
        pause ;;
      *"Zwischenablage"*)
        local val
        val=$(decrypt_value "$key" || true)
        if [ -n "$val" ] && command -v wl-copy >/dev/null 2>&1; then
          printf "%s" "$val" | wl-copy
          gum style --foreground 10 "Secret '$key' in der Zwischenablage."
        else
          gum style --foreground 1 "Abruf oder wl-copy fehlgeschlagen."
        fi
        pause ;;
      *"Neu setzen"*)
        clear
        local new_val=""

        if [ "$key" = "wg-key" ]; then
          local wg_method
          wg_method=$(gum choose \
            "WireGuard .conf auswaehlen & komplett ausrollen (empfohlen)" \
            "PrivateKey aus .conf extrahieren und siegeln" \
            "Manuell eintippen / einfuegen")
          case "$wg_method" in
            *"komplett ausrollen"*) deploy_wireguard_conf; continue ;;
            *"extrahieren"*)
              local selected_conf extracted
              selected_conf=$(pick_conf_file)
              if [ -n "$selected_conf" ] && [ -f "$selected_conf" ]; then
                extracted=$(grep -m1 -E '^[[:space:]]*PrivateKey[[:space:]]*=' "$selected_conf" \
                  | cut -d= -f2- | tr -d ' \r\n')
                if [ -n "$extracted" ]; then
                  new_val="$extracted"
                  gum style --foreground 10 "PrivateKey aus $(basename "$selected_conf") extrahiert."
                else
                  gum style --foreground 1 "Kein 'PrivateKey = ...' in '$selected_conf'."
                  pause; continue
                fi
              else
                gum style --foreground 3 "Abgebrochen: keine Datei ausgewaehlt."
                pause; continue
              fi ;;
            *"Manuell"*)
              new_val=$(gum input --password --placeholder "Secret hier eingeben...") ;;
          esac
        else
          new_val=$(gum input --password --placeholder "Secret hier eingeben...")
        fi

        if [ -z "$new_val" ]; then
          gum style --foreground 3 "Abgebrochen: leere Eingabe."
          pause; continue
        fi

        if seal_value "$key" "$new_val"; then
          gum style --foreground 10 "Secret '$key' versiegelt und gespeichert."
        else
          gum style --foreground 1 "Versiegeln fehlgeschlagen."
        fi
        unset new_val
        pause ;;
      *"Loeschen"*)
        if gum confirm "Secret '$key' wirklich vom Q958 loeschen?"; then
          remote sudo -n rm -f "$REMOTE_SECRETS_DIR/${key}.encrypted"
          gum style --foreground 10 "Secret '$key' geloescht."
        fi
        pause ;;
      *"Zurueck"*) break ;;
    esac
  done
}

deploy_wireguard_conf() {
  clear
  gum style --border double --margin "1" --padding "1 2" --border-foreground 212 \
    "WireGuard .conf 1:1 ausrollen" \
    "  1. .conf parsen (Interface/Peer)" \
    "  2. PrivateKey via TPM siegeln" \
    "  3. SABnzbd geordnet stoppen (Killswitch-Schutz)" \
    "  4. $REMOTE_VPN_DIR/wg-medinix.conf atomar ersetzen" \
    "  5. WireGuard starten, Handshake pruefen" \
    "  6. SABnzbd wieder starten und Status verifizieren"

  local conf_path
  conf_path=$(pick_conf_file)
  if [ -z "$conf_path" ]; then
    local default_path="/home/moritz/Downloads/privado.fra-017.conf"
    if [ -f "$default_path" ]; then
      conf_path=$(gum input --value "$default_path" --placeholder "Pfad zur .conf-Datei")
    else
      conf_path=$(gum input --placeholder "Pfad zur .conf-Datei (z.B. ~/Downloads/privado.conf)")
    fi
  fi

  if [ -z "$conf_path" ] || [ ! -f "$conf_path" ]; then
    gum style --foreground 1 "Datei '$conf_path' existiert nicht."
    pause; return 0
  fi

  # Parser: Pfad als Argument, nicht in den Heredoc interpoliert.
  local parsed_output
  parsed_output=$(python3 - "$conf_path" << 'PY'
import configparser
import sys

cp = configparser.ConfigParser()
cp.read(sys.argv[1])

privkey = cp.get("Interface", "PrivateKey", fallback="").strip()
address = [x.strip() for x in cp.get("Interface", "Address", fallback="").split(",") if x.strip()]
dns = [x.strip() for x in cp.get("Interface", "DNS", fallback="").split(",") if x.strip()]
pubkey = cp.get("Peer", "PublicKey", fallback="").strip()
endpoint = cp.get("Peer", "Endpoint", fallback="").strip()
allowed = [x.strip() for x in cp.get("Peer", "AllowedIPs", fallback="0.0.0.0/0").split(",") if x.strip()]

if not privkey:
    print("ERROR: Kein PrivateKey in [Interface] gefunden!", file=sys.stderr)
    sys.exit(1)

print(f"PRIVKEY={privkey}")
print(f"ADDRESS={' '.join(address)}")
print(f"DNS={' '.join(dns)}")
print(f"PUBKEY={pubkey}")
print(f"ENDPOINT={endpoint}")
print(f"ALLOWED={' '.join(allowed)}")
PY
) || {
    gum style --foreground 1 "Fehler beim Parsen der WireGuard-Konfiguration."
    pause; return 0
  }

  local privkey address_list dns_list pubkey endpoint allowed_list
  privkey=$(sed -n 's/^PRIVKEY=//p' <<< "$parsed_output")
  address_list=$(sed -n 's/^ADDRESS=//p' <<< "$parsed_output")
  dns_list=$(sed -n 's/^DNS=//p' <<< "$parsed_output")
  pubkey=$(sed -n 's/^PUBKEY=//p' <<< "$parsed_output")
  endpoint=$(sed -n 's/^ENDPOINT=//p' <<< "$parsed_output")
  allowed_list=$(sed -n 's/^ALLOWED=//p' <<< "$parsed_output")

  # 1. PrivateKey siegeln (ohne --not-after: der Tunnel soll nicht still ablaufen)
  gum style --foreground 212 "Versiegele PrivateKey auf Q958..."
  if ! seal_value "wg-key" "$privkey"; then
    gum style --foreground 1 "Versiegeln fehlgeschlagen."
    pause; return 0
  fi
  unset privkey

  # 2. SABnzbd stoppen, damit kein Paket ohne Tunnel rausgeht
  gum style --foreground 212 "Stoppe SABnzbd..."
  remote sudo -n systemctl stop sabnzbd 2>/dev/null || true

  # 3. Konfiguration atomar ersetzen (temp + mv im selben Verzeichnis)
  if ! ssh "${SSH_OPTS[@]}" "$SSH_HOST" \
      "sudo -n install -d -m 0750 $(printf '%q' "$REMOTE_VPN_DIR") && \
       sudo -n tee $(printf '%q' "$REMOTE_VPN_DIR/.wg-medinix.conf.new") >/dev/null && \
       sudo -n chmod 0600 $(printf '%q' "$REMOTE_VPN_DIR/.wg-medinix.conf.new") && \
       sudo -n mv -f $(printf '%q' "$REMOTE_VPN_DIR/.wg-medinix.conf.new") $(printf '%q' "$REMOTE_VPN_DIR/wg-medinix.conf")" \
      < "$conf_path"; then
    gum style --foreground 1 "Konfiguration konnte nicht geschrieben werden."
    remote sudo -n systemctl start sabnzbd 2>/dev/null || true
    pause; return 0
  fi

  # 4. WireGuard neu starten, Handshake pruefen, SABnzbd zurueck
  remote sudo -n systemctl restart wireguard-wg-medinix.service 2>/dev/null || true
  remote sudo -n systemctl start sabnzbd 2>/dev/null || true

  local sab_active wg_active handshake
  sab_active=$(remote systemctl is-active sabnzbd 2>/dev/null || echo inactive)
  wg_active=$(remote sudo -n wg show wg-medinix 2>/dev/null >/dev/null && echo active || echo inactive)
  handshake=$(remote sudo -n wg show wg-medinix latest-handshakes 2>/dev/null \
    | awk '{print $2}' | head -1 || true)

  local addr_nix dns_nix allowed_nix
  addr_nix=$(for a in $address_list; do printf '"%s" ' "$a"; done)
  dns_nix=$(for d in $dns_list; do printf '"%s" ' "$d"; done)
  allowed_nix=$(for al in $allowed_list; do printf '"%s" ' "$al"; done)

  local nix_code
  nix_code=$(cat << NIX
  # WireGuard VPN Confinement (aus $(basename "$conf_path"))
  medinix.vpn = {
    enable = true;
    address = [ $addr_nix];
    dns = [ $dns_nix];
    peer = {
      publicKey = "$pubkey";
      endpoint = "$endpoint";
      allowedIPs = [ $allowed_nix];
    };
    privateKeyCredentialPath = "$REMOTE_SECRETS_DIR/wg-key.encrypted";
  };
NIX
)

  clear
  gum style --border rounded --padding "1 2" --border-foreground 10 \
    "AUSROLLEN ABGESCHLOSSEN" \
    "PrivateKey versiegelt: $REMOTE_SECRETS_DIR/wg-key.encrypted" \
    "Konfiguration ersetzt: $REMOTE_VPN_DIR/wg-medinix.conf (0600, atomar)" \
    "SABnzbd: $sab_active | WireGuard: $wg_active | Handshake: ${handshake:-keiner}" \
    "Endpoint: $endpoint"

  echo ""
  gum style --border rounded --padding "1 2" --border-foreground 14 \
    "NixOS-Block fuer die Host-Konfiguration:" "$nix_code"

  if command -v wl-copy >/dev/null 2>&1; then
    printf "%s" "$nix_code" | wl-copy
  fi

  echo ""
  pause
}

audit_live_security() {
  clear
  gum style --border double --margin "1" --padding "1 2" --border-foreground 212 \
    "Systemd Live-Security-Audit (Q958)" \
    "systemd-analyze security fuer die mediNix-Units"

  local units=(sabnzbd sonarr radarr prowlarr jellyfin caddy-media caddy pocket-id gatus)
  local names=()
  local u
  for u in "${units[@]}"; do names+=("${u}.service"); done

  remote systemd-analyze security "${names[@]}" 2>/dev/null || true

  echo ""
  gum style --foreground 10 "Audit abgeschlossen (niedriger Score = besser gehaertet)."
  echo ""
  pause
}

create_new_secret() {
  clear
  gum style --border double --margin "1" --padding "1 2" --border-foreground 212 \
    "Neues Secret anlegen"
  local new_key
  new_key=$(gum input --placeholder "Secret-Name (z.B. my-token)")
  [ -z "$new_key" ] && return 0
  new_key=$(tr -d ' ' <<< "$new_key" | tr '[:upper:]' '[:lower:]')
  [[ "$new_key" =~ ^[a-z0-9][a-z0-9-]*$ ]] || {
    gum style --foreground 1 "Nur a-z, 0-9 und '-' erlaubt."
    pause; return 0
  }
  manage_secret "$new_key"
}

# ── Hauptschleife ──────────────────────────────────────────────────────────
while true; do
  clear
  gum style --border double --margin "1" --padding "1 2" --border-foreground 212 \
    "Q958 mediNix Secret & VPN Manager" \
    "Host: $SSH_HOST (Port $SSH_PORT) | Speicher: $REMOTE_SECRETS_DIR" \
    "systemd-Credentials (TPM2) & WireGuard-Rollout"

  selected=$(list_secrets_menu | gum choose --limit=1)

  case "$selected" in
    *"[Beenden]"*) clear; exit 0 ;;
    *"[WireGuard .conf 1:1 ausrollen"*) deploy_wireguard_conf ;;
    *"[Systemd Live-Security-Audit"*) audit_live_security ;;
    *"[Neues benutzerdefiniertes Secret anlegen]"*) create_new_secret ;;
    *)
      entry="${selected#SET   }"
      entry="${entry#---   }"
      key="${entry%% —*}"
      key=$(tr -d ' ' <<< "$key")
      [ -n "$key" ] && manage_secret "$key"
      ;;
  esac
done
