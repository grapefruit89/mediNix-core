#!/usr/bin/env bash
# origin: 5-medinix-core/52-security/522-deploy-lockdown.nix:26-92 (Inventur S027, main e0f8948; extrahiert #248 Phase 2)
# purpose: Deploy-Aktivierung mit Signaturpruefung + Deadman
# invocation: CLI/systemd (root, 1 Arg: System-Store-Pfad)
# contract: Env: MEDINIX_KEY_NAME, MEDINIX_PUBLIC_KEY, MEDINIX_COREUTILS, MEDINIX_JQ; Exit 1/2 wie bisher
# used-by: 5-medinix-core/52-security/522-deploy-lockdown.nix:190
# issue: #248
# status: active
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then
  echo "FATAL: medinix-activate muss als root laufen." >&2
  exit 1
fi
if [ "$#" -ne 1 ]; then
  echo "FATAL: Aufruf: medinix-activate /nix/store/<hash>-nixos-system-..." >&2
  exit 1
fi
drv="$1"
if [[ ! "$drv" =~ ^/nix/store/[a-z0-9]{32}-nixos-system-[A-Za-z0-9._-]+$ ]] || [[ ! -x "$drv/bin/switch-to-configuration" ]]; then
  echo "FATAL: Ungueltiger System-Store-Pfad: $drv" >&2
  exit 1
fi

# Inhaltsintegritaet der gesamten Closure pruefen. Trust wird separat geprueft:
# nix store verify vertraut auch lokal hinzugefuegten/content-addressed Pfaden.
# Ausgabe erst bei Fehler zeigen, damit der Deploy-Log nicht mit jeder
# geprueften Store-Pfad-Zeile ueberflutet wird.
if ! verify_out="$(/run/current-system/sw/bin/nix --extra-experimental-features 'nix-command flakes' \
  store verify --recursive --no-trust "$drv" 2>&1)"; then
  echo "FATAL: Closure-Integritaetspruefung fehlgeschlagen." >&2
  printf '%s\n' "$verify_out" | "$MEDINIX_COREUTILS"/bin/tail -n 30 >&2
  exit 1
fi
# Content-addressed Pfade gelten bei nix store verify als vertrauenswuerdig;
# deshalb zusaetzlich ca == null und Namenspraefix der Signatur pruefen.
sig_json="$(/run/current-system/sw/bin/nix --extra-experimental-features 'nix-command flakes' \
  path-info --json --json-format 2 --sigs "$drv")"
if ! printf '%s' "$sig_json" | "$MEDINIX_JQ"/bin/jq -e --arg key "$MEDINIX_KEY_NAME_COLON" '
  (.info // {}) as $paths
  | ($paths | length) == 1
  and ([ $paths[] | select(.ca != null) ] | length) == 0
  and ([ $paths[] | .signatures[]? | select(startswith($key)) ] | length) > 0
' >/dev/null; then
  echo "FATAL: Signatur ${MEDINIX_KEY_NAME} fuer den Systempfad fehlt oder Pfad ist content-addressed." >&2
  exit 2
fi
# Die Signatur des Top-Level-Systempfads bindet dessen Referenz-Closure.
if ! /run/current-system/sw/bin/nix --extra-experimental-features 'nix-command flakes' \
  store verify --sigs-needed 1 \
  --trusted-public-keys "$MEDINIX_PUBLIC_KEY" "$drv" >/dev/null; then
  echo "FATAL: Kryptografische Signatur ${MEDINIX_KEY_NAME} fuer den Systempfad ungueltig." >&2
  exit 2
fi

old_sys="$(/run/current-system/sw/bin/readlink -f /run/current-system)"
if [[ ! "$old_sys" =~ ^/nix/store/[a-z0-9]{32}-nixos-system-[A-Za-z0-9._-]+$ ]] || [[ ! -x "$old_sys/bin/switch-to-configuration" ]]; then
  echo "FATAL: Alte Systemgeneration ungueltig: $old_sys" >&2
  exit 1
fi

/run/current-system/sw/bin/systemctl stop medinix-deadman.timer medinix-deadman.service 2>/dev/null || true
/run/current-system/sw/bin/systemctl reset-failed medinix-deadman.timer medinix-deadman.service 2>/dev/null || true
rollback="/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set '$old_sys' && '$old_sys/bin/switch-to-configuration' switch"
/run/current-system/sw/bin/systemd-run \
  --unit=medinix-deadman \
  --on-active=4m \
  --timer-property=AccuracySec=5s \
  /bin/sh -c "$rollback"

/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set "$drv"
exec "$drv/bin/switch-to-configuration" switch
