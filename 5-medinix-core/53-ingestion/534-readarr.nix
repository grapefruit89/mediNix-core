# ---
# id: "readarr"
# kind: module
# num: 534
# title: "Readarr — Book Management (53-ingestion, Service 534)"
# status: active
# anchors: ["twelve-factor-app", "least-privilege", "separation-of-concerns"]
# upstream: "github:Readarr/Readarr"
# changelog: "https://github.com/Readarr/Readarr/releases"
# version_source: "nixpkgs"
# provides: ["readarr"]
# requires: ["arr-factory"]
# package: "readarr"
# ---
# 53-ingestion/534-readarr.nix — ein Programm, eine Datei (dendritische Struktur).
# Nur das untrennbare Kern-Trio Sonarr/Radarr/Prowlarr bleibt in
# `531-core-arrs.nix` gebuendelt.
{
  config,
  lib,
  pkgs,
  ...
}:

import ../lib/arr-factory.nix { inherit lib config pkgs; } {
  name = "readarr";
  num = (import ../lib/programm-register.nix).numOf "readarr";
  title = "Readarr";
  description = "Bücher- & Hörbuch-Verwaltung";
  binaryName = "Readarr";
  enableDescription = "Readarr Books Manager";
  category = "books";
  apiVersion = "v1";
  ramBudget = "1G";
  opsNotes = "Arr-Book-Management mit Prowlarr- und SABnzbd-Kopplung.";
  extraOptions = {
    rootFolder = lib.mkOption {
      type = lib.types.str;
      default = config.medinix.storage.mediaRoot + "/books";
      description = "Readarr root folder (API-configured via provisioning; Standard: mediaRoot/books).";
    };
  };
}
