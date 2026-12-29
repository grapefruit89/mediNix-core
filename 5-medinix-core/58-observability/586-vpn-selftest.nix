# ---
# id: "vpn-selftest"
# kind: module
# num: 586
# title: "VPN-Laufzeit-Selftest & Killswitch-Validierung"
# status: active
# anchors: ["testing-pyramid", "defense-in-depth", "least-privilege"]
# upstream: "intern"
# provides: ["vpn-selftest"]
# ---
# 58-observability/586-vpn-selftest.nix
#
# Prueft periodisch zur Laufzeit, ob der VPN-Killswitch (526) und das UID-basierte
# Policy-Routing greifen und kein Traffic aus VPN-gebundenen Diensten unverschluesselt leckt.
# Quelle: docs/audit/2026-11-05/todo-blocks/21-observability-automation.json (D-21-03)
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.observability.vpnSelftest;
  vpnCfg = config.services.vpnKillSwitch;
  ntfySock = (config.medinix.manifest.ntfy or { }).udsPath or "/run/ntfy/ntfy.sock";
  ntfyUrl = "http://localhost/alerts";

  activeInstances = lib.filterAttrs (_n: v: v.enable) (vpnCfg.instances or { });
  # services.vpnKillSwitch hat KEIN Top-Level-enable; aktiv ist der Killswitch
  # genau dann, wenn mindestens eine Instanz enabled ist (gleiche Logik wie 526).
  hasVpnInstances = activeInstances != { };

  selftestScript = pkgs.writeShellApplication {
    name = "medinix-vpn-selftest";
    runtimeInputs = [
      pkgs.iproute2
      pkgs.curl
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gawk
      pkgs.wireguard-tools
    ];
    text = ''
    export MEDINIX_VPN_INTERFACE=${lib.escapeShellArg (toString (vpnCfg.vpnInterface or "wg-medinix"))}
    export MEDINIX_NTFY_URL=${lib.escapeShellArg (toString (ntfyUrl))}
    export MEDINIX_NTFY_SOCK=${lib.escapeShellArg (toString (ntfySock))}
    export MEDINIX_ROUTING_TABLE=${lib.escapeShellArg (toString (vpnCfg.routingTable or 51820))}
  '' + builtins.readFile ../../scripting/runtime/068-586-vpn-selftest.sh;
  };
in
{
  options.medinix.observability.vpnSelftest = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = hasVpnInstances;
      description = "Aktiviert den periodischen VPN-Routing- und Killswitch-Laufzeittest.";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "*:0/5";
      description = "systemd.timer-Intervall fuer den VPN-Selftest (Watchdog alle 5 Minuten).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.medinix-vpn-selftest = {
      description = "mediNix VPN Killswitch & Routing Laufzeittest";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${selftestScript}/bin/medinix-vpn-selftest";
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
      };
    };

    systemd.timers.medinix-vpn-selftest = {
      description = "Timer fuer mediNix VPN Killswitch Laufzeittest";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.interval;
        Persistent = true;
      };
    };
  };
}
