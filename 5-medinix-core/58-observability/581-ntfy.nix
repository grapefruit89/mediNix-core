# ---
# id: "ntfy"
# kind: module
# num: 581
# title: "ntfy — internal notification backend"
# status: active
# anchors: ["andon", "least-privilege"]
# upstream: "github:binwiederhier/ntfy"
# changelog: "https://github.com/binwiederhier/ntfy/releases"
# version_source: "nixpkgs"
# provides: ["ntfy"]
# package: "ntfy-sh"
# ---
# Loopback only. accessGroup=internal. ntfy itself is read-write; Caddy is the wall.
#
# TODO(#27 / S-56, ungetestet): Grundstein fuer Arr-/Jellyfin-Benachrichtigungen
# an ntfy. Nur zwei Zieltypen uebernehmen (`webhook` + `ntfy`), angebunden an den
# vorhandenen UDS/Socket-proxyd-Pfad; Secrets ausschliesslich als Credential-
# Referenz, keine Klartext-Webhook-URLs im Store. Test (Alert aus Sonarr/Jellyfin
# erreicht Topic) und Zieltyp-Sync folgen spaeter in arr-provision.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.observability.ntfy;
  svc = config.medinix;
  active = svc.observability.central.active && cfg.enable;
  meta = config.medinix.manifest.ntfy;
  sockPath = "/run/ntfy/ntfy.sock";
  inherit (meta) uid stateDir;
  conn = import ../lib/service-factory.nix { inherit lib config pkgs; };
  # EIN Produzent (Vhost-Override gewinnt). Vorher stand hier das MANIFEST
  # zuerst — also die umgekehrte Prioritaet zum restlichen Ingress.
  ntfyGroup = (import ../lib/ingress-access.nix { inherit lib; }).accessGroupOf svc "ntfy" (
    config.medinix.manifest.ntfy or { }
  );

  alertScript = pkgs.writeShellScript "send-ntfy-crash-alert" ''
    UNIT_NAME="''${1:-unknown}"
    ${pkgs.curl}/bin/curl -sf \
      -H "Title: [mediNix] Unit Failure: $UNIT_NAME" \
      -H "Priority: high" \
      -H "Tags: warning,skull" \
      -d "Dienst $UNIT_NAME ist auf Host unerwartet abgestürzt!" \
      --unix-socket "${sockPath}" \
      "http://localhost/alerts" || true
  '';
in
{
  # _2 security
  config = lib.mkMerge [
    (lib.mkIf active {
      # Konfiguration deklarativ rendern. Ersetzt services.ntfy-sh, dessen Unit
      # DynamicUser = true setzt (verletzt locked_invariants: DynamicUser = false,
      # UID = Port = 5810) und ProtectSystem = "full" erzwingt.
      environment.etc."ntfy/server.yml".source = (pkgs.formats.yaml { }).generate "ntfy-server.yml" {
        base-url = cfg.baseUrl;
        listen-http = "-";
        listen-unix = sockPath;
        cache-file = "${stateDir}/cache.db";
        attachment-cache-dir = "${stateDir}/attachments";
        auth-default-access = "read-write";
      };
    })

    # _8 observability
    # Systemd OnFailure crash notifier template (alert-ntfy@)
    # Nur wenn ntfy laeuft: die Unit braucht die Gruppe "ntfy" und den UDS aus
    # diesem Modul. Ohne ntfy scheiterte sie mit "Failed to determine
    # supplementary groups: No such process" (DynamicUser + fehlende Gruppe) und
    # hinterliess bei JEDEM Dienstausfall eine zusaetzliche failed Unit.
    (lib.mkIf active {
      systemd.services."alert-ntfy@" = {
        description = "mediNix Failure Notifier für %i";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${alertScript} %i";
          # Statisches ntfy-Konto (Engine/Manifest) statt DynamicUser.
          User = "ntfy";
          Group = "ntfy";
          SupplementaryGroups = [ "ntfy" ];
          PrivateTmp = true;
        };
      };
    })

    (lib.mkIf active {
      systemd.mounts = [
        {
          what = "tmpfs";
          where = stateDir;
          type = "tmpfs";
          options = "size=256M,mode=0750,uid=${toString uid},gid=${toString uid}";
        }
      ];

      # Der tmpfs-Mount haengt am State-Verzeichnis -> Unit erst danach starten.
      systemd.services.ntfy.unitConfig.RequiresMountsFor = [ stateDir ];

      medinix.manifest.ntfy = {
        packageVersion = pkgs.ntfy-sh.version;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "ntfy";
        unitName = "ntfy";
        transport = "uds";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "internal";
        upstreamType = "uds";
        socketPath = sockPath;

        ui = {
          title = "ntfy";
          description = "Internal notification backend";
          icon = "ntfy";
          group = "Observability";
        };

        monitoring = {
          enable = false;
          type = "none";
        };

        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "Alerting Backend für systemd und Gatus.";
        };
      };

      # Gatus kann keinen Unix-Socket ansprechen (Go-HTTP-Client). Statt ntfy
      # wieder auf TCP lauschen zu lassen, gibt es eine reine Loopback-Bruecke:
      # socket-proxyd haengt am Socket und leitet jede Verbindung an den
      # ntfy-UDS. Nur reg.ip, nur solange Gatus/*arr laufen.
      systemd.sockets."ntfy-http" = {
        description = "Loopback-HTTP-Bruecke zu ntfy (Gatus & *arr-Alerts)";
        wantedBy = [ "sockets.target" ];
        socketConfig = {
          ListenStream = "${meta.ip}:${toString meta.derivedPort}";
          Accept = false;
        };
      };

      systemd.services."ntfy-http" = {
        description = "socket-proxyd: ${meta.ip}:${toString meta.derivedPort} -> ${sockPath}";
        requires = [ "ntfy-http.socket" ];
        after = [ "ntfy.service" ];
        serviceConfig = {
          ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min ${sockPath}";
          User = "ntfy";
          Group = "ntfy";
          SupplementaryGroups = [ "ntfy" ];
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
          IPAddressDeny = "any";
          IPAddressAllow = [ "localhost" ];
        };
      };
    })

    # Unit nativ ueber die Factory: UPG (User = ntfy), Profil network.
    # Unit-Name ist jetzt "ntfy" statt "ntfy-sh", damit Unit,
    # Manifest-Schluessel und Systembenutzer identisch heissen.
    (lib.mkIf active (conn {
      name = "ntfy";
      ownsAccount = false;
      inherit uid stateDir;
      execStart = "${pkgs.ntfy-sh}/bin/ntfy serve -c /etc/ntfy/server.yml --listen-unix-mode 0770";
      profile = "network";
      extraConfig = {
        RuntimeDirectory = "ntfy";
        RuntimeDirectoryMode = "0770";
        UMask = "0007";
      };
    }))

    # _9 guardrails
    (lib.mkIf active {
      assertions = [
        {
          assertion =
            !lib.elem ntfyGroup [
              "public"
              "stream"
              "idp"
            ];
          message = ''
            [mediNix] ntfy is an internal backend. accessGroup must stay internal or none.
            auth-default-access is read-write. WAN exposure would be unauthenticated.
          '';
        }
      ];
    })
  ];
}
