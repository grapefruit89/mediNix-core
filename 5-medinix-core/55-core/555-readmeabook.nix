# ---
# id: "readmeabook"
# kind: module
# num: 555
# title: "ReadMeABook — Audiobook Requests (Next.js + Prisma)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "github:kikootwo/ReadMeABook"
# changelog: "https://github.com/kikootwo/ReadMeABook/releases"
# version_source: "github-release"
# provides: ["readmeabook"]
# ---
# 55-core/555-readmeabook.nix — Anfrage-Portal fuer Hoerbuecher, Paar zu
# Audiobookshelf (552). Dendritische Struktur: ein Programm, eine Datei.
#
# ╔══════════════════════════════════════════════════════════════════════════╗
# ║  OIDC-FAKT — NIEMALS WIEDER ALS „KEIN OIDC / EIGENES LOGIN“ ABTUN!        ║
# ║  ReadMeABook hat NATIVES OIDC und ist Pocket-ID-faehig.                  ║
# ║  Upstream-Beleg (Doku, Stand v1.3.0):                                    ║
# ║    documentation/backend/services/auth.md                                ║
# ║    „OIDC Authentication (Audiobookshelf Mode) — Status: Implemented“     ║
# ║    Provider: issuer_url, client_id, client_secret, scopes                ║
# ║    Redirect URI: {PUBLIC_URL}/api/auth/oidc/callback                     ║
# ║    Config-Keys: oidc.enabled, oidc.issuer_url, oidc.client_id, ...       ║
# ║  AUTH-KETTE Stufe 1: accessGroup = "stream" (App macht Pocket-ID-OIDC    ║
# ║  selbst, KEIN Caddy-forward_auth, KEIN allowUnauthenticated).            ║
# ║  Nur 554 Seerr (Stufe 4) hat kein OIDC — gilt NICHT fuer 555!            ║
# ╚══════════════════════════════════════════════════════════════════════════╝
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix.readmeabook;
  svc = config.medinix;
  ia = import ../lib/ingress-access.nix { inherit lib; };
  meta = config.medinix.manifest.readmeabook;

  inherit (meta) port stateDir ip;
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib; };
  creds = import ../lib/creds.nix { inherit lib; };

  # Effektive Exposure (Vhost-Override gewinnt): Bootstrap darf per
  # accessGroup = "internal" LAN-only laufen, ohne den WAN-Guard zu reissen.
  exposedWan = ia.isWan (ia.accessGroupOf svc "readmeabook" meta);

  # PUBLIC_URL ist Pflicht fuer den OIDC-Redirect (Upstream: environment.md):
  # {PUBLIC_URL}/api/auth/oidc/callback. Dieselbe Quelle wie Caddy-Hostname.
  publicUrl =
    if cfg.publicUrl != null then
      cfg.publicUrl
    else if svc.host.domain != null then
      "https://readmeabook.${svc.host.domain}"
    else
      "http://readmeabook.lan";

  inherit (cfg) package;

  # Das App-Image erwartet diese zwei Verzeichnisse absolut unter /app
  # (`src/lib/utils/cover-art-url.ts`, `src/lib/services/thumbnail-cache.service.ts`).
  # Statt /app zu beschreiben, wird der StateDir dorthin gebunden.
  bindPaths = [
    "/var/cache/readmeabook:/app/cache"
    "${stateDir}/config:/app/config"
  ];

  # Secrets kommen ausschliesslich als sealed systemd-Credentials in den
  # Dienst und werden erst im Start-Wrapper in die Prozessumgebung exportiert.
  mkStart =
    name: exec:
    pkgs.writeShellScript "readmeabook-${name}-start" ''
      set -euo pipefail
      cred_dir="''${CREDENTIALS_DIRECTORY:-}"
      if [ -n "$cred_dir" ] && [ -r "$cred_dir/readmeabook-database-url" ]; then
        db_url="$(${pkgs.coreutils}/bin/cat "$cred_dir/readmeabook-database-url")"
        db_url="''${db_url#DATABASE_URL=}"
        export DATABASE_URL="$db_url"
      fi
      if [ -n "$cred_dir" ] && [ -r "$cred_dir/readmeabook-config-encryption-key" ]; then
        enc_key="$(${pkgs.coreutils}/bin/cat "$cred_dir/readmeabook-config-encryption-key")"
        enc_key="''${enc_key#CONFIG_ENCRYPTION_KEY=}"
        export CONFIG_ENCRYPTION_KEY="$enc_key"
      fi
      exec ${exec} "$@"
    '';

  readmeabookAudiobooksDir =
    if cfg.libraryDir != null then cfg.libraryDir else "${config.medinix.storage.mediaRoot}/audiobooks";
