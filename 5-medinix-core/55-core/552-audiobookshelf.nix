# ---
# id: "audiobookshelf"
# kind: module
# num: 552
# title: "Audiobookshelf"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "github:advplyr/audiobookshelf"
# changelog: "https://github.com/advplyr/audiobookshelf/releases"
# version_source: "nixpkgs"
# provides: ["audiobookshelf"]
# package: "audiobookshelf"
# ---
# AUTH-KETTE (ADR-51): NATIVES OIDC gegen Pocket ID (Stufe 1, bevorzugt).
# accessGroup = "stream" ist nur Routing (kein Caddy-forward_auth). Die App
# authentifiziert selbst per OIDC; niemals auf allowUnauthenticated umbauen.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.audiobookshelf;
  svc = config.medinix;
  meta = config.medinix.manifest.audiobookshelf;

  inherit (meta)
    port
    stateDir
    ip
    sharedGid
    ;
  creds = import ../lib/creds.nix { inherit lib; };
  metadataDir = "${svc.storage.metadataDir}/audiobookshelf";
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib; };

  package = if cfg.package != null then cfg.package else pkgs.audiobookshelf;

  # RT-2 (first-run race): `stream` = WAN ohne Proxy-Auth. Audiobookshelf hat
  # KEINE env-basierte Admin-Erstellung — der erste Besucher des offenen
  # Setup-Screens wird Root-User.
  exposedWan = builtins.elem meta.accessGroup [
    "stream"
    "public"
    "idp"
  ];

  # Assertion helpers (hoisted from the _9 body: no let in the sectioned body).
  audiobookshelfReadWritePaths = lib.toList (
    config.systemd.services.audiobookshelf.serviceConfig.ReadWritePaths or [ ]
  );
  audiobookshelfInsideMediaRoot =
    entry:
    lib.hasPrefix (lib.removeSuffix "/" (toString svc.storage.mediaRoot) + "/") (
      lib.removeSuffix "/" (lib.removePrefix "-" (toString entry)) + "/"
    );
