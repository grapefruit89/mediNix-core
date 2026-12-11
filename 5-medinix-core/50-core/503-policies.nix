# ---
# id: "503-policies"
# title: "Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei)"
# domain: 50
# folder: "50-core"
# status: active
# kind: library
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-5050, ADR-0000
# anchors: ["single-source-of-truth", "least-privilege", "defense-in-depth", "bulkhead"]
# provides: ["policies", "50-core/503-policies", "hardening-profiles", "memory-policy", "onDemandHttp"]
# requires: []
# ---
# 50-core/503-policies.nix — die drei Policy-Bausteine in EINER Datei.
#
# Zusammengelegt am 2026-12-11 (Dekaden-Verdichtung): `hardening-profiles.nix`
# (7 KiB), `memory-policy.nix` (4 KiB) und `on-demand-http.nix` (6 KiB) wurden
# immer zusammen importiert. Inhalt unveraendert, eine Import-Adresse:
#
#   profiles = import ../50-core/503-policies.nix { inherit lib config; };
#   profiles.base            # systemd-Haertungsprofil
#   profiles.jellyfin        # OOMScoreAdjust/MemoryHigh
#   profiles.onDemandHttp { inherit pkgs; }   # socket-proxyd-Baustein
#
# `config` ist optional (Default `{}`): Aufrufer ohne Host-Kontext bekommen
# weiterhin die RAM-Annahme 16 GB, exakt wie vorher in memory-policy.nix.
{
  lib,
  config ? { },
}:
let
  # ── 1. systemd-Haertungsprofile (ex hardening-profiles.nix) ─────────────
  hardening = rec {
    # Bewusst KEIN Log-Shipper (Abarbeitungsstand G5 in docs/meta/LEGACY-REPO-HARVEST.md).
    # Alle Units schreiben per Fabrik nach `journald` (SyslogIdentifier = Unit-Name,
    # StandardOutput/Error = "journal"). Ein zweiter Weg — Vector, Loki, Promtail —
    # waere genau die Technologie, die BANNED §1 ausschliesst ("Third-Party Loggers
    # -> journald"), und wuerde eine zweite Wahrheit ueber denselben Vorfall erzeugen.
    # Die Aufbewahrung regelt `50-core/500-host-baseline.nix` (SystemMaxUse,
    # SystemKeepFree, MaxRetentionSec, RateLimitBurst) — messbar, nicht behauptet.
    # Folge fuer Redaktion: es gibt keinen Versandweg, also auch keine Stelle, an
    # der ein Secret aus einem Log entfernt werden muesste. Kommt je ein Export
    # dazu, ist die Redaktion Pflicht (Regelsammlung in LEGACY-REPO-HARVEST G5).
    networkPolicy.loopback = {
      IPAddressDeny = [ "any" ];
      IPAddressAllow = [
        "127.0.0.1"
        "::1"
      ];
      SocketBindDeny = [ "any" ];
    };
    # Connect anywhere; still bind only localhost. 526 is the WAN choke.
    networkPolicy.internet = {
      IPAddressDeny = [ "any" ];
      IPAddressAllow = [
        "127.0.0.1"
        "::1"
        "0.0.0.0/0"
        "::/0"
      ];
      SocketBindDeny = [ "any" ];
    };
    networkPolicy.proxy = {
      SocketBindAllow = [ "any" ];
    };

    # Netzwerk-Achse OHNE IPAddress*-Filter. Die Grenze zieht der cgroup-BPF-
    # Socketfilter via RestrictNetworkInterfaces (541 unter usenet-confinement,
    # ADR-526). Ein leeres IPAddressDeny laesst sich wegen der Listen-Konkatena-
    # tion im serviceConfig-Merge sonst nur per lib.mkForce durchsetzen - und
    # mkForce ist laut BANNED §2 verboten.
    networkPolicy.confined = {
      SocketBindDeny = [ "any" ];
    };

    base = {
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      UMask = lib.mkDefault "0002";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      ProtectProc = "invisible";
      ProcSubset = "pid";
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      SystemCallFilter = [ "@system-service" ];
      SystemCallErrorNumber = "EPERM";
      SystemCallArchitectures = "native";
      ProtectClock = true;
      ProtectHostname = true;
      RemoveIPC = true;
      # mkDefault: 50-core/503-policies.nix is the SSoT for OOMScoreAdjust.
      OOMScoreAdjust = lib.mkDefault 500;
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
        "AF_NETLINK"
      ];
      # mkDefault: spezifische Einheiten (z. B. 538-provisioning) duerfen fuer
      # Journal-Stream-Leserechte PrivateUsers = false setzen, ohne Kollision.
      PrivateUsers = lib.mkDefault true;
      CapabilityBoundingSet = [ "" ];
      AmbientCapabilities = [ "" ];
      # mkDefault (wie RestartSec unten): spezifische Module/Upstream-Module duerfen
      # abweichen (pocket-id: Restart = "always"), ohne dass zwei plain
      # Definitionen kollidieren.
      Restart = lib.mkDefault "on-failure";
      # mkDefault: spezifische Module duerfen abweichen (z. B. 585-exporters: 10s),
      # ohne dass zwei plain Definitionen kollidieren.
      RestartSec = lib.mkDefault "5s";
      StartLimitBurst = 5;
      StartLimitIntervalSec = 60;
      SuccessExitStatus = [
        0
        143
      ];
      # "-" prefix (systemd.exec): ignore the entry when the path does not exist.
      # Without it a missing path (e.g. /run/secrets, legacy) aborts the unit with
      # 226/NAMESPACE at namespace setup. All entries are "deny if present".
      InaccessiblePaths = [
        "-/root"
        "-/home"
        "-/boot"
        "-/etc/shadow"
        "-/etc/ssh"
        "-/run/secrets"
      ];
    };

    dotnet =
      base
      // {
        MemoryDenyWriteExecute = false;
        PrivateDevices = true;
        UMask = lib.mkDefault "0002";
        SystemCallErrorNumber = "EPERM";
      }
      // networkPolicy.internet;

    # VA-API /dev/dri lives in the host user namespace. PrivateUsers would
    # hide the render node from the jellyfin uid even with DeviceAllow.
    dotnet-gpu =
      dotnet
      // {
        PrivateDevices = false;
        PrivateUsers = false;
        SystemCallErrorNumber = "EPERM";
      }
      // networkPolicy.internet;

    # SABnzbd: bind 127.0.0.1, talk to NNTP anywhere. Path is 526, not eBPF deny.
    python =
      base
      // {
        MemoryDenyWriteExecute = true;
        PrivateDevices = true;
        SystemCallErrorNumber = "EPERM";
      }
      // networkPolicy.internet;

    # SABnzbd unter Usenet-Confinement (ADR-526): wie `python`, aber ohne
    # IPAddress*-Filter - die Netzwerkgrenze zieht RestrictNetworkInterfaces.
    # Siehe networkPolicy.confined.
    python-confined =
      base
      // {
        MemoryDenyWriteExecute = true;
        PrivateDevices = true;
        SystemCallErrorNumber = "EPERM";
      }
      // networkPolicy.confined;

    nodejs =
      base
      // {
        MemoryDenyWriteExecute = false;
        PrivateDevices = true;
        SystemCallErrorNumber = "EPERM";
      }
      // networkPolicy.internet;

    node = nodejs;

    network =
      base
      // {
        MemoryDenyWriteExecute = true;
        PrivateDevices = true;
        # mkDefault: der Basisfall sind Dienste, die einen privilegierten Port
        # (<1024) binden - die brauchen den Host-User-Namespace. Ein Modul oder
        # Upstream-Modul, das eine STAERKERE Isolation will (pocket-id bindet 5120
        # und setzt PrivateUsers = true), gewinnt bewusst.
        PrivateUsers = lib.mkDefault false;
        AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
        CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
        # mkDefault: 50-core/503-policies.nix is the SSoT for OOMScoreAdjust.
        OOMScoreAdjust = lib.mkDefault (-500);
        # S-03: Dateisystem-Sandboxing für Ingress & Security (kein FUSE/MergerFS)
        RestrictFileSystems = [
          "@basic-api"
          "@common-block"
          "@temporary"
          "@anonymous"
        ];
      }
      // networkPolicy.confined;

    client = base // {
      MemoryDenyWriteExecute = true;
      PrivateDevices = true;
      PrivateNetwork = false;
    };

    script =
      base
      // {
        MemoryDenyWriteExecute = true;
        PrivateDevices = true;
        PrivateNetwork = true;
        RestrictAddressFamilies = [ "AF_UNIX" ];
      }
      // networkPolicy.loopback;
  };

  # ── 2. Speicher-/OOM-Policy (ex memory-policy.nix) ──────────────────────
  memory =
    let
      hostRam = config.medinix.host.ramGb or 16;
      calculatedGb = (hostRam * 4) / 10;
      clampedGb =
        if calculatedGb < 3 then
          3
        else if calculatedGb > 8 then
          8
        else
          calculatedGb;

      mkLimits =
        {
          oomScore ? null,
          memoryMin ? null,
          memoryLow ? null,
          memoryHigh ? null,
          memoryMax ? null,
          cpuWeight ? null,
          ioWeight ? null,
          managedOOMPreference ? null,
        }:
        lib.filterAttrs (_: v: v != null) {
          OOMScoreAdjust = oomScore;
          MemoryMin = memoryMin;
          MemoryLow = memoryLow;
          MemoryHigh = memoryHigh;
          MemoryMax = memoryMax;
          CPUWeight = cpuWeight;
          IOWeight = ioWeight;
          ManagedOOMPreference = managedOOMPreference;
        };
    in
    {
      inherit mkLimits;

      # Ingress & Auth: Unantastbar (-900)
      caddy = mkLimits {
        oomScore = -900;
        cpuWeight = 400;
        ioWeight = 200;
      };
      caddy-media = mkLimits {
        oomScore = -900;
        cpuWeight = 400;
        ioWeight = 200;
        memoryMin = "64M";
        memoryLow = "128M";
        memoryHigh = "512M";
        memoryMax = "768M";
        managedOOMPreference = "avoid";
      };
      pocket-id = mkLimits {
        oomScore = -900;
        cpuWeight = 400;
        ioWeight = 200;
      };

      # Playback: Leicht positiv (+100 bis +150), sanftes Throttling
      jellyfin = {
        OOMScoreAdjust = 250;
        CPUWeight = 250;
        IOWeight = 200;
        MemoryMin = "1G";
        MemoryLow = "2G";
        MemoryHigh = "${toString (clampedGb * 850)}M";
        MemoryMax = "${toString clampedGb}G";
        ManagedOOMMemoryPressure = "kill";
        ManagedOOMMemoryPressureLimit = "80%";
      };
      audiobookshelf = mkLimits {
        oomScore = 150;
        cpuWeight = 150;
        ioWeight = 150;
        memoryHigh = "1G";
      };
      navidrome = mkLimits {
        oomScore = 150;
        cpuWeight = 150;
        ioWeight = 150;
        memoryHigh = "512M";
      };

      # Acquisition (Arrs): Positiv (+200), großzügiges MemoryHigh, KEIN hartes MemoryMax
      # Verhindert SIGKILLs während großer Library-Scans / Batch-Imports.
      sonarr = mkLimits {
        oomScore = 200;
        cpuWeight = 100;
        ioWeight = 100;
        memoryHigh = "1536M";
      };
      radarr = mkLimits {
        oomScore = 200;
        cpuWeight = 100;
        ioWeight = 100;
        memoryHigh = "1536M";
      };
      readarr = mkLimits {
        oomScore = 200;
        cpuWeight = 100;
        ioWeight = 100;
        memoryHigh = "1024M";
      };
      lidarr = mkLimits {
        oomScore = 200;
        cpuWeight = 100;
        ioWeight = 100;
        memoryHigh = "1024M";
      };
      prowlarr = mkLimits {
        oomScore = 200;
        cpuWeight = 100;
        ioWeight = 100;
        memoryHigh = "512M";
      };

      # Presentation & UI
      seerr = mkLimits {
        oomScore = 150;
        cpuWeight = 150;
        ioWeight = 150;
        memoryHigh = "1G";
      };

      # Observability
      ntfy = mkLimits {
        oomScore = 100;
        cpuWeight = 200;
        ioWeight = 100;
        memoryHigh = "256M";
      };

      # Transfer: Kontrolliertes Opferlamm (+300)
      # Bei akutem Speichermangel durch Entpacken wird SABnzbd zuerst beendet.
      sabnzbd = mkLimits {
        oomScore = 300;
        cpuWeight = 40;
        ioWeight = 40;
        memoryHigh = "2G";
        memoryMax = "4G";
      };

      # Default fallback for unlisted services
      default = mkLimits {
        oomScore = 200;
        cpuWeight = 100;
        ioWeight = 100;
      };
    };

  # ── 3. socket-proxyd fuer On-Demand-HTTP (ex on-demand-http.nix) ────────
  onDemandHttp =
    {
      pkgs,
      internalOffset ? 1000,
      idleTimeoutSec ? 900,
    }:
    let
      bindAddr = "127.0.0.1";
      proxyBin = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd";
      systemctl = "${pkgs.systemd}/bin/systemctl";
      ss = "${pkgs.iproute2}/bin/ss";
      grep = "${pkgs.gnugrep}/bin/grep";
      date = "${pkgs.coreutils}/bin/date";
      sleep = "${pkgs.coreutils}/bin/sleep";
      mkdir = "${pkgs.coreutils}/bin/mkdir";
      rm = "${pkgs.coreutils}/bin/rm";
      cat = "${pkgs.coreutils}/bin/cat";

      internalPort = publicPort: publicPort + internalOffset;

      startBackendAndWait =
        {
          backend,
          port,
        }:
        pkgs.writeShellScript "start-${backend}" ''
          ${systemctl} start ${backend}.service
          i=0
          while [ "$i" -lt 300 ]; do
            if ${pkgs.curl}/bin/curl -fsS --max-time 1 "http://${bindAddr}:${toString port}/" >/dev/null 2>&1 \
              || ${ss} -H -tln "sport = :${toString port}" | ${grep} -q .; then
              exit 0
            fi
            i=$((i + 1))
            ${sleep} 0.2
          done
          echo "timeout waiting for backend ${backend} on :${toString port}" >&2
          exit 1
        '';
    in
    {
      inherit bindAddr internalOffset internalPort;

      mkProxy =
        {
          name,
          publicPort,
        }:
        let
          backend = "${name}-backend";
          iPort = internalPort publicPort;
        in
        {
          systemd.sockets.${name} = {
            description = "On-demand public socket for ${name} (:${toString publicPort})";
            wantedBy = [ "sockets.target" ];
            socketConfig = {
              ListenStream = "${bindAddr}:${toString publicPort}";
              Accept = "no";
            };
          };

          systemd.services.${name} = {
            description = lib.mkForce "On-demand HTTP proxy for ${name} → :${toString iPort}";
            requires = lib.mkForce [ "${name}.socket" ];
            after = lib.mkForce [ "${name}.socket" ];
            partOf = lib.mkForce [ "${name}.socket" ];
            wantedBy = lib.mkForce [ ];
            environment = lib.mkForce { };
            unitConfig = {
              StartLimitIntervalSec = lib.mkForce 0;
              StartLimitBurst = lib.mkForce 0;
            };
            serviceConfig = {
              PermissionsStartOnly = lib.mkForce true;
              Type = lib.mkForce "simple";
              ExecStartPre = lib.mkForce [
                "${startBackendAndWait {
                  inherit backend;
                  port = iPort;
                }}"
              ];
              ExecStart = lib.mkForce "${proxyBin} ${bindAddr}:${toString iPort}";
              BindReadOnlyPaths = lib.mkForce [ ];
              CapabilityBoundingSet = lib.mkForce [ "CAP_NET_BIND_SERVICE" ];
              DeviceAllow = lib.mkForce [ ];
              DynamicUser = lib.mkForce false;
              EnvironmentFile = lib.mkForce [ ];
              LockPersonality = lib.mkForce false;
              MemoryDenyWriteExecute = lib.mkForce false;
              OOMScoreAdjust = lib.mkForce "0";
              PrivateDevices = lib.mkForce false;
              PrivateUsers = lib.mkForce false;
              ProtectClock = lib.mkForce false;
              ProtectControlGroups = lib.mkForce false;
              ProtectHostname = lib.mkForce false;
              ProtectKernelLogs = lib.mkForce false;
              ProtectKernelModules = lib.mkForce false;
              ProtectKernelTunables = lib.mkForce false;
              RestrictNamespaces = lib.mkForce false;
              RestrictRealtime = lib.mkForce false;
              RestrictSUIDSGID = lib.mkForce false;
              RootDirectory = lib.mkForce "";
              RuntimeDirectory = lib.mkForce "";
              StateDirectory = lib.mkForce "";
              SystemCallArchitectures = lib.mkForce "";
              SystemCallErrorNumber = lib.mkForce "";
              SystemCallFilter = lib.mkForce "";
              WorkingDirectory = lib.mkForce "";
              User = lib.mkForce "";
              Group = lib.mkForce "";
              Restart = lib.mkForce "no";
              NoNewPrivileges = lib.mkForce false;
              PrivateTmp = lib.mkForce false;
              ProtectSystem = lib.mkForce false;
              ProtectHome = lib.mkForce false;
              RestrictAddressFamilies = lib.mkForce [ ];
            };
          };
        };

      mkIdleStop =
        {
          name,
          publicPort,
        }:
        let
          backend = "${name}-backend";
          iPort = internalPort publicPort;
          stampDir = "/run/${name}-idle";
          idleStopScript = pkgs.writeShellScript "${name}-idle-stop" ''
            set -euo pipefail
            BACKEND="${backend}.service"
            PROXY="${name}.service"
            STAMP="${stampDir}/last_activity"

            if ! ${systemctl} is-active --quiet "$BACKEND"; then
              exit 0
            fi

            ${mkdir} -p "${stampDir}"

            if ${ss} -H -tn state established "( sport = :${toString iPort} or sport = :${toString publicPort} )" | ${grep} -q .; then
              ${date} +%s > "$STAMP"
              exit 0
            fi

            NOW=$(${date} +%s)
            if [ -f "$STAMP" ]; then
              LAST=$(${cat} "$STAMP")
            else
              ENTER=$(${systemctl} show "$BACKEND" -p ActiveEnterTimestamp --value)
              LAST=$(${date} -d "$ENTER" +%s 2>/dev/null || echo "$NOW")
            fi

            if [ "$((NOW - LAST))" -lt ${toString idleTimeoutSec} ]; then
              exit 0
            fi

            ${systemctl} stop "$PROXY" "$BACKEND" || true
            ${rm} -f "$STAMP"
          '';
        in
        {
          systemd.services."${name}-idle-stop" = {
            description = "Stop ${name} backend after ${toString idleTimeoutSec}s without connections";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = idleStopScript;
            };
          };

          systemd.timers."${name}-idle-stop" = {
            description = "Check ${name} backend idle every 5 minutes";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "10min";
              OnUnitActiveSec = "5min";
              AccuracySec = "1min";
            };
          };
        };
    };
in
hardening
// memory
// {
  inherit onDemandHttp;
}
