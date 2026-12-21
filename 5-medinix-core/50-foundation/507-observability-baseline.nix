# ---
# id: "observability-baseline"
# kind: module
# num: 507
# title: "Generic observability baseline: journal upload and node exporter"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "site-reliability-engineering"]
# upstream: "intern"
# ---
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix;
  # Allgemeine Standardwerte (keine Host-Policy).
  loopbackV4 = "127.0.0.1";
  defaultNodeExporterPort = 9100;
  baselineActive = cfg.baseline.enable || cfg.enable;
  journalTls = lib.hasPrefix "https://" cfg.observability.journalUpload.url;
  journalUploadTls = journalTls || cfg.observability.journalUpload.discovery.enable;
  collectorDropin = "/run/systemd/journal-upload.conf.d/10-medinix-collector.conf";
  df = import ../lib/framework.nix { inherit lib; };
  # Statisches Konto statt DynamicUser (Soft-Constraint 2026-12-21).
  journalIdent = df.deriveIdentity "systemd-journal-upload" 507;
in
{
  options.medinix.observability.journalUpload = {
    enable = lib.mkEnableOption "Natives systemd-journal-upload Richtung VictoriaLogs (/insert/journald, HTTPS mit Vertrauensanker; HTTP nur Loopback auf der Server-Rolle)";
    url = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Ziel-URL fuer systemd-journal-upload (z. B. https://127.0.0.1:9429/insert/journald auf dem Server oder https://<collector>.local:9429/insert/journald).";
    };
    trustedCertificateFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Pfad zu einer oeffentlichen CA-/Server-Zertifikatsdatei fuer HTTPS-Pinning (TrustedCertificateFile=).";
    };
    trustAnchorPem = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Deklarativer PEM-Vertrauensanker fuer HTTPS-Pinning; wird als schreibgeschuetzte Datei eingebunden.";
    };
    discovery = {
      enable = lib.mkEnableOption "DNS-SD-Discovery des Telemetrie-Collectors mit TLS-Pin-Pruefung";
      serviceType = lib.mkOption {
        type = lib.types.str;
        default = "_medinix-collector._tcp";
        description = "DNS-SD-Servicetyp der Collector-Faehigkeit.";
      };
      domain = lib.mkOption {
        type = lib.types.str;
        default = "local";
        description = "DNS-SD-Domaene fuer mDNS (ohne fuehrenden Punkt).";
      };
    };
  };

  options.medinix.observability.nodeExporter = {
    enable = lib.mkEnableOption "Prometheus node_exporter fuer Host-Metriken";
    port = lib.mkOption {
      type = lib.types.port;
      default = defaultNodeExporterPort;
      description = "TCP-Port fuer node_exporter.";
    };
    allowedCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Erlaubte Quell-CIDRs fuer LAN-Scrapes (leer = nur 127.0.0.1).";
    };
  };

  config = lib.mkMerge [
    # ── Natives systemd-journal-upload (alle Rollen inkl. player) ──────────
    (lib.mkIf (baselineActive && cfg.observability.journalUpload.enable) {
      users.groups.systemd-journal-upload.gid = journalIdent.uid;
      users.users.systemd-journal-upload = {
        inherit (journalIdent) uid;
        group = "systemd-journal-upload";
        extraGroups = [ "systemd-journal" ];
        isSystemUser = true;
        home = "/var/lib/systemd/journal-upload";
      };
      assertions = [
        {
          assertion =
            cfg.observability.journalUpload.discovery.enable || cfg.observability.journalUpload.url != "";
          message = "[mediNix/observability] medinix.observability.journalUpload.enable erfordert eine Ziel-URL oder aktivierte Discovery.";
        }
        {
          assertion =
            !(
              cfg.observability.journalUpload.trustAnchorPem != ""
              && cfg.observability.journalUpload.trustedCertificateFile != null
            );
          message = "[mediNix/observability] trustAnchorPem und trustedCertificateFile duerfen nicht gleichzeitig gesetzt sein.";
        }
        {
          assertion =
            !cfg.observability.journalUpload.discovery.enable
            || cfg.observability.journalUpload.trustAnchorPem != ""
            || cfg.observability.journalUpload.trustedCertificateFile != null;
          message = "[mediNix/observability] journalUpload.discovery.enable erfordert einen TLS-Vertrauensanker.";
        }
        {
          assertion =
            !journalTls
            || cfg.observability.journalUpload.trustAnchorPem != ""
            || cfg.observability.journalUpload.trustedCertificateFile != null;
          message = "[mediNix/observability] Eine https-Ziel-URL erfordert einen TLS-Vertrauensanker.";
        }
        {
          assertion =
            let
              url = cfg.observability.journalUpload.url;
              loopbackHttp = builtins.match "http://127\\.0\\.0\\.1(:[0-9]+)?(/.*)?" url != null;
            in
            url == ""
            || lib.hasPrefix "https://" url
            || (
              lib.elem (cfg.role or "") [
                "server"
                "observer"
              ]
              && loopbackHttp
            );
          message = "[mediNix/observability] journalUpload.url muss https:// verwenden (http:// nur fuer explizites 127.0.0.1 auf Server-/Observer-Rolle).";
        }
      ];

      services.journald.upload = {
        enable = true;
        settings.Upload = {
          URL = cfg.observability.journalUpload.url;
        }
        // lib.optionalAttrs (cfg.observability.journalUpload.trustAnchorPem != "") {
          TrustedCertificateFile = toString (
            pkgs.writeText "medinix-journal-upload-trust-anchor.pem" cfg.observability.journalUpload.trustAnchorPem
          );
        }
        // lib.optionalAttrs (cfg.observability.journalUpload.trustedCertificateFile != null) {
          TrustedCertificateFile = cfg.observability.journalUpload.trustedCertificateFile;
        }
        // lib.optionalAttrs journalUploadTls {
          ServerCertificateFile = "-";
          ServerKeyFile = "-";
        };
      };

      systemd.services.systemd-journal-upload.serviceConfig = {
        User = lib.mkDefault "systemd-journal-upload";
        Group = lib.mkDefault "systemd-journal-upload";
        DynamicUser = lib.mkForce false;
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
        TimeoutStopSec = 10;
      };
      systemd.services.systemd-journal-upload.unitConfig =
        lib.mkIf cfg.observability.journalUpload.discovery.enable
          {
            ConditionPathExists = collectorDropin;
          };
    })

    # ── Collector-Discovery (DNS-SD) mit TLS-Pin-Pruefung ────────────────
    (lib.mkIf
      (
        baselineActive
        && cfg.observability.journalUpload.enable
        && cfg.observability.journalUpload.discovery.enable
      )
      (
        let
          ju = cfg.observability.journalUpload;
          trustAnchorFile =
            if ju.trustAnchorPem != "" then
              toString (pkgs.writeText "medinix-journal-upload-trust-anchor.pem" ju.trustAnchorPem)
            else
              ju.trustedCertificateFile or "";
          caFile = trustAnchorFile;
          resolver = pkgs.writeShellApplication {
            name = "medinix-collector-resolve";
            runtimeInputs = with pkgs; [
              systemd
              curl
              coreutils
              gawk
              gnugrep
            ];
            text = ''
              set -euo pipefail
              service_type=${lib.escapeShellArg ju.discovery.serviceType}
              domain=${lib.escapeShellArg ju.discovery.domain}
              ca=${lib.escapeShellArg caFile}
              ptr="$service_type.$domain"
              dropin_dir="/run/systemd/journal-upload.conf.d"
              dropin="$dropin_dir/10-medinix-collector.conf"
              instances="$(resolvectl query --cache=no --type=PTR "$ptr" 2>/dev/null | awk '$2 == "IN" && $3 == "PTR" { print $4 }' | sort -u || true)"
              chosen=""
              cert_args=(--cacert "$ca")
              mapfile -t instance_list <<< "$instances"
              for instance in "''${instance_list[@]}"; do
                if [ -z "$instance" ]; then
                  continue
                fi
                srv="$(resolvectl query --cache=no --type=SRV "$instance" 2>/dev/null | awk '$2 == "IN" && $3 == "SRV" { print $6, $7 }' | head -n 1 || true)"
                if [ -z "$srv" ]; then
                  continue
                fi
                port="''${srv%% *}"
                target="''${srv#* }"
                target="''${target%.}"
                if [ -z "$port" ] || [ -z "$target" ]; then
                  continue
                fi
                url="https://$target:$port/insert/journald"
                if curl --silent --show-error --fail --max-time 4 "''${cert_args[@]}" "https://$target:$port/health" >/dev/null 2>&1; then
                  chosen="$url"
                  break
                fi
              done
              if [ -z "$chosen" ]; then
                echo "collector-discovery: no verified candidate; keeping last target"
                exit 0
              fi
              desired="$(printf '[Upload]\nURL=%s\n' "$chosen")"
              if [ -f "$dropin" ] && [ "$(cat "$dropin")" = "$desired" ]; then
                echo "collector-discovery: unchanged $chosen"
                exit 0
              fi
              printf '%s\n' "$desired" > "$dropin"
              chmod 0644 "$dropin"
              systemctl restart systemd-journal-upload.service
              echo "collector-discovery: using $chosen"
            '';
          };
        in
        {
          systemd.tmpfiles.rules = [
            "d /run/systemd/journal-upload.conf.d 0755 root root -"
          ];
          systemd.services.medinix-collector-resolve = {
            description = "DNS-SD-Discovery des Telemetrie-Collectors mit TLS-Pruefung";
            wantedBy = [ "multi-user.target" ];
            wants = [ "network-online.target" ];
            after = [ "network-online.target" ];
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${resolver}/bin/medinix-collector-resolve";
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
              ReadWritePaths = [ "/run/systemd/journal-upload.conf.d" ];
              UMask = "0022";
            };
          };
          # Kein 20-s-Polling: Discovery laeuft beim Booten und ereignisgesteuert
          # bei Netzwerkstatus-Wechseln (systemd-networkd).
          services.networkd-dispatcher = {
            enable = true;
            rules."medinix-collector-resolve" = {
              onState = [
                "routable"
                "configured"
              ];
              script = ''
                #!/bin/sh
                ${pkgs.systemd}/bin/systemctl --no-block restart medinix-collector-resolve.service || true
              '';
            };
          };
        }
      )
    )

    # ── Prometheus node_exporter (alle Rollen inkl. player, CIDR-gepinnt) ──
    (lib.mkIf (baselineActive && cfg.observability.nodeExporter.enable) (
      let
        ne = cfg.observability.nodeExporter;
        cidrSet = "{ ${lib.concatStringsSep ", " ne.allowedCidrs} }";
      in
      {
        services.prometheus.exporters.node = {
          enable = true;
          inherit (ne) port;
          listenAddress = if ne.allowedCidrs == [ ] then loopbackV4 else "0.0.0.0";
          openFirewall = false;
        };

        systemd.services.prometheus-node-exporter.serviceConfig = {
          CapabilityBoundingSet = lib.mkForce "";
          AmbientCapabilities = lib.mkDefault "";
          NoNewPrivileges = lib.mkDefault true;
          ProtectHome = lib.mkForce true;
          PrivateTmp = lib.mkDefault true;
          ProtectKernelModules = lib.mkForce true;
          ProtectControlGroups = lib.mkForce true;
          ProtectClock = lib.mkForce true;
          ProtectKernelLogs = lib.mkDefault true;
          ProtectHostname = lib.mkDefault true;
          RestrictNamespaces = lib.mkDefault true;
          LockPersonality = lib.mkDefault true;
          MemoryDenyWriteExecute = lib.mkDefault true;
          RestrictSUIDSGID = lib.mkDefault true;
          RestrictRealtime = lib.mkDefault true;
          RestrictAddressFamilies = lib.mkForce [
            "AF_INET"
            "AF_INET6"
            "AF_NETLINK"
          ];
          SystemCallFilter = lib.mkForce [
            "@system-service"
            "~@privileged"
          ];
          SystemCallErrorNumber = lib.mkDefault "EPERM";
          SystemCallArchitectures = lib.mkDefault "native";
          UMask = lib.mkForce "0077";
          IPAddressDeny = "any";
          IPAddressAllow = [ "localhost" ] ++ ne.allowedCidrs;
        };

        networking.firewall.extraInputRules = lib.mkIf (ne.allowedCidrs != [ ]) ''
          ip saddr ${cidrSet} tcp dport ${toString ne.port} accept
        '';

        medinix.security.zones.extraLanInputRules = lib.mkIf (ne.allowedCidrs != [ ]) [
          "ip saddr ${cidrSet} tcp dport ${toString ne.port} counter accept"
        ];
      }
    ))

  ];
}
