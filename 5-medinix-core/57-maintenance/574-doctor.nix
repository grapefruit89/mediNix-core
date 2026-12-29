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
  # _0 foundation
  options.medinix.doctor.enable = lib.mkOption {
    type = lib.types.bool;
    default = cfg.enable;
    description = "Doctor-Pilot (#99): lesender Soll/Ist-Check per medinix-ops doctor --json als Oneshot-Unit.";
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.doctor.enable {
      users.groups.medinix-doctor.gid = doctorUid;
      users.users.medinix-doctor = {
        uid = doctorUid;
        group = "medinix-doctor";
        isSystemUser = true;
        home = "/var/lib/medinix-doctor";
      };

      environment.systemPackages = [ ops ];
      systemd.services.medinix-doctor.serviceConfig.User = "medinix-doctor";
      systemd.services.medinix-doctor.serviceConfig.Group = "medinix-doctor";
      systemd.services.medinix-doctor.serviceConfig.DynamicUser = false;
      systemd.services.medinix-doctor.serviceConfig.CapabilityBoundingSet = "";
      systemd.services.medinix-doctor.serviceConfig.AmbientCapabilities = "";
      systemd.services.medinix-doctor.serviceConfig.NoNewPrivileges = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectSystem = "strict";
      systemd.services.medinix-doctor.serviceConfig.ProtectHome = true;
      systemd.services.medinix-doctor.serviceConfig.PrivateTmp = true;
      systemd.services.medinix-doctor.serviceConfig.PrivateDevices = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectKernelTunables = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectKernelModules = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectControlGroups = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectClock = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectKernelLogs = true;
      systemd.services.medinix-doctor.serviceConfig.ProtectHostname = true;
      systemd.services.medinix-doctor.serviceConfig.RestrictNamespaces = true;
      systemd.services.medinix-doctor.serviceConfig.LockPersonality = true;
      systemd.services.medinix-doctor.serviceConfig.MemoryDenyWriteExecute = true;
      systemd.services.medinix-doctor.serviceConfig.RestrictSUIDSGID = true;
      systemd.services.medinix-doctor.serviceConfig.RestrictRealtime = true;
      systemd.services.medinix-doctor.serviceConfig.RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
      systemd.services.medinix-doctor.serviceConfig.SystemCallFilter = [
          "@system-service"
          "~@privileged"
          "~@resources"
        ];
      systemd.services.medinix-doctor.serviceConfig.SystemCallArchitectures = "native";
      systemd.services.medinix-doctor.serviceConfig.UMask = "0077";
    })

    # _7 maintenance
    (lib.mkIf cfg.doctor.enable {
      systemd.services.medinix-doctor = {
        description = "mediNix Doctor: Soll/Ist-Vergleich (lesend, JSON, #99)";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${ops}/bin/medinix-ops doctor --soll ${sollFile} --json";
          TimeoutStartSec = 120;
        };
      };
    })
  ];
}
