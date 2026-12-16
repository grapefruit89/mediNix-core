# ---
# id: "victoria"
# num: 580
# title: "VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580)"
# status: active
# anchors: ["least-privilege", "defense-in-depth"]
# upstream: "github:VictoriaMetrics/VictoriaMetrics"
# changelog: "https://github.com/VictoriaMetrics/VictoriaMetrics/releases"
# version_source: "nixpkgs"
# ---
# Zentrales Observability-Backend auf dem Server (role = "server", Opt-in):
#   - VictoriaLogs: Web-UI/Query strikt auf 127.0.0.1, optionaler LAN-Ingest
#     per systemd-socket-proxyd + CIDR-gepinnter nftables-Regel fuer
#     systemd-journal-upload (/insert/journald, HTTP/1.1).
#   - VictoriaMetrics: Web-UI (vmui) strikt auf 127.0.0.1, automatisches
#     Scraping aller aktiven 585-exportarr-Dienste, des lokalen node_exporter
#     sowie konfigurierbarer extraScrapeTargets (z. B. Player-Host).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  vcfg = cfg.victoria;

  exportarrServices = lib.filterAttrs (
    _: m: m.enable && (m.metrics.enable or false) && (m.metrics.type or "none") == "exportarr"
  ) (config.medinix.manifest or { });

  exportarrScrapeConfigs = lib.mapAttrsToList (name: m: {
    job_name = "exportarr-${name}";
    static_configs = [
      {
        targets = [ "127.0.0.1:${toString (8000 + m.num)}" ];
        labels.service = name;
      }
    ];
  }) exportarrServices;

  localNodeScrape = lib.optional (cfg.observability.nodeExporter.enable or false) {
    job_name = "node-local";
    static_configs = [
      {
        targets = [ "127.0.0.1:${toString cfg.observability.nodeExporter.port}" ];
        labels.instance = config.networking.hostName;
      }
    ];
  };

  extraScrape = lib.optional (vcfg.metrics.extraScrapeTargets != [ ]) {
    job_name = "node-remote";
    static_configs = [
      {
        targets = vcfg.metrics.extraScrapeTargets;
      }
    ];
  };

  extraScrapeIps = map (t: lib.head (lib.splitString ":" t)) vcfg.metrics.extraScrapeTargets;
  extraScrapeAllIpv4 = lib.all (
    h: builtins.match "[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+" h != null
  ) extraScrapeIps;
  metricsNetworkHardening =
    if extraScrapeAllIpv4 then
      {
        IPAddressDeny = "any";
        IPAddressAllow = [ "localhost" ] ++ extraScrapeIps;
      }
    else
      { };

  ingestCidrSet = "{ ${lib.concatStringsSep ", " vcfg.logs.ingestAllowedCidrs} }";
