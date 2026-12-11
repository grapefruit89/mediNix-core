# ---
# id: "556-droppedneedle"
# title: "DroppedNeedle — Music Requests & Library"
# domain: 56
# folder: 56-exposition
# status: active
# complexity: 4
# last_reviewed: 2026-12-11
# sprite: 50-core/icons.svg#droppedneedle
# provides: ["droppedneedle"]
# requires: ["50-core/500-framework", "50-core/503-policies", "52-security/creds"]
# ports: [5560]
# links:
#   adr: ADR-556
# anchors: ["backend-for-frontend", "least-privilege", "separation-of-concerns"]
# ---
# 56-exposition/556-droppedneedle.nix — Anfrage-Portal fuer Musik, Paar zu
# Navidrome (553). SQLite im StateDir, keine externe Datenbank. Dendritische
# Struktur: ein Programm, eine Datei.
{
  config,
  lib,
  ...
}:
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
