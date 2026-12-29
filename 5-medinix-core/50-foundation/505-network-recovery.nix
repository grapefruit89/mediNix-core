# ---
# id: "network-recovery"
# kind: module
# num: 505
# title: "Generic WLAN recovery: powersave, wpa_supplicant runtime, reset, S3 resume"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "site-reliability-engineering"]
# upstream: "intern"
# ---
# Zielbild (#243): egal welcher USB-Port, egal welcher Host-Rechner -
# solange SSID + korrektes Passwort (ausserhalb des Core, ueber
# networking.wireless/secretsFile) vorhanden sind und ein WLAN-Dongle/-Modul
# steckt, verbindet sich das System automatisch ohne manuelles Bestaetigen
# (Zwangs-WLAN). Ursprung: defekter WLAN-Stick (Verdacht NixOS/Stick-Abziehen).
# Shell-Programme: scripting/runtime/505-wlan-{recovery,reset,healthy,resume}.sh
# (Zero-Nix-Interpolation in den .sh-Dateien; Konfiguration nur ueber die
# Env-Zuweisungen unten, Geheimnisse nie als Wert im Core).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix;
  # Allgemeine Standardwerte (keine Host-Policy).
  lanRouteMetric = 100;
  wlanRouteMetric = 600;
  httpsPort = 443;
  defaultProbeDnsName = "example.com";