in
{
  # _0 foundation
  options.medinix.readmeabook = {
    enable = lib.mkEnableOption "ReadMeABook audiobook request manager";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Pflicht, sobald `enable = true`: das Flake-Paket
        `packages.<system>.readmeabook` (aus `packages/readmeabook`). Es gibt
        keinen nixpkgs-Default — das Paket wird aus dem Upstream gebaut.
      '';
    };

    databaseUrlCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Pfad zum versiegelten systemd-Credential (`.encrypted`/`.cred`) mit
        `DATABASE_URL=postgresql://…` (oder nur der URL). Pflicht bei
        `enable = true`. Die Datenbank selbst aktiviert dieses Modul **nicht**;
        PostgreSQL muss der Host bereitstellen (`After=postgresql.service`).
        Wird per `LoadCredentialEncrypted` als `readmeabook-database-url`
        gemountet und im Start-Wrapper exportiert.
      '';
    };

    configEncryptionKeyCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Optionaler Pfad zum versiegelten systemd-Credential für
        `CONFIG_ENCRYPTION_KEY` (Pflicht für verschlüsselte OIDC-Client-Secrets
        in ReadMeABook). Inhalt `CONFIG_ENCRYPTION_KEY=…` oder nur der Schlüssel;
        wird als `readmeabook-config-encryption-key` gemountet.
      '';
    };

    libraryDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionaler Pfad zur Hoerbuecher-Bibliothek (read-only eingehaengt).
        null = `${config.medinix.storage.mediaRoot}/audiobooks`.
      '';
    };

    publicUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Oeffentliche Basis-URL fuer `PUBLIC_URL` (OIDC-Redirect
        `${publicUrl}/api/auth/oidc/callback`). null = aus `medinix.host.domain`
        abgeleitet (`https://readmeabook.<domain>`, sonst `http://readmeabook.lan`).
      '';
    };

    setupCompleted = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Explizite Bestaetigung, dass Setup UND Pocket-ID-OIDC in ReadMeABook
        abgeschlossen und geprueft sind. Solange false, darf der WAN-Vhost
        (stream/public/idp) nicht gerendert werden. Prozedur: Bootstrap per
        `ingress.vhosts."readmeabook".accessGroup = "internal"` (LAN-only),
        Pocket-ID-Client fuer ReadMeABook anlegen (Redirect URI
        `https://readmeabook.<domain>/api/auth/oidc/callback`), in ReadMeABook
        Admin > Settings > Auth (OIDC) Issuer/Client/Secret eintragen, Login
        testen, danach diesen Schalter setzen und `stream` oeffnen.
      '';
    };
  };

  options.medinix.ports.readmeabook = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "readmeabook" (
        (import ../lib/programm-register.nix).numOf "readmeabook"
      )).derivedPort;
    description = "Port für readmeabook (Num × 10, ADR-50).";
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.readmeabook-migrate.serviceConfig.User = "readmeabook";
      systemd.services.readmeabook-migrate.serviceConfig.InaccessiblePaths = [ "-${creds.storeDir}" ];
      systemd.services.readmeabook-migrate.serviceConfig.LoadCredentialEncrypted = [
          "readmeabook-database-url:${cfg.databaseUrlCredential}"
        ]
        ++ lib.optional (
          cfg.configEncryptionKeyCredential != null
        ) "readmeabook-config-encryption-key:${cfg.configEncryptionKeyCredential}";
      systemd.services.readmeabook.serviceConfig.User = "readmeabook";
      systemd.services.readmeabook.serviceConfig.SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
      systemd.services.readmeabook.serviceConfig.InaccessiblePaths = [ "-${creds.storeDir}" ];
      systemd.services.readmeabook.serviceConfig.LoadCredentialEncrypted = [
          "readmeabook-database-url:${cfg.databaseUrlCredential}"
        ]
        ++ lib.optional (
          cfg.configEncryptionKeyCredential != null
        ) "readmeabook-config-encryption-key:${cfg.configEncryptionKeyCredential}";
    })

    # _5 core
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.readmeabook = {
        packageVersion = if cfg.package != null then cfg.package.version or null else null;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "readmeabook";
        unitName = "readmeabook";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "nodejs";
        # ╔══ OIDC-FAKT (siehe Modulkopf): ReadMeABook hat natives OIDC. ══╗
        # ║ accessGroup = "stream" = WAN ohne Caddy-forward_auth, weil die  ║
        # ║ App selbst per Pocket ID (OIDC) authentifiziert.                ║
        # ║ NIEMALS public+allowUnauthenticated wie Seerr (554) setzen!     ║
        # ╚═════════════════════════════════════════════════════════════════╝
        accessGroup = "stream";
        pocketIdGroupRestricted = false;
        pocketIdGroups = [ ];
        authMode = "oidc-native";
        needsSharedGroup = true; # liest Bibliothek (BindReadOnlyPaths), D5

        ui = {
          title = "ReadMeABook";
          description = "Hörbuch-Anfragen & Bibliothek";
          icon = "readmeabook";
          group = "Media";
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/api/health";
          expectedStatus = 200;
        };

        ops = {
          priority = "medium";
          ramBudget = "2G";
          notes = "Hörbuch-Request-Portal (Next.js, Prisma, PostgreSQL).";
        };

        sources = {
          upstream = "https://github.com/kikootwo/ReadMeABook/tree/main/documentation";
          repo = "https://github.com/kikootwo/ReadMeABook";
          nixos = "https://github.com/kikootwo/ReadMeABook";
        };
      };
    }

    # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
    (lib.mkIf cfg.enable {
      # Migration VOR dem Start: eigener Oneshot, nicht `ExecStartPre`, damit ein
      # Migrationsfehler den Dienst gar nicht erst startet (Type=oneshot +
      # Requires) und im journal sichtbar bleibt.
      systemd.services.readmeabook-migrate = {
        description = "ReadMeABook — Prisma migrate deploy";
        after = [
          "network-online.target"
          "postgresql.service"
        ];
        wants = [ "network-online.target" ];
        before = [ "readmeabook.service" ];
        serviceConfig = lib.mkMerge [
          profiles.network
          {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "${mkStart "migrate" "${package}/bin/readmeabook-migrate"}";
            ReadWritePaths = [ stateDir ];
          }
        ];
      };

      systemd.services.readmeabook = {
        description = "ReadMeABook audiobook request manager";
        after = [
          "network-online.target"
          "postgresql.service"
          "readmeabook-migrate.service"
        ]
        ++ lib.optionals (config.medinix.observability.ntfy.enable or false) [ "ntfy-http.socket" ];
        wants = [
          "network-online.target"
        ]
        ++ lib.optionals (config.medinix.observability.ntfy.enable or false) [ "ntfy-http.socket" ];
        requires = [ "readmeabook-migrate.service" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = lib.mkMerge [
          profiles.network
          (memoryPolicy.readmeabook or { })
          {
            ExecStart = "${mkStart "app" "${package}/bin/readmeabook"}";
            # Next standalone schreibt/liest relativ zum Arbeitsverzeichnis.
            WorkingDirectory = stateDir;
            # systemd 262 erzwingt SocketBindAllow auch beim bind() (S-94).
            ReadWritePaths = [
              stateDir
              "/var/cache/readmeabook"
            ];
            BindPaths = bindPaths;
            BindReadOnlyPaths = [ readmeabookAudiobooksDir ];
          }
        ];
        environment = {
          PORT = toString port;
          # Backend bindet strikt an seine abgeleitete Loopback-Adresse (AGENTS.md §4).
          HOSTNAME = ip;
          NODE_ENV = "production";
          NEXT_TELEMETRY_DISABLED = "1";
          NODE_OPTIONS = "--max-old-space-size=1536";
          # OIDC-Callback = ${PUBLIC_URL}/api/auth/oidc/callback (Upstream-Doku).
          PUBLIC_URL = publicUrl;
        };
      };
    })

    # _7 maintenance
    (lib.mkIf cfg.enable {
      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 readmeabook readmeabook -"
        "d '/var/cache/readmeabook' 0750 readmeabook readmeabook -"
        "d '/var/cache/readmeabook/thumbnails' 0750 readmeabook readmeabook -"
        "d '/var/cache/readmeabook/library' 0750 readmeabook readmeabook -"
        "d '${stateDir}/config' 0700 readmeabook readmeabook -"
      ];
      systemd.services.readmeabook.serviceConfig.CacheDirectory = "readmeabook";
      systemd.services.readmeabook.serviceConfig.CacheDirectoryMode = "0750";
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion =
            !(meta.allowUnauthenticated or false)
            && (config.medinix.ingress.vhosts.readmeabook.allowUnauthenticated or null) != true;
          message = ''
            [mediNix/555-readmeabook] ReadMeABook darf NICHT allowUnauthenticated
            sein: Die App hat natives OIDC gegen Pocket ID (Auth-Doku:
            oidc.enabled/issuer_url/client_id/client_secret, Callback
            /api/auth/oidc/callback). accessGroup = "stream" + App-OIDC ist der
            richtige Weg; die Seerr-Ausnahme (554, kein OIDC) gilt nicht hier.
          '';
        }
        {
          assertion = !exposedWan || cfg.setupCompleted;
          message = ''
            [mediNix/555-readmeabook] ReadMeABook ist WAN-exponiert (stream) und
            der Setup-/OIDC-Abschluss ist nicht bestaetigt. Der erste Besucher
            des Setup-Wizards kann den Admin anlegen; ohne Pocket-ID-OIDC ist
            die App nicht hinter dem IdP.
            Fix: vhost waehrend Bootstrap auf accessGroup = "internal"
            (LAN-only), in ReadMeABook OIDC gegen Pocket ID konfigurieren
            (Issuer z. B. https://pocketid.<domain>, Redirect URI
            ${publicUrl}/api/auth/oidc/callback, Scopes openid profile email
            groups), Login testen, dann setupCompleted = true und stream oeffnen.
          '';
        }
        {
          assertion = cfg.package != null;
          message = ''
            [mediNix/555-readmeabook] enable = true, aber kein Paket gesetzt.
            ReadMeABook ist nicht in nixpkgs; reiche die Repo-Derivation herein:
            medinix.readmeabook.package = inputs.mediNix-core.packages.<system>.readmeabook;
          '';
        }
        {
          assertion = cfg.databaseUrlCredential != null;
          message = ''
            [mediNix/555-readmeabook] databaseUrlCredential fehlt. ReadMeABook braucht
            PostgreSQL; setze ein sealed systemd-Credential mit DATABASE_URL
            (z. B. /var/lib/medinix/secrets/readmeabook-db.encrypted).
          '';
        }
      ];
    })
  ];
}
