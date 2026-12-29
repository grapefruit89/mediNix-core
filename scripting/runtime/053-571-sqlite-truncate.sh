#!/usr/bin/env bash
# origin: 5-medinix-core/57-maintenance/571-sqlite-wal.nix:42-92 (Inventur S053, main e0f8948; extrahiert #248 Phase 2)
# purpose: SQLite-WAL-Truncate aller Services
# invocation: systemd ExecStart + Timer
# contract: Env: MEDINIX_SERVICE_ENTRIES (Zeilenliste), MEDINIX_SQLITE
# used-by: 5-medinix-core/57-maintenance/571-sqlite-wal.nix:116 (ExecStart); Unit: systemd.timers.mediNix-sqlite-truncate = {
# issue: #248
# status: active
set -euo pipefail
SERVICE_ENTRIES="$MEDINIX_SERVICE_ENTRIES"
while read -r unit dir owner; do
  [ -d "$dir" ] || continue
  [ -n "$owner" ] || continue

  # Collect database files
  mapfile -d $'\0' dbs < <(find "$dir" -name '*.db' -type f -print0 2>/dev/null)
  [ "${#dbs[@]}" -gt 0 ] || continue

  # Lifecycle coupling: safely stop the writer before heavy checkpoint/analyze
  WAS_ACTIVE=0
  if systemctl is-active --quiet "$unit"; then
    WAS_ACTIVE=1
    echo "SQLite maintenance: stopping $unit for safe checkpoint..."
    systemctl stop "$unit" || true
  fi

  for db in "${dbs[@]}"; do
    [ -f "$db" ] || continue
    echo "SQLite optimize: maintaining $db"
    "$MEDINIX_SQLITE"/bin/sqlite3 "$db" "
      PRAGMA busy_timeout=10000;
      PRAGMA journal_mode=WAL;
      PRAGMA synchronous=NORMAL;
      PRAGMA wal_checkpoint(TRUNCATE);
      PRAGMA optimize;
      PRAGMA ANALYZE;
    " || echo "Warning: sqlite optimization failed on $db" >&2
  done

  # Restore ownership so service can write to its WAL/SHM
  chown -R "$owner" "$dir" 2>/dev/null || true

  # Restart service if it was running before
  if [ "$WAS_ACTIVE" -eq 1 ]; then
    echo "SQLite maintenance: restarting $unit..."
    systemctl start "$unit" || true
  fi
done <<< "$SERVICE_ENTRIES"
echo "SQLite TRUNCATE + optimize done"
