# ---
# id: "victoria"
# kind: module
# num: 580
# title: "VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580)"
# status: active
# anchors: ["least-privilege", "defense-in-depth"]
# upstream: "github:VictoriaMetrics/VictoriaMetrics"
# changelog: "https://github.com/VictoriaMetrics/VictoriaMetrics/releases"
# version_source: "nixpkgs"
# ---
# Zentrales Observability-Backend auf dem Server (role = "server", Opt-in):
#   - VictoriaLogs: Web-UI/Query und lokaler Ingest (systemd-journal-upload,
#     /insert/journald) strikt auf 127.0.0.1. Kein LAN-Listener mehr:
#     eine unauthentifizierte LAN-Exposition der Query-/Delete-API ist
#     verboten (Befund 2026-12-21). TLS bleibt fuer den Loopback-Port
#     optional (collector.crt), standardmaessig HTTP auf 127.0.0.1.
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
  df = import ../lib/framework.nix { inherit lib; };
  # Statische Konten statt DynamicUser (Soft-Constraint 2026-12-21): feste
  # UIDs aus dem Dezimalrahmen-Band, damit State-Dirs/Rechte deterministisch
  # bleiben. 580/588 sind Helfer-Slots ohne Manifest-Dienst.
  vlogsIdent = df.deriveIdentity "victorialogs" 580;
  vmetricsIdent = df.deriveIdentity "victoriametrics" (
    (import ../lib/programm-register.nix).numOf "victoriametrics"
  );

  exportarrServices = lib.filterAttrs (
    _: m: m.enable && (m.metrics.enable or false) && (m.metrics.type or "none") == "exportarr"
  ) (config.medinix.manifest or { });

  exportarrScrapeConfigs = lib.mapAttrsToList (name: m: {
    job_name = "exportarr-${name}";
    static_configs = [
      {
        targets = [ "${m.ip}:${toString (8000 + m.num)}" ];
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
  allowedLanCidrs = cfg.cluster.lanCidrs or [ ];
  metricsNetworkHardening =
    if extraScrapeAllIpv4 then
      {
        IPAddressDeny = "any";
        IPAddressAllow = [ "localhost" ] ++ extraScrapeIps;
      }
    else
      {
        IPAddressDeny = "any";
        IPAddressAllow = [ "localhost" ] ++ allowedLanCidrs;
      };

  ingestTls = vcfg.logs.tls.enable;
  collectorTlsDir = "/var/lib/medinix/tls";
  collectorTlsCert = "${collectorTlsDir}/collector.crt";
  collectorTlsKeySealed = "/var/lib/medinix/secrets/medinix-collector-tls-key.encrypted";
  collectorTlsCertCred = "/run/credentials/victorialogs.service/medinix-collector-tls-cert";
  collectorTlsKeyCred = "/run/credentials/victorialogs.service/medinix-collector-tls-key";
  collectorTlsInit = pkgs.writeShellApplication {
    name = "medinix-collector-tls-init";
    runtimeInputs = with pkgs; [
      coreutils
      openssl
      systemd
    ];
    text = ''
      set -euo pipefail
      cert=${lib.escapeShellArg collectorTlsCert}
      sealed=${lib.escapeShellArg collectorTlsKeySealed}
      host="$(uname -n)"
      if [ ! -s "$cert" ] || [ ! -s "$sealed" ]; then
        install -d -m 0755 ${lib.escapeShellArg collectorTlsDir}
        install -d -m 0700 "$(dirname "$sealed")"
        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT
        openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes \
          -keyout "$tmp/key" -out "$tmp/cert" -days 3650 \
          -subj "/CN=$host.local" \
          -addext "subjectAltName=DNS:$host.local,DNS:localhost,IP:127.0.0.1" \
          -addext "basicConstraints=critical,CA:TRUE" \
          -addext "keyUsage=critical,digitalSignature,keyEncipherment,keyCertSign" \
          -addext "extendedKeyUsage=serverAuth" >/dev/null 2>&1
        systemd-creds encrypt --with-key=host --name=medinix-collector-tls-key "$tmp/key" "$tmp/key.encrypted"
        install -m 0644 "$tmp/cert" "$cert"
        install -m 0600 "$tmp/key.encrypted" "$sealed"
      fi
    '';
  };
in
{
  # _0 foundation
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
        description = "Loopback-Port fuer VictoriaLogs UI, Query und lokalen Ingest.";
      };

      ingestPort = lib.mkOption {
        type = lib.types.port;
        default = 9429;
        description = "Loopback-Port fuer systemd-journal-upload (/insert/journald), nur mit tls.enable aktiv.";
      };

      tls.enable = lib.mkEnableOption "TLS (HTTPS) auf dem Loopback-Port von VictoriaLogs mit hostlokalem Zertifikat";
    };

    metrics = {
      port = lib.mkOption {
        type = lib.types.port;
        default = 8428;
        description = "Loopback-Port fuer VictoriaMetrics (vmui / Query).";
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

  # _8 observability
  config = lib.mkIf (cfg.observability.central.active && vcfg.enable) (
    lib.mkMerge [
      {
        assertions = [
          ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "victoriametrics"
            pkgs.victoriametrics.version
          )
          {
            assertion =
              !(vcfg.metrics.extraScrapeTargets != [ ] && !extraScrapeAllIpv4 && allowedLanCidrs == [ ]);
            message = "[mediNix/observability] extraScrapeTargets mit Hostnamen erfordern cluster.lanCidrs (IPAddressDeny=any bleibt fail-closed).";
          }
        ];

        # Statische Observer-Konten (kein DynamicUser). Die Engine erzeugt
        # keine Konten fuer VictoriaLogs/Metrics (kein Manifest-Dienst).
        users.groups.victorialogs.gid = vlogsIdent.uid;
        users.users.victorialogs = {
          inherit (vlogsIdent) uid;
          group = "victorialogs";
          isSystemUser = true;
          home = vlogsIdent.baseStateDir;
        };
        users.groups.victoriametrics.gid = vmetricsIdent.uid;
        users.users.victoriametrics = {
          inherit (vmetricsIdent) uid;
          group = "victoriametrics";
          isSystemUser = true;
          home = vmetricsIdent.baseStateDir;
        };

        services.victorialogs = {
          enable = true;
          # Ausschliesslich Loopback: keine unauthentifizierte Query-/Delete-
          # API im LAN oder auf 0.0.0.0. Die TLS-Variante bleibt fuer den
          # lokalen journal-upload-Pfad erhalten.
          listenAddress =
            if ingestTls then
              "127.0.0.1:${toString vcfg.logs.ingestPort}"
            else
              "127.0.0.1:${toString vcfg.logs.port}";
          extraOptions = [
            "-retentionPeriod=${vcfg.retention}"
          ]
          ++ lib.optionals ingestTls [
            "-tls"
            "-tlsCertFile=${collectorTlsCertCred}"
            "-tlsKeyFile=${collectorTlsKeyCred}"
          ];
        };

        systemd.services.medinix-collector-tls-init = lib.mkIf ingestTls {
          description = "Hostlokales TLS-Zertifikat fuer VictoriaLogs initialisieren";
          before = [ "victorialogs.service" ];
          requiredBy = [ "victorialogs.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${collectorTlsInit}/bin/medinix-collector-tls-init";
            StateDirectory = [ "medinix" ];
            StateDirectoryMode = "0755";
            # --with-key=host braucht kein TPM-Geraet; systemd-creds legt
            # /var/lib/systemd/credential.secret bei Bedarf selbst an.
            ReadWritePaths = [ "/var/lib/systemd" ];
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
            RestrictAddressFamilies = [ "AF_UNIX" ];
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
              "~@resources"
            ];
            SystemCallArchitectures = "native";
            UMask = "0077";
          };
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
          User = lib.mkDefault "victorialogs";
          Group = lib.mkDefault "victorialogs";
          DynamicUser = lib.mkForce false;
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
        }
        // lib.optionalAttrs ingestTls {
          LoadCredential = [ "medinix-collector-tls-cert:${collectorTlsCert}" ];
          LoadCredentialEncrypted = [ "medinix-collector-tls-key:${collectorTlsKeySealed}" ];
        }
        // lib.optionalAttrs (cfg.observability.tier == "lite") {
          MemoryHigh = lib.mkDefault "192M";
          MemoryMax = lib.mkDefault "256M";
        };

        systemd.services.victoriametrics.serviceConfig = {
          User = lib.mkDefault "victoriametrics";
          Group = lib.mkDefault "victoriametrics";
          DynamicUser = lib.mkForce false;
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
        // metricsNetworkHardening
        // lib.optionalAttrs (cfg.observability.tier == "lite") {
          MemoryHigh = lib.mkDefault "192M";
          MemoryMax = lib.mkDefault "256M";
        };
      }
    ]
  );
}
