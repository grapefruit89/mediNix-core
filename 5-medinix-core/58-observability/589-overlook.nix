# ---
# id: "589-overlook"
# title: "Overlook — Homelab-Dashboard (read-only Aggregator)"
# domain: 58
# folder: 58-observability
# status: active
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-58
# requires: ["50-core/500-framework", "50-core/service-factory", "58-observability/582-gatus"]
# anchors: ["observability", "least-privilege", "single-binary"]
# ---
# Darstellen ist nicht Pruefen: Gatus probt und alarmiert, Overlook liest die
# Quellen (Gatus, Apps) per GET und stellt sie auf einer Seite dar. Es laeuft
# keine Pruefung, schreibt nichts, alarmiert nie — deshalb ist es auch kein
# Ersatz fuer Gatus, sondern die Sicht darauf.
#
# Es haelt Admin-Keys fuer die Arr-APIs: accessGroup bleibt internal, nie
# public/stream/idp. Keys kommen als Umgebungsvariablen (EnvironmentFile),
# nie ueber die Browser-Schicht.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.overlook;
  framework = import ../50-core/500-framework.nix { inherit lib; };
  inherit (framework) services;
  inherit (services.overlook)
    num
    port
    uid
    stateDir
    ;

  conn = import ../50-core/service-factory.nix { inherit lib config pkgs; };
  overlook = pkgs.callPackage ../packages/overlook { };

  # Gatus ist die Quelle, die es hier schon gibt. Weitere Quellen (Jellyfin,
  # ABS, Arr-APIs) brauchen Keys und werden bewusst vom Host konfiguriert.
  defaultSettings = lib.optionalAttrs config.medinix.gatus.enable {
    sources.gatus = [
      { url = "http://127.0.0.1:${toString services.gatus.port}"; }
    ];
  };

  settings = lib.recursiveUpdate defaultSettings cfg.settings;
in
{
  options.medinix.overlook = {
    enable = lib.mkEnableOption "Overlook-Dashboard (read-only Aggregator, kein Alarmpfad)";

    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = ''
        Inhalt von `overlook.yaml` (sources, apps). Wird ueber den
        Gatus-Default gemerged. Keys gehoeren NICHT hierher, sondern als
        `''${VAR}` in `environmentFile`.
      '';
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Datei mit `KEY=value`-Zeilen fuer die Quellen-Zugangsdaten. Muss fuer
        den Benutzer `overlook` lesbar sein; empfohlen: 0600 overlook:overlook.
        Overlook liest `''${VAR}` aus der Umgebung, eine `.env` im Konfigordner
        ist nicht noetig.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        medinix.manifest.overlook = {
          inherit (cfg) enable;
          inherit num;
          accessGroup = "internal";
          ui = {
            title = "Overlook";
            description = "Homelab-Dashboard (read-only)";
            icon = "overlook";
            group = "Observability";
            showOnLanding = true;
          };
          monitoring = {
            enable = true;
            type = "http";
            healthPath = "/";
            expectedStatus = 200;
          };
          ops = {
            priority = "low";
            ramBudget = "128M";
            notes = "Aggregiert Gatus und App-APIs; alarmiert nie, schreibt nie.";
          };
          sources = {
            upstream = "https://github.com/bnlqn/overlook";
            repo = "https://github.com/bnlqn/overlook";
          };
        };

        environment.etc."overlook/overlook.yaml".source =
          (pkgs.formats.yaml { }).generate "overlook.yaml"
            settings;
      }

      (conn {
        name = "overlook";
        ownsAccount = false;
        inherit uid stateDir;
        execStart = "${lib.getExe overlook} -config /etc/overlook/overlook.yaml -listen 127.0.0.1:${toString port}";
        profile = "base";
        extraConfig = {
          # Die Quellen liegen lokal oder im LAN; nichts nach aussen.
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          EnvironmentFile = lib.optional (cfg.environmentFile != null) cfg.environmentFile;
          # Overlook schreibt nichts — kein StateDirectory-Inhalt noetig, aber
          # die Factory legt es an; ReadOnlyPaths macht die Konfiguration dicht.
          ReadOnlyPaths = [ "/etc/overlook" ];
        };
      })
    ]
  );
}
