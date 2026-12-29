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
    text =
      ''
        export MEDINIX_SERVICE_ENTRIES=${lib.escapeShellArg (toString serviceEntriesLines)}
        export MEDINIX_SQLITE=${lib.escapeShellArg (toString pkgs.sqlite)}
      ''
      + builtins.readFile ../../scripting/runtime/053-571-sqlite-truncate.sh;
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
