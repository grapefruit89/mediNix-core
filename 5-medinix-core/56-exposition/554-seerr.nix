# ---
# id: "554-seerr"
# title: "Seerr — Request Management (56-exposition, Service 554)"
# domain: 56
# folder: 56-exposition
# status: active
# complexity: 2
# last_reviewed: 2026-12-11
# sprite: 50-core/icons.svg#seerr
# provides: ["seerr"]
# requires: ["50-core/503-policies"]
# ports: [5540]
# links:
#   adr: ADR-554
# anchors: ["backend-for-frontend", "least-privilege", "separation-of-concerns"]
# ---
# 56-exposition/554-seerr.nix — Anfrage-Portal fuer Filme/Serien, Paar zu Jellyfin (551).
#
# Dendritische Struktur: ein Programm, eine Datei. Die Nummer 554 gehoert zur
# Dekade 56, weil Seerr eine Expositions-App ist (Anfrage) und keine
# Wiedergabe-Engine; der Dezimalrahmen (Port = UID = 5540) bleibt unberuehrt.
{
  config,
  lib,
  pkgs,
  ...
}:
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

        sources = {
          upstream = "https://docs.seerr.dev";
          repo = "https://github.com/seerr-team/seerr";
          nixos = "https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/services/misc/seerr.nix";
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
