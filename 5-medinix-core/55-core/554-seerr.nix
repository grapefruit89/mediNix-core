# ---
# id: "seerr"
# kind: module
# num: 554
# title: "Seerr — Request Management (55-core, Service 554)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "github:seerr-team/seerr"
# changelog: "https://github.com/seerr-team/seerr/releases"
# version_source: "nixpkgs"
# provides: ["seerr"]
# ---
# 55-core/554-seerr.nix — Anfrage-Portal fuer Filme/Serien, Paar zu Jellyfin (551).
#
# AUTH-KETTE (ADR-51): Seerr hat KEIN OIDC (Stufe 4, akzeptierte App-Login-
# Ausnahme mit allowUnauthenticated). Das gilt NUR fuer 554 — 555 ReadMeABook
# und 556 DroppedNeedle haben natives OIDC (Stufe 1) und sind `stream`.
#
# Dendritische Struktur: ein Programm, eine Datei. Die Nummer 554 gehoert zur
# Dekade 55 (core); der Dezimalrahmen (Port = UID = 5540) bleibt unberuehrt.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix.seerr;
  meta = config.medinix.manifest.seerr;

  inherit (meta) port stateDir ip;
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib; };
  seerrPkg =
    # Kein stiller Fallback auf jellyseerr/overseerr (falsches Produkt, #120):
    # fehlt pkgs.seerr, scheitert die Eval laut statt falsch zu laufen.
    if cfg.package != null then cfg.package else pkgs.seerr;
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

  };

  options.medinix.ports.seerr = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "seerr" (
        (import ../lib/programm-register.nix).numOf "seerr"
      )).derivedPort;
    description = "Port für seerr (Num × 10, ADR-50).";
  };

  config = lib.mkMerge [
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.seerr = {
        packageVersion = seerrPkg.version or null;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "seerr";
        unitName = "seerr";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "nodejs";
        accessGroup = "public";
        # App-Login-Ausnahme: der Pocket-ID-Client ist trotzdem auf die
        # admins-Gruppe beschraenkt (is_group_restricted = 1, #125).
        pocketIdGroupRestricted = false;
        pocketIdGroups = [ ];
        authMode = "app-login";
        # ╔══ EINZIGE ANFRAGE-AUSNAHME (Nutzerentscheidung 2026-12-20) ══════╗
        # ║ Seerr hat KEIN OIDC. Deshalb bleibt der Seerr-Login (mehrere      ║
        # ║ Nutzer mit eigenem Passwort) die akzeptierte Ausnahme; Caddy       ║
        # ║ rendert kein forward_auth. `allowUnauthenticated` ist nur die      ║
        # ║ Caddy-Ack (kein „Seerr ohne Passwort“ — die App authentifiziert).  ║
        # ║ NICHT auf 555 ReadMeABook oder 556 DroppedNeedle uebertragen:     ║
        # ║ beide haben NATIVES OIDC gegen Pocket ID und laufen als `stream`.  ║
        # ╚═══════════════════════════════════════════════════════════════════╝
        allowUnauthenticated = true;
        needsSharedGroup = false;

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
      assertions = [
        {
          assertion = lib.versionAtLeast (seerrPkg.version or "0") "3.5.2";
          message = "[mediNix/554-seerr] Seerr >= 3.5.2 Pflicht (RCE/Leaks davor gepatcht, #120); eingesetzt wird ${seerrPkg.version or "?"}.";
        }
      ];

      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 seerr seerr -"
        "d '${stateDir}/config' 0750 seerr seerr -"
      ];

      systemd.services.seerr = {
        after = [
          "network-online.target"
          "jellyfin.service"
        ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = lib.mkMerge [
          profiles.nodejs
          memoryPolicy.seerr
          {
            ExecStart = lib.getExe seerrPkg;
            WorkingDirectory = stateDir;
            ReadWritePaths = [ stateDir ];
            SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
            ExecStartPre = [
              (pkgs.writeShellScript "seerr-wal-enable" ''
                # CONFIG_DIRECTORY=${stateDir}/config -> DB liegt darunter;
                # alte Pfade bleiben als Alt-Layout. Fehler = laut rot statt
                # fail-open ohne WAL (#120).
                for db in "${stateDir}/config/db/db.sqlite3" "${stateDir}/db/db.sqlite3" "${stateDir}/db.sqlite3"; do
                  if [ -f "$db" ]; then
                    ${pkgs.sqlite}/bin/sqlite3 "$db" "PRAGMA journal_mode=WAL;" >/dev/null
                  fi
                done
              '')
            ];
          }
        ];
        environment = {
          PORT = toString port;
          HOST = ip;
          # Seerr/Overseerr schreibt config + logs sonst relativ zum Store-Paket (EROFS).
          CONFIG_DIRECTORY = "${stateDir}/config";
        };
      };
    })
  ];
}
