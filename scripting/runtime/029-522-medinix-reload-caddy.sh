#!/usr/bin/env bash
# origin: 5-medinix-core/52-security/522-deploy-lockdown.nix:144-158 (Inventur S029, main e0f8948; extrahiert #248 Phase 2)
# purpose: Caddy-Reload nach Deploy
# invocation: CLI/systemd
# contract: Env: keine Nix-Werte
# used-by: 5-medinix-core/52-security/522-deploy-lockdown.nix:192
# issue: #248
# status: active
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then
  echo "FATAL: medinix-reload-caddy muss als root laufen." >&2
  exit 1
fi
if /run/current-system/sw/bin/systemctl is-active --quiet caddy-media.service; then
  exec /run/current-system/sw/bin/systemctl reload caddy-media.service
elif /run/current-system/sw/bin/systemctl is-active --quiet caddy.service; then
  exec /run/current-system/sw/bin/systemctl reload caddy.service
else
  echo "FATAL: weder caddy-media.service noch caddy.service aktiv; Reload nicht moeglich." >&2
  exit 1
fi
