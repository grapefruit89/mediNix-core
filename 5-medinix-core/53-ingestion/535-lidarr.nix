# ---
# id: "lidarr"
# kind: module
# num: 535
# title: "Lidarr — Music Download Manager (53-ingestion, Service 535)"
# status: active
# anchors: ["twelve-factor-app", "least-privilege", "separation-of-concerns"]
# upstream: "github:Lidarr/Lidarr"
# changelog: "https://github.com/Lidarr/Lidarr/releases"
# version_source: "nixpkgs"
# provides: ["lidarr"]
# requires: ["arr-factory"]
# package: "lidarr"
# ---
# 53-ingestion/535-lidarr.nix — ein Programm, eine Datei (dendritische Struktur).
# Nur das untrennbare Kern-Trio Sonarr/Radarr/Prowlarr bleibt in
# `531-core-arrs.nix` gebuendelt.
{
  config,
  lib,
  pkgs,
  ...
}:

import ../lib/arr-factory.nix { inherit lib config pkgs; } {
  name = "lidarr";
  num = (import ../lib/programm-register.nix).numOf "lidarr";
  title = "Lidarr";
  description = "Musik-Verwaltung & Automatisierung";
  binaryName = "Lidarr";
  enableDescription = "Lidarr Music Download Manager";
  category = "music";
  apiVersion = "v1";
  ramBudget = "1G";
  opsNotes = "Arr-Musik-Management mit Prowlarr- und SABnzbd-Kopplung.";
  extraOptions = {
    rootFolder = lib.mkOption {
      type = lib.types.str;
      default = config.medinix.storage.mediaRoot + "/music";
      description = "Lidarr root folder (API-configured via provisioning; Standard: mediaRoot/music).";
    };
  };
}
