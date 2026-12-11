# ---
# id: "535-lidarr"
# title: "Lidarr — Music Download Manager (53-acquisition, Service 535)"
# domain: 53
# folder: 53-acquisition
# status: active
# complexity: 3
# last_reviewed: 2026-12-11
# logo: https://cdn.jsdelivr.net/gh/grapefruit89/logorepo@main/logos/lidarr.svg
# links:
#   adr: ADR-532, ADR-5050
# provides: []
# requires: ["53-acquisition/arr-factory"]
# ports: [5350]
# anchors: ["twelve-factor-app", "least-privilege", "producer"]
# ---
# 53-acquisition/535-lidarr.nix — ein Programm, eine Datei (dendritische Struktur).
# Nur das untrennbare Kern-Trio Sonarr/Radarr/Prowlarr bleibt in
# `531-core-arrs.nix` gebuendelt.
{
  config,
  lib,
  pkgs,
  ...
}:

import ./arr-factory.nix { inherit lib config pkgs; } {
  name = "lidarr";
  title = "Lidarr";
  description = "Musik-Verwaltung & Automatisierung";
  binaryName = "Lidarr";
  enableDescription = "Lidarr Music Download Manager";
  category = "music";
  apiVersion = "v1";
  ramBudget = "1G";
  opsNotes = "Arr-Musik-Management mit Prowlarr- und SABnzbd-Kopplung.";
}
