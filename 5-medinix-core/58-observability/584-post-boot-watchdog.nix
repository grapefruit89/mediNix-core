# ---
# id: "post-boot-watchdog"
# kind: module
# num: 584
# title: "Post-Boot Watchdog — once 180s after boot: restart failed services"
# status: active
# anchors: ["site-reliability-engineering", "andon", "least-privilege", "defense-in-depth"]
# upstream: "intern"
# provides: ["post-boot-watchdog"]
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  ntfySvc =
    config.medinix.manifest.ntfy or {
      udsPath = "/run/ntfy/ntfy.sock";
      udsUrl = "http://localhost";
    };
  ntfy = "${ntfySvc.udsUrl}/mediNix-boot";

  df = import ../lib/framework.nix { inherit lib; };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") (
    config.medinix.manifest or { }
  );
  # All manifest services with a systemd unit (excluding static SPAs)
  allUnits = lib.filter (u: u != null) (lib.mapAttrsToList (_: svc: svc.unitName) services);
  unitList = lib.concatStringsSep " " allUnits;

  script = pkgs.writeShellApplication {
    name = "mediNix-boot-watchdog";
    runtimeInputs = [
      pkgs.systemd
      pkgs.curl
    ];
    text = ''
    export MEDINIX_NTFY=${lib.escapeShellArg (toString (ntfy))}
    export MEDINIX_NTFY_UDS_PATH=${lib.escapeShellArg (toString (ntfySvc.udsPath))}
    export MEDINIX_UNIT_LIST=${lib.escapeShellArg (toString (unitList))}
  '' + builtins.readFile ../../scripting/runtime/067-584-boot-watchdog.sh;
  };
in
lib.mkIf (cfg.enable && cfg.observability.postBootWatchdog) {
  systemd.timers.mediNix-boot-watchdog = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "180s";
      Unit = "mediNix-boot-watchdog.service";
      RemainAfterElapse = false; # once, do not repeat
    };
  };

  systemd.services.mediNix-boot-watchdog = {
    serviceConfig = profiles.script // {
      Type = "oneshot";
      # profiles.script hat PrivateNetwork + nur AF_UNIX: der Socket ist der
      # einzige Weg. Die Gruppe "ntfy" darf nur existieren, wenn ntfy laeuft.
      SupplementaryGroups = lib.optionals (config.medinix.observability.ntfy.enable or false) [ "ntfy" ];
    };
    path = [
      pkgs.systemd
      pkgs.curl
    ];
    script = "${lib.getExe script}";
  };
}