in
{
  options.medinix.network.wlanRecovery = {
    enable = lib.mkEnableOption "Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime-Verzeichnis, 3-Stufen-Hotplug-Reset, S3-Resume)";
    usbReset = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert Stufe 3 der Recovery (USB unbind/bind mit udevadm settle).";
    };
    health = lib.mkOption {
      type = lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Aktiviert passive Routen-/Metrik-Reconciliation und interfacegebundene TCP-Health-Probes.";
          };
          upstreamTargetsV4 = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  host = lib.mkOption { type = lib.types.str; };
                  port = lib.mkOption { type = lib.types.port; };
                };
              }
            );
            default = [
              {
                host = "1.1.1.1";
                port = httpsPort;
              }
              {
                host = "9.9.9.9";
                port = httpsPort;
              }
            ];
            description = "Zwei oder mehr unabhaengige IPv4-TCP-Pruefziele (mindestens zwei konfigurierbar).";
          };
          upstreamTargetsV6 = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  host = lib.mkOption { type = lib.types.str; };
                  port = lib.mkOption { type = lib.types.port; };
                };
              }
            );
            default = [
              {
                host = lib.concatStringsSep ":" [
                  "2606"
                  "4700"
                  "4700"
                  ""
                  "1111"
                ];
                port = httpsPort;
              }
              {
                host = "2620:fe::fe";
                port = httpsPort;
              }
            ];
            description = "Zwei oder mehr unabhaengige IPv6-TCP-Pruefziele (mindestens zwei konfigurierbar).";
          };
          timeoutSec = lib.mkOption {
            type = lib.types.ints.between 1 10;
            default = 2;
            description = "Verbindungs-/Antworttimeout je TCP-Probe in Sekunden.";
          };
          failThreshold = lib.mkOption {
            type = lib.types.ints.between 2 10;
            default = 2;
            description = "Anzahl aufeinanderfolgender Fehlproben vor einer Zurueckstufung (mindestens 2).";
          };
          successThreshold = lib.mkOption {
            type = lib.types.ints.between 2 10;
            default = 2;
            description = "Anzahl aufeinanderfolgender Erfolgsproben vor Failback (mindestens 2).";
          };
          cooldownSec = lib.mkOption {
            type = lib.types.ints.between 0 3600;
            default = 120;
            description = "Mindestabstand gegen erneute Zurueckstufung nach Failback (Flapping-Schutz).";
          };
          dnsProbeName = lib.mkOption {
            type = lib.types.str;
            default = defaultProbeDnsName;
            description = "Name fuer die separate DNS-Diagnose; beeinflusst nie die Pfadgesundheit.";
          };
        };
      };
      default = { };
      description = "Health-Probing und Routen-Reconciliation im bestehenden Recovery-Dienst.";
    };
  };

  config = lib.mkMerge [
    # ── Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime, Reset) ──
    (lib.mkIf cfg.network.wlanRecovery.enable (
      let
        secretsFile =
          if (config.networking.wireless.secretsFile or null) != null then
            lib.escapeShellArg (toString config.networking.wireless.secretsFile)
          else
            "";
        health = cfg.network.wlanRecovery.health;
        maxRouteMetric = lib.foldl' lib.max 0 [
          lanRouteMetric
          wlanRouteMetric
        ];
        demoteMetric = maxRouteMetric + 1000;
        upstreamTargetsV4 = lib.concatMapStringsSep " " (
          t: "${t.host} ${toString t.port}"
        ) health.upstreamTargetsV4;
        upstreamTargetsV6 = lib.concatMapStringsSep " " (
          t: "${t.host} ${toString t.port}"
        ) health.upstreamTargetsV6;
        toolPath = lib.makeBinPath [
          pkgs.coreutils
          pkgs.curl
          pkgs.glibc.bin
          pkgs.gnugrep
          pkgs.util-linux
          pkgs.systemd
          pkgs.iw
          pkgs.iproute2
          pkgs.wpa_supplicant
        ];
        recoveryScript = pkgs.writeShellScript "medinix-wlan-recovery" ''
          #!/bin/sh
          MEDINIX_TOOL_PATH=${lib.escapeShellArg toolPath}
          SECRETS_FILE=${secretsFile}
          HEALTH_ENABLE=${if health.enable then "1" else "0"}
          LAN_METRIC=${toString lanRouteMetric}
          WLAN_METRIC=${toString wlanRouteMetric}
          DEMOTE_METRIC=${toString demoteMetric}
          HEALTH_TIMEOUT=${toString health.timeoutSec}
          FAIL_THRESHOLD=${toString health.failThreshold}
          OK_THRESHOLD=${toString health.successThreshold}
          COOLDOWN_SECONDS=${toString health.cooldownSec}
          DNS_PROBE_NAME=${lib.escapeShellArg health.dnsProbeName}
          UPSTREAM_V4=${lib.escapeShellArg upstreamTargetsV4}
          UPSTREAM_V6=${lib.escapeShellArg upstreamTargetsV6}
          ${builtins.readFile ../../scripting/runtime/505-wlan-recovery.sh}
        '';
        resetScript = ''
          #!/bin/sh
          MEDINIX_RECOVERY_SCRIPT=${lib.escapeShellArg (toString recoveryScript)}
          MEDINIX_SYSTEMCTL_DEFAULT=${lib.escapeShellArg "${pkgs.systemd}/bin/systemctl"}
          ${builtins.readFile ../../scripting/runtime/505-wlan-reset.sh}
        '';
        healthyScript = ''
          #!/bin/sh
          MEDINIX_TOOL_PATH=${lib.escapeShellArg toolPath}
          MEDINIX_RECOVERY_SCRIPT=${lib.escapeShellArg (toString recoveryScript)}
          MEDINIX_SYSTEMCTL_DEFAULT=${lib.escapeShellArg "${pkgs.systemd}/bin/systemctl"}
          ${builtins.readFile ../../scripting/runtime/505-wlan-healthy.sh}
        '';
        resumeCommands = ''
          MEDINIX_BASENAME=${lib.escapeShellArg "${pkgs.coreutils}/bin/basename"}
          MEDINIX_IW=${lib.escapeShellArg "${pkgs.iw}/bin/iw"}
          MEDINIX_IP=${lib.escapeShellArg "${pkgs.iproute2}/bin/ip"}
          MEDINIX_WPA_CLI=${lib.escapeShellArg "${pkgs.wpa_supplicant}/bin/wpa_cli"}
          MEDINIX_SYSTEMCTL_DEFAULT=${lib.escapeShellArg "${pkgs.systemd}/bin/systemctl"}
          ${builtins.readFile ../../scripting/runtime/505-wlan-resume.sh}
        '';
      in
      {
        services.udev.extraRules = lib.mkAfter ''
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iw}/bin/iw dev %k set power_save off"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iproute2}/bin/ip link set %k up"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="/run/current-system/systemd/bin/systemctl --no-block restart wpa_supplicant.service"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="/run/current-system/systemd/bin/systemctl --no-block start medinix-wlan-recovery.service"
        '';

        systemd.tmpfiles.rules = [
          "d /run/wpa_supplicant 0755 wpa_supplicant wpa_supplicant -"
          "d /run/wpa_supplicant/client 2770 root wpa_supplicant -"
        ];

        networking.wireless.extraConfig = lib.mkDefault "ctrl_interface=DIR=/run/wpa_supplicant\n";

        # NixOS bindet networking.wireless.secretsFile zusaetzlich per
        # BindReadOnlyPaths in die wpa_supplicant-Unit. Bei einem Pfad im
        # Credential-Namespace (/run/credentials/<unit>/...) existiert die
        # Quelle im Host-Namespace nicht; systemd bricht dann mit
        # 226/NAMESPACE ab. Die Datei kommt bereits ueber LoadCredentialEncrypted;
        # die Basis-Binds fuer /nix/store und /etc/ bleiben erhalten.
        systemd.services.wpa_supplicant = {
          unitConfig.StartLimitIntervalSec = 0;
          serviceConfig = {
            RuntimeDirectoryPreserve = "yes";
            Restart = "always";
            RestartSec = "2s";
          }
          //
            lib.optionalAttrs
              (lib.hasPrefix "/run/credentials/" (toString (config.networking.wireless.secretsFile or "")))
              {
                BindReadOnlyPaths = lib.mkForce [
                  "/nix/store"
                  "/etc/"
                ];
              };
        };

        # Rechte-/Faehigkeitenmatrix (bewusst schmal):
        # - udev: Geraeteereignis, power_save/link-up nur fuer DEVTYPE=wlan
        # - systemd-networkd: Link/DHCP (Metrik 100/600, generischer Match)
        # - wpa_supplicant: Authentifizierung/PSK, laeuft als eigener Benutzer
        # - networkd-dispatcher: Event-Weiterleitung an das Recovery-Skript
        # - medinix-wlan-recovery.service: root nur fuer Link-/USB-Sysfs-Reset;
        #   CapabilityBoundingSet auf CAP_NET_ADMIN + CAP_DAC_OVERRIDE begrenzt
        #   (wpa_cli-Socket ist wpa_supplicant:wpa_supplicant 0770), Sandbox aktiv.
        systemd.services.medinix-wlan-recovery = {
          description = "mediNix generic WLAN recovery sweep";
          serviceConfig = {
            Type = "simple";
            ExecStart = "${recoveryScript} --watch";
            CapabilityBoundingSet = [
              "CAP_NET_ADMIN"
              "CAP_DAC_OVERRIDE"
            ];
            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectSystem = "strict";
            ReadWritePaths = [ "/run" ];
            ProtectControlGroups = true;
            ProtectKernelModules = true;
            ProtectKernelLogs = true;
            ProtectClock = true;
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_NETLINK"
              "AF_INET"
              "AF_INET6"
            ];
            SystemCallArchitectures = "native";
            UMask = "0077";
          };
        };

        # Kein periodischer Recovery-Timer: Ereignisse (udev, networkd-dispatcher,
        # Resume) starten den Dienst; --watch prueft nur bei fehlendem Internet
        # und vorhandenem WLAN-Adapter einmal pro Minute, bis es wieder geht.
        powerManagement.resumeCommands = resumeCommands;

        services.networkd-dispatcher = {
          enable = true;
          rules."wlan-reset" = {
            onState = [
              "no-carrier"
              "off"
              "dormant"
            ];
            script = resetScript;
          };
          rules."wlan-healthy" = {
            onState = [
              "routable"
              "configured"
            ];
            script = healthyScript;
          };
        };
      }
    ))

  ];
}
