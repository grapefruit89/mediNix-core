#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/576-backup.nix:142-154 (Inventur S058, main e0f8948; extrahiert #248 Phase 2)
# purpose: Backup-Healthcheck-Ping (fail-closed)
# invocation: systemd ExecStart
# contract: Env: MEDINIX_HEALTHCHECK_URL
# used-by: 5-medinix-core/57-maintenance/576-backup.nix:350 (ExecStart)
# issue: #248
# status: active
set -euo pipefail
# Fail-Closed: kein `|| true`. Ein stummer Ping ist derselbe Fehler wie
# ein fehlendes Backup.
echo "mediNix-backup: reporting successful run to the dead-man switch..."
curl --fail --silent --show-error --max-time 10 \
  --retry 3 --retry-delay 5 --retry-all-errors \
  -X POST "$MEDINIX_HEALTHCHECK_URL" > /dev/null
echo "mediNix-backup: liveness reported."
