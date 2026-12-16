# ---
# id: "readmeabook"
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
{
  config,
  lib,
  ...
}:
let
  cfg = config.medinix.readmeabook;
  registry = (import ../50-core/500-framework.nix { inherit lib; }).services;
  reg = registry.readmeabook;
  meta = config.medinix.manifest.readmeabook;

  inherit (meta) port stateDir ip;
  profiles = import ../50-core/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-core/503-policies.nix { inherit lib; };
  creds = import ../52-security/creds.nix { inherit lib; };

  inherit (cfg) package;

  # Das App-Image erwartet diese zwei Verzeichnisse absolut unter /app
  # (`src/lib/utils/cover-art-url.ts`, `src/lib/services/thumbnail-cache.service.ts`).
  # Statt /app zu beschreiben, wird der StateDir dorthin gebunden.
  bindPaths = [
    "/var/cache/readmeabook:/app/cache"
    "${stateDir}/config:/app/config"
  ];
in
{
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

    databaseUrlFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        EnvironmentFile mit `DATABASE_URL=postgresql://…`. Pflicht bei
        `enable = true`. Die Datenbank selbst aktiviert dieses Modul **nicht**;
        PostgreSQL muss der Host bereitstellen (`After=postgresql.service`).
        Die Datei darf ein `LoadCredential`-Pfad sein, muss aber existieren.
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
  };

  config = lib.mkMerge [
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.readmeabook = {
        inherit (cfg) enable;
        num = 555;
        # Wie Seerr (554): eigenes Login, bewusst AUSSERHALB von forward_auth
        # (ADR-51).
        accessGroup = "public";
        allowUnauthenticated = true;
        needsSharedGroup = false;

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
      assertions = [
        {
          assertion = cfg.package != null;
          message = ''
            [mediNix/555-readmeabook] enable = true, aber kein Paket gesetzt.
            ReadMeABook ist nicht in nixpkgs; reiche die Repo-Derivation herein:
            medinix.readmeabook.package = inputs.mediNix-core.packages.<system>.readmeabook;
          '';
        }
        {
          assertion = cfg.databaseUrlFile != null;
          message = ''
            [mediNix/555-readmeabook] databaseUrlFile fehlt. ReadMeABook braucht
            PostgreSQL; setze eine EnvironmentFile mit DATABASE_URL
            (z. B. /run/credentials/readmeabook.service/db.env).
          '';
        }
        {
          assertion = cfg.databaseUrlFile == null || builtins.pathExists cfg.databaseUrlFile;
          message = ''
            [mediNix/555-readmeabook] databaseUrlFile zeigt auf eine nicht
            existierende Datei: ${toString cfg.databaseUrlFile}
          '';
        }
        {
          assertion = meta.num == reg.num;
          message = "[mediNix/555-readmeabook] Manifest-Nummer (${toString meta.num}) stimmt nicht mit 50-core/500-framework.nix (${toString reg.num}) überein!";
        }
      ];

      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 readmeabook readmeabook -"
        "d '/var/cache/readmeabook' 0750 readmeabook readmeabook -"
        "d '/var/cache/readmeabook/thumbnails' 0750 readmeabook readmeabook -"
        "d '/var/cache/readmeabook/library' 0750 readmeabook readmeabook -"
        "d '${stateDir}/config' 0700 readmeabook readmeabook -"
      ];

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
            User = "readmeabook";
            EnvironmentFile = cfg.databaseUrlFile;
            ExecStart = "${package}/bin/readmeabook-migrate";
            ReadWritePaths = [ stateDir ];
            InaccessiblePaths = [ "-${creds.storeDir}" ];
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
            ExecStart = "${package}/bin/readmeabook";
            User = "readmeabook";
            # Next standalone schreibt/liest relativ zum Arbeitsverzeichnis.
            WorkingDirectory = stateDir;
            # systemd 262 erzwingt SocketBindAllow auch beim bind() (S-94).
            SocketBindAllow = [ "ipv4:tcp:${ip}:${toString port}" ];
            CacheDirectory = "readmeabook";
            CacheDirectoryMode = "0750";
            ReadWritePaths = [
              stateDir
              "/var/cache/readmeabook"
            ];
            BindPaths = bindPaths;
            BindReadOnlyPaths =
              let
                audiobooks =
                  if cfg.libraryDir != null then cfg.libraryDir else "${config.medinix.storage.mediaRoot}/audiobooks";
              in
              [ audiobooks ];
            InaccessiblePaths = [ "-${creds.storeDir}" ];
            EnvironmentFile = cfg.databaseUrlFile;
          }
        ];
        environment = {
          PORT = toString port;
          # Backend bindet strikt an seine abgeleitete Loopback-Adresse (AGENTS.md §4).
          HOSTNAME = ip;
          NODE_ENV = "production";
          NEXT_TELEMETRY_DISABLED = "1";
          NODE_OPTIONS = "--max-old-space-size=1536";
        };
      };
    })
  ];
}
