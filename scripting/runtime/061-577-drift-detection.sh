#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/577-hygiene.nix:59-104 (Inventur S061, main e0f8948; extrahiert #248 Phase 2)
# purpose: Drift-Detection (GID/Secrets-Pfade/ntfy)
# invocation: systemd script=
# contract: Env: MEDINIX_DRIFT_NTFY, MEDINIX_NTFY_UDS_PATH, MEDINIX_SHARED_GID, MEDINIX_MEDIA_ROOT, MEDINIX_*_FILE (nur Pfade)
# used-by: 5-medinix-core/57-maintenance/577-hygiene.nix:196 (script=)
# issue: #248
# status: active
set -euo pipefail
NTFY="${MEDINIX_DRIFT_NTFY}"
NTFY_SOCK="${MEDINIX_NTFY_UDS_PATH}"

# 1. All state dirs must belong to GID 5000 (media)
find /var/lib -maxdepth 1 -name "*-5[0-9][0-9][0-9]" -type d 2>/dev/null | \
while read -r dir; do
  gid=$(stat -c %g "$dir")
  if [ "$gid" != "${MEDINIX_SHARED_GID}" ]; then
    curl -s --unix-socket "$NTFY_SOCK" -d "DRIFT: $dir has GID $gid instead of ${MEDINIX_SHARED_GID} (media)" "$NTFY" || true
  fi
done

# 2. Tier-C (Media HDD) mounted?
MEDIA_ROOT="${MEDINIX_MEDIA_ROOT}"
if [ -n "$MEDIA_ROOT" ] && ! mountpoint -q "$MEDIA_ROOT" 2>/dev/null; then
  curl -s --unix-socket "$NTFY_SOCK" -d "CRITICAL: Tier-C ($MEDIA_ROOT) not mounted!" "$NTFY" || true
fi

# 3. Tier-B (Downloads-SSD) mounted?
DOWNLOADS="$MEDIA_ROOT/downloads"
if [ -d "$DOWNLOADS" ] && ! mountpoint -q "$DOWNLOADS" 2>/dev/null; then
  curl -s --unix-socket "$NTFY_SOCK" -d "WARNING: Tier-B ($DOWNLOADS) not mounted!" "$NTFY" || true
fi

# 4. Configured secret files present + not empty (DO NOT log content)
for sec in "${MEDINIX_SABNZBD_API_KEY_FILE}" \
           "${MEDINIX_PROWLARR_API_KEY_FILE}" \
           "${MEDINIX_JELLYFIN_ADMIN_PASSWORD_FILE}" \
           "${MEDINIX_NAVIDROME_OIDC_FILE}"; do
  if [ -n "$sec" ] && { [ ! -f "$sec" ] || [ ! -s "$sec" ]; }; then
    curl -s --unix-socket "$NTFY_SOCK" -d "DRIFT: Secret missing/empty: $sec" "$NTFY" || true
  fi
done

echo "Drift-Detection OK"
