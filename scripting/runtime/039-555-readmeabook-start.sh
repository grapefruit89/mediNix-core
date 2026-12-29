#!/usr/bin/env bash
# origin: 5-medinix-core/55-core/555-readmeabook.nix:74-88 (Inventur S039, main e0f8948; extrahiert #248 Phase 2)
# purpose: ReadMeABook-Start-Wrapper (Credentials -> Env, exec)
# invocation: systemd ExecStart (mkStart name exec)
# contract: Env: MEDINIX_EXEC, CREDENTIALS_DIRECTORY; Args: $@ an exec durchgereicht
# used-by: 5-medinix-core/55-core/555-readmeabook.nix:74 (im Modul definiert; kein separater Verweis gefunden)
# issue: #248
# status: active
set -euo pipefail
cred_dir="${CREDENTIALS_DIRECTORY:-}"
if [ -n "$cred_dir" ] && [ -r "$cred_dir/readmeabook-database-url" ]; then
  db_url="$(${MEDINIX_COREUTILS}/bin/cat "$cred_dir/readmeabook-database-url")"
  db_url="${db_url#DATABASE_URL=}"
  export DATABASE_URL="$db_url"
fi
if [ -n "$cred_dir" ] && [ -r "$cred_dir/readmeabook-config-encryption-key" ]; then
  enc_key="$(${MEDINIX_COREUTILS}/bin/cat "$cred_dir/readmeabook-config-encryption-key")"
  enc_key="${enc_key#CONFIG_ENCRYPTION_KEY=}"
  export CONFIG_ENCRYPTION_KEY="$enc_key"
fi
exec "$MEDINIX_EXEC" "$@"