in
{
  # _0 foundation
  options.medinix.audiobookshelf = {
    enable = lib.mkEnableOption "Audiobookshelf Server";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionales Paket-Override für Audiobookshelf.
        null = NixOS-Modul-Default aus nixpkgs.
      '';
    };

    enableQuickSync = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        NOTE (misnomer): enableQuickSync benennt Intel QSV Transcode-Mapping.
        In mediNix-core zeigt dies korrekt auf Audiobookshelf-Hardware-Zugriff.
      '';
    };

    setupCompleted = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Explizite Bestätigung, dass der Root-User über den First-Run-Setup
        erstellt wurde. Prozedur: vHost auf accessGroup = "internal"
        (LAN-only) deployen, Setup in der Web-UI abschließen, danach erst auf
        stream exponieren und diesen Schalter setzen. Ohne Bestätigung ist
        ein WAN-exponiertes Audiobookshelf ein Build-Fehler — der erste
        Besucher des offenen Setup-Screens würde sonst zum Root-User.
      '';
    };
  };

  options.medinix.ports.audiobookshelf = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "audiobookshelf" (
        (import ../lib/programm-register.nix).numOf "audiobookshelf"
      )).derivedPort;
    description = "Port für audiobookshelf (Num × 10, ADR-50).";
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.audiobookshelf.serviceConfig.User = "audiobookshelf";
      systemd.services.audiobookshelf.serviceConfig.Group = "audiobookshelf"; # UPG (ADR-0000 §4): media nur als Supplementary
      systemd.services.audiobookshelf.serviceConfig.UMask = "0002";
      systemd.services.audiobookshelf.serviceConfig.SupplementaryGroups = [ "media" ];
      systemd.services.audiobookshelf.serviceConfig.InaccessiblePaths = [ "-${creds.storeDir}" ];
      systemd.services.audiobookshelf.serviceConfig.SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
      # users.users.audiobookshelf besitzt die Engine (50-foundation/501-decimal-engine.nix, UPG).
      users.groups.media.gid = sharedGid;
    })

    # _5 core
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.audiobookshelf = {
        packageVersion = package.version or null;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "audiobookshelf";
        needsSharedGroup = true; # Bibliothek lesen, D5
        unitName = "audiobookshelf";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "nodejs";
        accessGroup = "stream";
        pocketIdGroupRestricted = false;
        pocketIdGroups = [ ];
        authMode = "oidc-native";

        ui = {
          title = "Audiobookshelf";
          description = "Hörbuch- und Podcast-Streaming";
          icon = "audiobookshelf";
          group = "Media";
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/healthcheck";
          expectedStatus = 200;
        };

        ops = {
          priority = "medium";
          ramBudget = "1G";
          notes = "Hörbuch- und Podcast-Server.";
        };
      };
    }

    # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
    (lib.mkIf cfg.enable {
      systemd.services.audiobookshelf = {
        after = [ "network-online.target" ];
        requires = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = lib.mkMerge [
          profiles.nodejs
          memoryPolicy.audiobookshelf
          {
            ExecStart = "${package}/bin/audiobookshelf";
            ReadWritePaths = [
              stateDir
              metadataDir
            ];
            BindReadOnlyPaths = [ "${svc.storage.mediaRoot}/audiobooks:${svc.storage.mediaRoot}/audiobooks" ];
          }
        ];
        environment = {
          PORT = toString port;
          HOST = ip;
          CONFIG_PATH = stateDir;
          METADATA_PATH = metadataDir;
          AUDIOBOOKS_PATH = "${svc.storage.mediaRoot}/audiobooks";
        };
      };
    })

    # _7 maintenance
    (lib.mkIf cfg.enable {
      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 audiobookshelf audiobookshelf -"
        "d '${metadataDir}' 0775 audiobookshelf audiobookshelf -"
      ];
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion =
            meta.authMode == "oidc-native"
            && meta.accessGroup == "stream"
            && !(meta.allowUnauthenticated or false)
            && (config.medinix.ingress.vhosts.audiobookshelf.allowUnauthenticated or null) != true;
          message = ''
            [mediNix/552-audiobookshelf] Audiobookshelf hat natives OIDC gegen
            Pocket ID (ADR-51 Stufe 1) und bleibt auf accessGroup = "stream"
            ohne allowUnauthenticated/forward_auth. Kein Rueckfall auf Proxy-
            oder App-Login.
          '';
        }
        {
          assertion = !exposedWan || cfg.setupCompleted;
          message = ''
            [mediNix] audiobookshelf is on the WAN stream vhost (no proxy auth)
            and its first-run setup screen is OPEN — any first visitor would
            become the root user (Audiobookshelf has no env-based admin pre-seed).
            Procedure: keep medinix.ingress.vhosts."audiobookshelf".accessGroup =
            "internal" (LAN-only, CIDR abort) while you complete the initial
            setup in the web UI, then set medinix.audiobookshelf.setupCompleted
            = true before exposing it as stream.
          '';
        }
        # A-93: Wiedergabe heisst LESEN. Die Bibliothek haengt als
        # BindReadOnlyPaths an der Unit; schreibbar sind nur stateDir (DB/HLS-
        # Cache) und metadataDir (Cover). Ein ReadWritePaths-Eintrag unter
        # storage.mediaRoot wuerde die Tier-C-Grenze (G2) unterlaufen.
        {
          assertion = !(lib.any audiobookshelfInsideMediaRoot audiobookshelfReadWritePaths);
          message = ''
            [mediNix/552-audiobookshelf] ARCHITEKTUR-VERLETZUNG: Die Medienbibliothek
            (${toString svc.storage.mediaRoot}) steht in ReadWritePaths der Unit.
            Audiobookshelf ist ein Wiedergabe-Dienst und bekommt die Bibliothek nur
            lesend (BindReadOnlyPaths); schreibbar sind stateDir und metadataDir
            (Anti-Pattern A-93).
          '';
        }
      ];
    })
  ];
}
