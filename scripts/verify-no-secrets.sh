#!/usr/bin/env bash
# Pre-commit / pre-push: Keine Secrets oder Private-Keys im Git-Index
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FAIL=0

if git rev-parse --git-dir >/dev/null 2>&1; then
  # 1. Regex-Scan auf gängige Secret-Formate in getrackten Dateien
  # Ausgenommen: Dokumentation, Beispiele, Baseline- und Test-Dateien
  if git grep -E 'passwordHash\s*=\s*"\$[a-zA-Z0-9]|privateKey\s*=\s*"[A-Za-z0-9+/]{40,}="|BEGIN\s+(RSA|OPENSSH|EC|PRIVATE)\s+KEY' \
    -- ':!*.example' ':!docs/*' ':!Batches/*' ':!scripts/verify-no-secrets.sh' 2>/dev/null; then
    echo "FAIL: Ungeschützte Secrets / Private Keys in getrackten Dateien gefunden!"
    FAIL=1
  fi
fi

# 2. Sperre für versehentlich getrackte lokale Credential- oder Key-Dateien
for f in secrets.env wg-medinix.conf .sops.yaml id_ed25519 id_rsa; do
  if git ls-files --error-unmatch "$f" >/dev/null 2>&1; then
    echo "FAIL: $f ist getrackt (muss zwingend gitignored bleiben)!"
    FAIL=1
  fi
done

if [ "$FAIL" -eq 0 ]; then
  echo "OK: Keine Secrets im Git-Index gefunden."
fi
exit "$FAIL"
