# ---
# id: "navidrome"
# kind: module
# num: 553
# title: "Navidrome — Music Server"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "github:navidrome/navidrome"
# changelog: "https://github.com/navidrome/navidrome/releases"
# version_source: "nixpkgs"
# provides: ["navidrome"]
# package: "navidrome"
# ---
# AUTH-KETTE (ADR-51): KEIN natives OIDC (Upstream navidrome#858 not_planned).
# Deshalb Stufe 3: Caddy forward_auth (Pocket ID via 517) + ExtAuth-Header;
# accessGroup = "public", allowUnauthenticated per Assertion verboten.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.navidrome;
  svc = config.medinix;
  meta = config.medinix.manifest.navidrome;
  sockPath = "/run/navidrome/navidrome.sock";

  inherit (meta) stateDir sharedGid;
  creds = import ../lib/creds.nix { inherit lib; };
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib; };

  package = if cfg.package != null then cfg.package else pkgs.navidrome;

  # RT-2 (first-run race): WAN-Exposure (public/stream/idp) und Navidromes
  # erster Aufruf zeigt einen offenen Setup-Screen.
  exposedWan = builtins.elem meta.accessGroup [
    "stream"
    "public"
    "idp"
  ];
  adminCred = cfg.adminPasswordCredential;

  # Assertion helpers (hoisted from the _9 body: no let in the sectioned body).
  navidromeReadWritePaths =
    lib.toList (config.systemd.services.navidrome.serviceConfig.ReadWritePaths or [ ]);
  navidromeInsideMediaRoot = entry:
    lib.hasPrefix (lib.removeSuffix "/" (toString svc.storage.mediaRoot) + "/")
      (lib.removeSuffix "/" (lib.removePrefix "-" (toString entry)) + "/");
