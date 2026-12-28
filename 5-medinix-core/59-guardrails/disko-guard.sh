#!/usr/bin/env bash
# mediNix Agent-Guard (#48): destructive disko actions need an explicit
# human override. Dry-run/help/version remain allowed for safe inspection.
set -euo pipefail
real="${MEDINIX_REAL_DISKO:?MEDINIX_REAL_DISKO fehlt}"
allow_dry=false
for arg in "$@"; do
  case "$arg" in
    --dry-run|--help|-h|--version) allow_dry=true ;;
  esac
done
if [ "$allow_dry" != true ] && [ "${MEDINIX_ALLOW_DISKO_DESTROY:-0}" != "1" ]; then
  echo "FAIL: disko-Aufruf ohne --dry-run blockiert (Agenten-Guard #48)." >&2
  echo "Nur Dry-Run ist erlaubt; destruktiv nur mit MEDINIX_ALLOW_DISKO_DESTROY=1 durch Menschen." >&2
  exit 126
fi
exec "$real" "$@"
