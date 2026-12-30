# ---
# id: "sqlite-wal"
# kind: module
# num: 571
# title: "SQLite WAL Tuning + batch TRUNCATE/optimize"
# status: active
# anchors: ["defensive-programming", "site-reliability-engineering"]
# upstream: "intern"
# provides: ["sqlite-wal"]
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.maintenance.sqliteOptimize;
  svc = config.medinix;
  df = import ../lib/framework.nix { inherit lib; };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") (
    config.medinix.manifest or { }
  );

  # Only grab active services that have a state directory and systemd unit
  activeServices = lib.filterAttrs (
    n: s: s.stateDir != null && s.unitName != null && (svc.${n}.enable or false)
  ) services;

  # Derive (systemd unit, StateDirectory, uid:gid) triples from Registry
  serviceEntries = lib.mapAttrsToList (_n: s: {
    unit = "${s.unitName}.service";
    dir = s.stateDir;
    owner = "${toString s.uid}:${toString s.uid}"; # UPG (ADR-0000 §4): private DB gehoert uid:uid
  }) activeServices;

  serviceEntriesLines = lib.concatMapStringsSep "\n" (
    e: "${e.unit} ${e.dir} ${e.owner}"
  ) serviceEntries;

  truncateScript = pkgs.writeShellApplication {
    name = "sqlite-truncate";
    runtimeInputs = [
      pkgs.sqlite
      pkgs.findutils
      pkgs.systemd
      pkgs.coreutils
    ];
    text = ''
      set -euo pipefail
      SERVICE_ENTRIES='${serviceEntriesLines}'
      FAILED=0
      while read -r unit dir owner; do
        [ -d "$dir" ] || continue
        [ -n "$owner" ] || continue

        # Collect database files
        mapfile -d $'\0' dbs < <(find "$dir" -name '*.db' -type f -print0 2>/dev/null)
        [ "''${#dbs[@]}" -gt 0 ] || continue

        # Lifecycle coupling: safely stop the writer before heavy checkpoint/analyze
        WAS_ACTIVE=0
        if systemctl is-active --quiet "$unit"; then
          WAS_ACTIVE=1
          echo "SQLite maintenance: stopping $unit for safe checkpoint..."
          if ! systemctl stop "$unit"; then
            echo "FAIL: $unit liess sich nicht stoppen; DB wird nicht angefasst" >&2
            FAILED=1
            continue
          fi
        fi

        for db in "''${dbs[@]}"; do
          [ -f "$db" ] || continue
          echo "SQLite optimize: maintaining $db"
          ${pkgs.sqlite}/bin/sqlite3 "$db" "
            PRAGMA busy_timeout=10000;
            PRAGMA journal_mode=WAL;
            PRAGMA synchronous=NORMAL;
            PRAGMA wal_checkpoint(TRUNCATE);
            PRAGMA optimize;
            PRAGMA ANALYZE;
          " || { echo "FAIL: sqlite optimization failed on $db" >&2; FAILED=1; }
        done

        # Restore ownership so service can write to its WAL/SHM
        chown -R "$owner" "$dir" || { echo "FAIL: chown $owner $dir" >&2; FAILED=1; }

        # Restart service if it was running before
        if [ "$WAS_ACTIVE" -eq 1 ]; then
          echo "SQLite maintenance: restarting $unit..."
          systemctl start "$unit" || { echo "FAIL: $unit liess sich nicht wieder starten" >&2; FAILED=1; }
        fi
      done <<< "$SERVICE_ENTRIES"
      if [ "$FAILED" -ne 0 ]; then
        echo "FAIL: SQLite-Wartung mit Fehlern beendet" >&2
        exit 1
      fi
      echo "SQLite TRUNCATE + optimize done"
    '';
  };
in
lib.mkIf (svc.enable && cfg.enable) {
  # PASSIVE-Checkpoints erledigt SQLite im WAL-Modus automatisch; der fruehere
  # 45-min-Timer war reines Polling und ist entfernt. Der schwere TRUNCATE/
  # optimize-Lauf bleibt als geplantes Batch-Wartungsfenster.
  systemd.timers.mediNix-sqlite-truncate = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # Use the configured schedule for the heavy truncate (default weekly, user might change to daily 04:00)
      OnCalendar = cfg.schedule;
      Persistent = true;
    };
  };

  systemd.services.mediNix-sqlite-truncate = {
    description = "Periodic SQLite TRUNCATE + optimize (Heavy)";
    unitConfig.OnFailure = [ "alert-ntfy@%n.service" ];
    serviceConfig = lib.mkMerge [
      (import ../50-foundation/503-policies.nix { inherit lib; }).script
      {
        Type = "oneshot";
        User = "root";
        UMask = "002";
        ExecStart = lib.getExe truncateScript;
        LogRateLimitBurst = 5;
        LogRateLimitIntervalSec = "30s";
      }
    ];
  };
}