in
{
  # _0 foundation
  options.medinix.navidrome = {
    enable = lib.mkEnableOption "Navidrome Music Server";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionales Paket-Override für Navidrome.
        null = NixOS-Modul-Default aus nixpkgs.
      '';
    };

    adminPasswordCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Pfad zur .cred-Datei (systemd-creds, TPM-versiegelt) mit dem initialen
        Navidrome-Admin-Passwort. Inhalt: Rohtext-Passwort oder
        ND_ADMIN_PASSWORD=<pw>. 553 exportiert den Wert beim Start als
        ND_DEVAUTOCREATEADMINPASSWORD — Navidrome legt den Admin NUR an,
        solange der Initial-Setup noch nicht abgeschlossen ist (danach wird
        die Variable ignoriert; in der UI geänderte Passwörter bleiben
        erhalten). Pflicht bei WAN-Exposure (stream), alternativ
        setupCompleted = true nach Setup über einen internal-vHost.
      '';
    };

    setupCompleted = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Explizite Bestätigung (Ack im Stil von allowUnauthenticated), dass
        das initiale Admin-Konto bereits in der Web-UI erstellt wurde —
        Setup-Prozedur: vHost auf accessGroup = "internal" (LAN-only)
        deployen, Setup abschließen, dann erst auf stream exponieren und
        diesen Schalter setzen. Ohne adminPasswordCredential ODER
        setupCompleted ist ein WAN-exponiertes Navidrome ein Build-Fehler.
      '';
    };
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.navidrome.serviceConfig.User = "navidrome";
      systemd.services.navidrome.serviceConfig.UMask = "0007";
      systemd.services.navidrome.serviceConfig.InaccessiblePaths = [ "-${creds.storeDir}" ];
      # users.users.navidrome besitzt die Engine (50-foundation/501-decimal-engine.nix, UPG).
      users.groups.media.gid = sharedGid;
    })

    (lib.mkIf (cfg.enable && adminCred != null) {
      systemd.services.navidrome.serviceConfig.LoadCredentialEncrypted = [ "nd-admin-pw:${adminCred}" ];
    })

    # _5 core
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.navidrome = {
        packageVersion = package.version or null;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "navidrome";
        needsSharedGroup = true; # Bibliothek lesen, D5
        unitName = "navidrome";
        transport = "uds";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "nodejs";
        # WAN ueber Caddy forward_auth (Pocket ID) + Navidrome ExtAuth-Header:
        # 511 strippt Client-Header vor forward_auth und kopiert
        # X-Auth-Request-User; Navidrome vertraut nur dem Unix-Socket (@).
        accessGroup = "public";
        pocketIdGroupRestricted = false;
        pocketIdGroups = [ ];
        transportClass = "stream";
        upstreamType = "uds";
        socketPath = sockPath;
        authMode = "forward-auth";

        ui = {
          title = "Navidrome";
          description = "Musik-Streaming & Subsonic-Server";
          icon = "navidrome";
          group = "Media";
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/ping";
          expectedStatus = 200;
        };

        ops = {
          priority = "medium";
          ramBudget = "512M";
          notes = "Subsonic-kompatibler Musik-Server.";
        };
      };
    }

    # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
    (lib.mkIf cfg.enable {
      systemd.services.navidrome = {
        after = [ "network-online.target" ];
        requires = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = lib.mkMerge [
          profiles.nodejs
          memoryPolicy.navidrome
          {
            # RT-2: wrapper statt direktem ExecStart — das initiale Admin-Passwort
            # wird aus dem entschlüsselten Credential gelesen und NUR in der
            # Prozess-Umgebung gesetzt (nicht in der Unit-Definition, nicht im
            # Store). ND_DEVAUTOCREATEADMINPASSWORD wirkt ausschließlich, solange
            # der Initial-Setup nicht abgeschlossen ist (maintainer-bestätigt).
            ExecStart = pkgs.writeShellScript "navidrome-start" ''
                set -euo pipefail
                if [ -f "''${CREDENTIALS_DIRECTORY:-}/nd-admin-pw" ]; then
                pw="$(cat "$CREDENTIALS_DIRECTORY/nd-admin-pw")"
                case "$pw" in
                  ND_ADMIN_PASSWORD=*) pw="''${pw#ND_ADMIN_PASSWORD=}" ;;
                  esac
                  export ND_DEVAUTOCREATEADMINPASSWORD="$pw"
                fi
                exec ${package}/bin/navidrome --configfile ${stateDir}/navidrome.toml
              '';
            ReadWritePaths = [
              stateDir
              "/var/cache/navidrome"
            ];
            BindReadOnlyPaths = [ "${svc.storage.mediaRoot}/music:${svc.storage.mediaRoot}/music" ];
          }
        ];
        environment = {
          ND_ADDRESS = "unix:${sockPath}";
          ND_MUSICFOLDER = "${svc.storage.mediaRoot}/music";
          ND_DATAFOLDER = stateDir;
          ND_CACHEFOLDER = "/var/cache/navidrome";
          ND_ENABLEUSERSONSIGNUP = "false";
          ND_ENABLEINSIGHTSCOLLECTOR = "false"; # #120: keine Telemetrie
          # ExtAuth nur ueber den Caddy-Unix-Socket (@, siehe Navidrome-Doku);
          # Caddy ist Mitglied der Gruppe navidrome und strippt Client-Header
          # vor forward_auth. oauth2-proxy liefert X-Auth-Request-User.
          ND_EXTAUTH_TRUSTEDSOURCES = "@";
          ND_EXTAUTH_USERHEADER = "X-Auth-Request-User";
        };
      };
    })

    # _7 maintenance
    (lib.mkIf cfg.enable {
      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 navidrome navidrome -"
      ];
      systemd.services.navidrome.serviceConfig.RuntimeDirectory = "navidrome";
      systemd.services.navidrome.serviceConfig.RuntimeDirectoryMode = "0770";
      systemd.services.navidrome.serviceConfig.CacheDirectory = "navidrome";
      systemd.services.navidrome.serviceConfig.CacheDirectoryMode = "0750";
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = !(meta.allowUnauthenticated or false);
          message = ''
            [mediNix/553-navidrome] Navidrome darf nicht allowUnauthenticated sein:
            WAN laeuft ueber forward_auth (Pocket ID) -> X-Auth-Request-User ->
            ExtAuth; ein Bypass wuerde die Admin-Uebernahme per Header ermoeglichen.
          '';
        }
        {
          assertion = !exposedWan || adminCred != null || cfg.setupCompleted;
          message = ''
            [mediNix] navidrome is on the WAN vhost (ExtAuth via Pocket ID) and its
            first-run setup screen is OPEN — any first visitor would create the
            admin account (wildcard DNS + CT logs make fresh deployments findable).
            Fix A (preferred): medinix.navidrome.adminPasswordCredential = sealed
            credential — 553 pre-seeds the initial admin via
            ND_DEVAUTOCREATEADMINPASSWORD (ignored once the initial setup is
            complete, UI-changed passwords survive).
            Fix B: keep the vhost at accessGroup = "internal" while you complete
            the web setup, then set medinix.navidrome.setupCompleted = true.
          '';
        }
        # A-93: Wiedergabe heisst LESEN. Das Musikverzeichnis haengt als
        # BindReadOnlyPaths an der Unit; schreibbar ist nur stateDir (DB, Cover-
        # Cache, Transcode). Ein ReadWritePaths-Eintrag unter storage.mediaRoot
        # wuerde die Tier-C-Grenze (G2) unterlaufen.
        {
          assertion = !(lib.any navidromeInsideMediaRoot navidromeReadWritePaths);
          message = ''
            [mediNix/553-navidrome] ARCHITEKTUR-VERLETZUNG: Die Medienbibliothek
            (${toString svc.storage.mediaRoot}) steht in ReadWritePaths der Unit.
            Navidrome ist ein Wiedergabe-Dienst und bekommt die Bibliothek nur
            lesend (BindReadOnlyPaths); schreibbar ist nur stateDir
            (Anti-Pattern A-93).
          '';
        }
      ];
    })
  ];
}
