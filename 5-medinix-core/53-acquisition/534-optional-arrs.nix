# ---
# id: "534-optional-arrs"
# title: "Optionale Arrs: Readarr (534), Lidarr (535)"
# domain: 53
# folder: "53-acquisition"
# status: active
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-532, ADR-5050
# anchors: ["twelve-factor-app", "least-privilege", "dry"]
# provides: []
# requires: ["53-acquisition/arr-factory"]
# ---
# 53-acquisition/534-optional-arrs.nix — die beiden optionalen Arrs.
#
# Readarr und Lidarr waren je unter 900 Byte. Dienst-Nummern (534/535) und
# `medinix.readarr|lidarr.*` bleiben unveraendert; beide sind per Default aus.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ((import ./arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "readarr";
      title = "Readarr";
      description = "Bücher- & Hörbuch-Verwaltung";
      binaryName = "Readarr";
      enableDescription = "Readarr Books Manager";
      category = "books";
      apiVersion = "v1";
      ramBudget = "1G";
      opsNotes = "Arr-Book-Management mit Prowlarr- und SABnzbd-Kopplung.";
    })
    ((import ./arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "lidarr";
      title = "Lidarr";
      description = "Musik-Verwaltung & Automatisierung";
      binaryName = "Lidarr";
      enableDescription = "Lidarr Music Download Manager";
      category = "music";
      apiVersion = "v1";
      ramBudget = "1G";
      opsNotes = "Arr-Musik-Management mit Prowlarr- und SABnzbd-Kopplung.";
    })
  ];
}
