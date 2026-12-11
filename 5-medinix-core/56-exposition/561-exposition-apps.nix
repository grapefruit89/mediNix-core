# ---
# id: "561-exposition-apps"
# title: "Expositions-Apps: Seerr (554), ReadMeABook (555), DroppedNeedle (556)"
# domain: 56
# folder: "56-exposition"
# status: active
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-554, ADR-555, ADR-556
# anchors: ["twelve-factor-app", "least-privilege", "producer"]
# provides: []
# requires: ["50-core/500-framework", "50-core/503-policies", "50-core/service-factory"]
# ---
# 56-exposition/561-exposition-apps.nix — die Anfrage-/Frontend-Schicht.
#
# Verschoben aus 55-core/ (2026-12-11, Dekaden-Verdichtung): `55-core` enthaelt
# jetzt nur noch die Media-ENGINES (Jellyfin, Audiobookshelf, Navidrome).
# Seerr, ReadMeABook und DroppedNeedle sind Expositions-Apps: sie nehmen
# Anfragen entgegen und stehen im Web.
#
# Dienst-Nummern und Optionen sind unveraendert:
#   medinix.seerr.*          num 554 -> Port/UID 5540
#   medinix.readmeabook.*    num 555 -> Port/UID 5550
#   medinix.droppedneedle.*  num 556 -> Port/UID 5560
#
# Die drei bleiben getrennte NixOS-Module (Liste = Modul-Liste); sie teilen
# nur die Datei, damit 56-exposition nicht leer bleibt.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    (
      let
        cfg = config.medinix.seerr;
        meta = config.medinix.manifest.seerr;

        inherit (meta) port stateDir;
        profiles = import ../50-core/503-policies.nix { inherit lib; };
        memoryPolicy = import ../50-core/503-policies.nix { inherit lib; };
        seerrPkg =
          if cfg.package != null then cfg.package else pkgs.seerr or (pkgs.jellyseerr or pkgs.overseerr);
      in
      {
        options.medinix.seerr = {
          enable = lib.mkEnableOption "Seerr request manager (https://seerr.dev)";

          package = lib.mkOption {
            type = lib.types.nullOr lib.types.package;
            default = null;
            defaultText = lib.literalExpression "null";
            description = ''
              Optionales Paket-Override für Seerr.
              null = NixOS-Modul-Default aus nixpkgs.
            '';
          };

          envFile = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Optionale EnvironmentFile für Seerr-Laufzeitvariablen.";
          };
        };

        config = lib.mkMerge [
          # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
          {
            medinix.manifest.seerr = {
              inherit (cfg) enable;
              num = 554;
              accessGroup = "public";
              # ADR-517: Seerr hat einen eigenen Login und bleibt bewusst AUSSERHALB des
              # Auth-Flows (kein forward_auth). Das ist die ausdrueckliche Ack, die die
              # 511-Assertion fuer public-ohne-Auth verlangt.
              allowUnauthenticated = true;

              ui = {
                title = "Seerr";
                description = "Medien-Anfragen & Entdeckung";
                icon = "seerr";
                group = "Media";
              };

              monitoring = {
                inherit (cfg) enable;
                type = "http";
                healthPath = "/api/v1/status";
                expectedStatus = 200;
              };

              ops = {
                priority = "medium";
                ramBudget = "1G";
                notes = "Request Manager (Jellyseerr/Overseerr).";
              };
            };
          }

          # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
          (lib.mkIf cfg.enable {
            systemd.tmpfiles.rules = [
              "d '${stateDir}' 0750 root media -"
            ];

            systemd.services.seerr = {
              after = [
                "network-online.target"
                "jellyfin.service"
              ];
              wants = [ "network-online.target" ];
              wantedBy = [ "multi-user.target" ];
              onFailure = [ "alert-ntfy@%n.service" ];
              serviceConfig = lib.mkMerge [
                profiles.nodejs
                memoryPolicy.seerr
                {
                  ExecStart = lib.getExe seerrPkg;
                  WorkingDirectory = stateDir;
                  ReadWritePaths = [ stateDir ];
                  ExecStartPre = [
                    (pkgs.writeShellScript "seerr-wal-enable" ''
                      for db in "${stateDir}/db/db.sqlite3" "${stateDir}/db.sqlite3"; do
                        if [ -f "$db" ]; then
                          ${pkgs.sqlite}/bin/sqlite3 "$db" "PRAGMA journal_mode=WAL;" >/dev/null 2>&1 || true
                        fi
                      done
                    '')
                  ];
                }
                (lib.mkIf (cfg.envFile != null) {
                  EnvironmentFile = cfg.envFile;
                })
              ];
              environment = {
                PORT = toString port;
                HOST = "127.0.0.1";
              };
            };
          })
        ];
      }
    )
    (
      let
        cfg = config.medinix.readmeabook;
        registry = (import ../50-core/500-framework.nix { inherit lib; }).services;
        reg = registry.readmeabook;
        meta = config.medinix.manifest.readmeabook;

        inherit (meta) port stateDir;
        profiles = import ../50-core/503-policies.nix { inherit lib; };
        memoryPolicy = import ../50-core/503-policies.nix { inherit lib; };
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
                message = "[mediNix/555-readmeabook] Manifest-Nummer (${toString meta.num}) stimmt nicht mit 50-core/500-framework.nix (${toString reg.num}) überein!";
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
    )
    (
      let
        cfg = config.medinix.droppedneedle;
        svc = config.medinix;
        registry = (import ../50-core/500-framework.nix { inherit lib; }).services;
        reg = registry.droppedneedle;
        meta = config.medinix.manifest.droppedneedle;

        inherit (meta) port stateDir;
        profiles = import ../50-core/503-policies.nix { inherit lib; };
        memoryPolicy = import ../50-core/503-policies.nix { inherit lib; };
        creds = import ../52-security/creds.nix { inherit lib; };

        inherit (cfg) package;
      in
      {
        options.medinix.droppedneedle = {
          enable = lib.mkEnableOption "DroppedNeedle music request portal";

          package = lib.mkOption {
            type = lib.types.nullOr lib.types.package;
            default = null;
            defaultText = lib.literalExpression "null";
            description = ''
              Pflicht, sobald `enable = true`: das Flake-Paket
              `packages.<system>.droppedneedle` (aus `packages/droppedneedle`).
              Es gibt keinen nixpkgs-Default — das Paket wird aus dem Upstream
              gebaut. Der Host reicht es herein:
              `medinix.droppedneedle.package = inputs.mediNix-core.packages.<system>.droppedneedle;`
            '';
          };

          musicDir = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            defaultText = lib.literalExpression "null";
            description = ''
              Optionaler Pfad zur Musikbibliothek (read-only eingehaengt). null =
              `${svc.storage.mediaRoot}/music` wie bei Navidrome.
            '';
          };
        };

        config = lib.mkMerge [
          # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
          {
            medinix.manifest.droppedneedle = {
              inherit (cfg) enable;
              inherit (reg) num;
              # Wie Seerr (554): eigenes Login, bewusst AUSSERHALB des forward_auth
              # (ADR-517). Die Ack ist die Bedingung der 511-Assertion.
              accessGroup = "public";
              allowUnauthenticated = true;

              ui = {
                title = "DroppedNeedle";
                description = "Musik-Anfragen & Bibliothek";
                icon = "droppedneedle";
                group = "Media";
              };

              monitoring = {
                inherit (cfg) enable;
                type = "http";
                healthPath = "/health";
                expectedStatus = 200;
              };

              ops = {
                priority = "medium";
                ramBudget = "1G";
                notes = "Musik-Request-Portal (Rust/Axum, SQLite).";
              };

              sources = {
                upstream = "https://github.com/DroppedNeedle/DroppedNeedle/tree/main/docs";
                repo = "https://github.com/DroppedNeedle/DroppedNeedle";
                nixos = "https://github.com/DroppedNeedle/DroppedNeedle";
              };
            };
          }

          # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
          (lib.mkIf cfg.enable {
            assertions = [
              {
                assertion = cfg.package != null;
                message = ''
                  [mediNix/556-droppedneedle] enable = true, aber kein Paket gesetzt.
                  DroppedNeedle ist nicht in nixpkgs; reiche die Repo-Derivation herein:
                  medinix.droppedneedle.package = inputs.mediNix-core.packages.<system>.droppedneedle;
                '';
              }
              {
                assertion = meta.num == reg.num;
                message = "[mediNix/556-droppedneedle] Manifest-Nummer (${toString meta.num}) stimmt nicht mit 50-core/500-framework.nix (${toString reg.num}) überein!";
              }
            ];

            systemd.tmpfiles.rules = [
              "d '${stateDir}' 0750 droppedneedle media -"
            ];

            systemd.services.droppedneedle = {
              description = "DroppedNeedle music request portal";
              after = [ "network-online.target" ];
              wants = [ "network-online.target" ];
              wantedBy = [ "multi-user.target" ];
              onFailure = [ "alert-ntfy@%n.service" ];
              serviceConfig = lib.mkMerge [
                profiles.network
                (memoryPolicy.droppedneedle or { })
                {
                  # Paket installiert nach $out/bin/droppedneedle; FFmpeg haengt im
                  # Wrapper-PATH (packages/droppedneedle, postInstall).
                  ExecStart = lib.getExe package;
                  User = "droppedneedle";
                  # systemd 262 erzwingt SocketBindAllow auch beim bind() (S-94).
                  SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
                  ReadWritePaths = [ stateDir ];
                  BindReadOnlyPaths =
                    let
                      music = if cfg.musicDir != null then cfg.musicDir else "${svc.storage.mediaRoot}/music";
                    in
                    [ music ];
                  InaccessiblePaths = [ "-${creds.storeDir}" ];
                }
              ];
              environment = {
                PORT = toString port;
                # Backends binden strikt an Loopback (AGENTS.md §4).
                BIND_HOST = "127.0.0.1";
                ROOT_APP_DIR = stateDir;
                CONFIG_DIR = "${stateDir}/config";
                DROPPEDNEEDLE_STATIC_DIR = "${package}/share/droppedneedle/static";
                LOG_FORMAT = "json";
              };
            };
          })
        ];
      }
    )
  ];
}
