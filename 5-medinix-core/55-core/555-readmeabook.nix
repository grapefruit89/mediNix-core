# ---
# id: "555-readmeabook"
# title: "ReadMeABook — Audiobook Requests (Next.js + Prisma)"
# domain: 55
# folder: 55-core
# status: active
# complexity: 4
# last_reviewed: 2026-12-01
# sprite: 50-core/icons.svg#readmeabook
# provides: ["readmeabook"]
# requires: ["50-core/registry", "50-core/hardening-profiles", "50-core/memory-policy", "52-security/creds"]
# ports: [5550]
# links:
#   adr: ADR-555
# anchors: ["backend-for-frontend", "least-privilege", "separation-of-concerns"]
# ---
# Anfrage-Portal fuer Hoerbuecher — Paar zu Audiobookshelf (552).
#
# PostgreSQL ist VORAUSSETZUNG, nicht Teil dieses Moduls: der Host entscheidet,
# wo die Datenbank laeuft. Das Modul verlangt eine EnvironmentFile mit
# `DATABASE_URL` und bricht ohne sie den Build ab (fail-closed).
{
  config,
  lib,
  ...
}:

let
  cfg = config.medinix.readmeabook;
  registry = (import ../50-core/registry.nix { inherit lib; }).services;
  reg = registry.readmeabook;
  meta = config.medinix.manifest.readmeabook;

  inherit (meta) port stateDir;
  profiles = import ../50-core/hardening-profiles.nix { inherit lib; };
  memoryPolicy = import ../50-core/memory-policy.nix { inherit lib; };
  creds = import ../52-security/creds.nix { inherit lib; };

  inherit (cfg) package;

  # Das App-Image erwartet diese zwei Verzeichnisse absolut unter /app
  # (`src/lib/utils/cover-art-url.ts`, `src/lib/services/thumbnail-cache.service.ts`).
  # Statt /app zu beschreiben, wird der StateDir dorthin gebunden.
  bindPaths = [
    "${stateDir}/cache:/app/cache"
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
        inherit (reg) num;
        # Wie Seerr (554): eigenes Login, bewusst AUSSERHALB von forward_auth
        # (ADR-517).
        accessGroup = "public";
        allowUnauthenticated = true;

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
          message = "[mediNix/555-readmeabook] Manifest-Nummer (${toString meta.num}) stimmt nicht mit 50-core/registry.nix (${toString reg.num}) überein!";
        }
      ];

      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 readmeabook media -"
        "d '${stateDir}/cache' 0750 readmeabook media -"
        "d '${stateDir}/cache/thumbnails' 0750 readmeabook media -"
        "d '${stateDir}/cache/library' 0750 readmeabook media -"
        "d '${stateDir}/config' 0700 readmeabook media -"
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
        ];
        wants = [ "network-online.target" ];
        requires = [ "readmeabook-migrate.service" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%n.service" ];
        serviceConfig = lib.mkMerge [
          profiles.network
          (memoryPolicy.readmeabook or { })
          {
            ExecStart = "${package}/bin/readmeabook";
            User = "readmeabook";
            # Next standalone schreibt/liest relativ zum Arbeitsverzeichnis.
            WorkingDirectory = stateDir;
            # systemd 262 erzwingt SocketBindAllow auch beim bind() (S-94).
            SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
            ReadWritePaths = [ stateDir ];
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
          # Backends binden strikt an Loopback (AGENTS.md §4).
          HOSTNAME = "127.0.0.1";
          NODE_ENV = "production";
          NEXT_TELEMETRY_DISABLED = "1";
          NODE_OPTIONS = "--max-old-space-size=1536";
        };
      };
    })
  ];
}
