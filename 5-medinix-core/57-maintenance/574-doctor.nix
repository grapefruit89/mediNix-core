# ---
# id: "doctor"
# kind: module
# num: 574
# title: "Doctor-Pilot: medinix-ops Soll/Ist-Check (lesend, JSON)"
# status: active
# anchors: ["ssot-principle", "design-by-contract", "least-privilege"]
# upstream: "intern"
# ---
# Issue #99, Pilot P0: Der Go-Motor (packages/medinix-ops) liest eine
# generierte Soll-JSON (eine Ableitungsstufe Manifest -> Sicht) und
# vergleicht sie lesend mit der laufenden Maschine. Keine Policy im
# Go-Code, keine Secret-Werte, kein Daemon, kein Root: Oneshot-Unit
# mit eigenem Systembenutzer und Härtung. Apply/Plan folgen erst nach
# Host-Beweis dieses Piloten.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix;
  # #99: eigenes Systemkonto ausserhalb des reservierten Framebands
  # 5000-5999 (ADR-0000 §4; Frameband-Check verlangt 1xxx).
  doctorUid = 1574;
  ops = pkgs.callPackage ../../packages/medinix-ops { };

  enabledServices = lib.filterAttrs (_: m: m.enable) cfg.manifest;
  soll = {
    schemaVersion = 1;
    services = lib.mapAttrsToList (name: m: {
      inherit name;
      inherit (m) num wanAllowed;
      unit = m.unitName;
      stateDir = if m.stateDir == null then "" else toString m.stateDir;
      stateMode = if m.stateDir == null then "" else "0700";
      port = if m.port == null then 0 else m.port;
    }) enabledServices;
  };
  sollFile = pkgs.writeText "medinix-doctor-soll.json" (builtins.toJSON soll);
in
{
  options.medinix.doctor.enable = lib.mkOption {
    type = lib.types.bool;
    default = cfg.enable;
    description = "Doctor-Pilot (#99): lesender Soll/Ist-Check per medinix-ops doctor --json als Oneshot-Unit.";
  };

  config = lib.mkIf cfg.doctor.enable {
    users.groups.medinix-doctor.gid = doctorUid;
    users.users.medinix-doctor = {
      uid = doctorUid;
      group = "medinix-doctor";
      isSystemUser = true;
      home = "/var/lib/medinix-doctor";
    };

    environment.systemPackages = [ ops ];

    systemd.services.medinix-doctor = {
      description = "mediNix Doctor: Soll/Ist-Vergleich (lesend, JSON, #99)";
      unitConfig.OnFailure = [ "alert-ntfy@%n.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${ops}/bin/medinix-ops doctor --soll ${sollFile} --json";
        User = "medinix-doctor";
        Group = "medinix-doctor";
        DynamicUser = false;
        CapabilityBoundingSet = "";
        AmbientCapabilities = "";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        ProtectKernelLogs = true;
        ProtectHostname = true;
        RestrictNamespaces = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        RestrictSUIDSGID = true;
        RestrictRealtime = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
          "~@resources"
        ];
        SystemCallArchitectures = "native";
        UMask = "0077";
        TimeoutStartSec = 120;
      };
    };

    # Betrieb statt Pilot-Handlauf: taeglicher Soll/Ist-Check, verpasste
    # Laeufe werden nachgeholt (Persistent), Fehler alarmieren (OnFailure).
    systemd.timers.medinix-doctor = {
      description = "Taeglicher mediNix Doctor Soll/Ist-Check";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "15m";
      };
    };
  };
}
