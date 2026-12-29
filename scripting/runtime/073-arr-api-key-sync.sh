#!/usr/bin/env bash
# origin: 5-medinix-core/lib/arr-factory.nix:85-131 (Inventur S073, main e0f8948; extrahiert #248 Phase 2)
# purpose: arr-API-Key aus Credential in config.xml syncen
# invocation: systemd ExecStart (arr-factory, pro App)
# contract: Env: MEDINIX_ARR_NAME, CREDENTIALS_DIRECTORY, STATE_DIRECTORY; Exit 1 bei fehlendem/ungueltigem Key
# used-by: 5-medinix-core/lib/arr-factory.nix:336
# issue: #248
# status: active
set -euo pipefail
umask 077
cred="${CREDENTIALS_DIRECTORY}/${MEDINIX_ARR_NAME}-api-key"
cfg="${STATE_DIRECTORY}/config.xml"

if [ ! -r "$cred" ]; then
  echo "arr-key-sync: credential fehlt: $cred" >&2
  exit 1
fi
key="$(cat "$cred")"
if [ -z "$key" ]; then
  echo "arr-key-sync: credential ist leer: $cred" >&2
  exit 1
fi
if [[ ! "$key" =~ ^[A-Za-z0-9]{20,32}$ ]]; then
  echo "arr-key-sync: ungueltiges Key-Format" >&2
  exit 1
fi

if [ ! -f "$cfg" ]; then
  printf '%s\n' \
    '<?xml version="1.0" encoding="utf-8"?>' \
    '<Config>' \
    "  <ApiKey>$key</ApiKey>" \
    '</Config>' > "$cfg"
  echo "arr-key-sync: $cfg mit dem versiegelten Key angelegt"
elif grep -q '<ApiKey>' "$cfg"; then
  current="$(sed -n 's:.*<ApiKey>\([^<]*\)</ApiKey>.*:\1:p' "$cfg" | head -n1)"
  if [ "$current" = "$key" ]; then
    echo "arr-key-sync: ApiKey bereits aktuell"
  else
    sed -i "s|<ApiKey>[^<]*|<ApiKey>$key|" "$cfg"
    echo "arr-key-sync: ApiKey in $cfg ersetzt"
  fi
else
  sed -i "s|</Config>|  <ApiKey>$key</ApiKey>\n</Config>|" "$cfg"
  echo "arr-key-sync: ApiKey in $cfg eingefuegt"
fi
chmod 0600 "$cfg"