in
{
  options.medinix.victoria = {
    enable = lib.mkEnableOption "VictoriaLogs & VictoriaMetrics Observability-Backend (Opt-in)";

    retention = lib.mkOption {
      type = lib.types.str;
      default = "30d";
      description = "Aufbewahrungsdauer fuer VictoriaLogs und VictoriaMetrics (z. B. 30d).";
    };

    logs = {
      port = lib.mkOption {
        type = lib.types.port;
        default = 9428;
        description = "Loopback-Port (127.0.0.1) fuer VictoriaLogs UI, Query und lokalen Ingest.";
      };

      ingestPort = lib.mkOption {
        type = lib.types.port;
        default = 9429;
        description = "LAN-Ingest-Port fuer systemd-journal-upload (nur aktiv wenn ingestAllowedCidrs != []).";
      };

      ingestAllowedCidrs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Erlaubte Quell-CIDRs fuer LAN-Log-Ingest via systemd-journal-upload (leer = kein LAN-Listener).";
      };
    };

    metrics = {
      port = lib.mkOption {
        type = lib.types.port;
        default = 8428;
        description = "Loopback-Port (127.0.0.1) fuer VictoriaMetrics (vmui / Query).";
      };

      scrapeInterval = lib.mkOption {
        type = lib.types.str;
        default = "30s";
        description = "Globales Scrape-Intervall fuer VictoriaMetrics.";
      };

      extraScrapeTargets = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Zusaetzliche Prometheus-Scrape-Ziele (z. B. [ \"198.51.100.10:9100\" ]).";
      };
    };
  };

  config = lib.mkIf (cfg.enable && vcfg.enable) (
    lib.mkMerge [
      {
        services.victorialogs = {
          enable = true;
          listenAddress = "127.0.0.1:${toString vcfg.logs.port}";
          extraOptions = [
            "-retentionPeriod=${vcfg.retention}"
          ];
        };

        services.victoriametrics = {
          enable = true;
          listenAddress = "127.0.0.1:${toString vcfg.metrics.port}";
          retentionPeriod = vcfg.retention;
          prometheusConfig = {
            global.scrape_interval = vcfg.metrics.scrapeInterval;
            scrape_configs = exportarrScrapeConfigs ++ localNodeScrape ++ extraScrape;
          };
        };

        systemd.services.victorialogs.serviceConfig = {
          CapabilityBoundingSet = lib.mkDefault "";
          AmbientCapabilities = lib.mkDefault "";
          NoNewPrivileges = lib.mkDefault true;
          ProtectSystem = lib.mkForce "strict";
          ProtectHome = lib.mkDefault true;
          PrivateTmp = lib.mkDefault true;
          PrivateDevices = lib.mkDefault true;
          ProtectKernelTunables = lib.mkDefault true;
          ProtectKernelModules = lib.mkDefault true;
          ProtectControlGroups = lib.mkDefault true;
          ProtectClock = lib.mkDefault true;
          ProtectKernelLogs = lib.mkDefault true;
          ProtectHostname = lib.mkDefault true;
          RestrictNamespaces = lib.mkDefault true;
          LockPersonality = lib.mkDefault true;
          MemoryDenyWriteExecute = lib.mkDefault true;
          RestrictSUIDSGID = lib.mkDefault true;
          RestrictRealtime = lib.mkDefault true;
          RestrictAddressFamilies = lib.mkDefault [
            "AF_INET"
            "AF_INET6"
          ];
          SystemCallFilter = lib.mkDefault [
            "@system-service"
            "~@privileged"
            "~@resources"
          ];
          SystemCallArchitectures = lib.mkDefault "native";
          UMask = lib.mkDefault "0077";
          IPAddressDeny = "any";
          IPAddressAllow = [ "localhost" ];
        };

        systemd.services.victoriametrics.serviceConfig = {
          CapabilityBoundingSet = lib.mkDefault "";
          AmbientCapabilities = lib.mkDefault "";
          NoNewPrivileges = lib.mkDefault true;
          ProtectSystem = lib.mkForce "strict";
          ProtectHome = lib.mkDefault true;
          PrivateTmp = lib.mkDefault true;
          PrivateDevices = lib.mkDefault true;
          ProtectKernelTunables = lib.mkDefault true;
          ProtectKernelModules = lib.mkDefault true;
          ProtectControlGroups = lib.mkDefault true;
          ProtectClock = lib.mkDefault true;
          ProtectKernelLogs = lib.mkDefault true;
          ProtectHostname = lib.mkDefault true;
          RestrictNamespaces = lib.mkDefault true;
          LockPersonality = lib.mkDefault true;
          MemoryDenyWriteExecute = lib.mkDefault true;
          RestrictSUIDSGID = lib.mkDefault true;
          RestrictRealtime = lib.mkDefault true;
          RestrictAddressFamilies = lib.mkDefault [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          SystemCallFilter = lib.mkDefault [
            "@system-service"
            "~@privileged"
            "~@resources"
          ];
          SystemCallArchitectures = lib.mkDefault "native";
          UMask = lib.mkDefault "0077";
        }
        // metricsNetworkHardening;
      }

      # Optionaler, CIDR-gepinnter LAN-Ingest fuer systemd-journal-upload (HTTP/1.1)
      (lib.mkIf (vcfg.logs.ingestAllowedCidrs != [ ]) {
        systemd.sockets.medinix-victorialogs-ingest = {
          description = "LAN-Ingest-Socket fuer VictoriaLogs (nur erlaubte CIDRs via nftables)";
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenStream = "0.0.0.0:${toString vcfg.logs.ingestPort}";
            FreeBind = true;
          };
        };

        systemd.services.medinix-victorialogs-ingest = {
          description = "socket-proxyd: LAN:${toString vcfg.logs.ingestPort} -> VictoriaLogs 127.0.0.1:${toString vcfg.logs.port}";
          requires = [
            "medinix-victorialogs-ingest.socket"
            "victorialogs.service"
          ];
          after = [
            "medinix-victorialogs-ingest.socket"
            "victorialogs.service"
          ];
          serviceConfig = {
            ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min 127.0.0.1:${toString vcfg.logs.port}";
            DynamicUser = true;
            User = "victorialogs-ingest";
            Group = "victorialogs-ingest";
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
            IPAddressDeny = "any";
            IPAddressAllow = [ "localhost" ] ++ vcfg.logs.ingestAllowedCidrs;
          };
        };

        networking.firewall.extraInputRules = ''
          ip saddr ${ingestCidrSet} tcp dport ${toString vcfg.logs.ingestPort} accept
        '';

        medinix.security.zones.extraLanInputRules = [
          "ip saddr ${ingestCidrSet} tcp dport ${toString vcfg.logs.ingestPort} counter accept"
        ];
      })
    ]
  );
}
