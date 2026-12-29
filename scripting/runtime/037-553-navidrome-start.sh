#!/usr/bin/env bash
# origin: 5-medinix-core/55-core/553-navidrome.nix:208-218 (Inventur S037, main e0f8948; extrahiert #248 Phase 2)
# purpose: Navidrome-Start-Wrapper (Credential -> Env)
# invocation: systemd ExecStart
# contract: Env: MEDINIX_PACKAGE, MEDINIX_STATE_DIR, CREDENTIALS_DIRECTORY
# used-by: 5-medinix-core/55-core/553-navidrome.nix:203 (ExecStart); Unit: rw = lib.toList (config.systemd.services.navidrome.serviceConfig.ReadWritePaths or [ ]);
# issue: #248
# status: active
set -euo pipefail
if [ -f "${CREDENTIALS_DIRECTORY:-}/nd-admin-pw" ]; then
  pw="$(cat "$CREDENTIALS_DIRECTORY/nd-admin-pw")"
  case "$pw" in
    ND_ADMIN_PASSWORD=*) pw="${pw#ND_ADMIN_PASSWORD=}" ;;
  esac
  export ND_DEVAUTOCREATEADMINPASSWORD="$pw"
fi
exec "$MEDINIX_PACKAGE"/bin/navidrome --configfile "$MEDINIX_STATE_DIR"/navidrome.toml
