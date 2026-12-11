# ---
# id: "531-core-arrs"
# title: "Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536)"
# domain: 53
# folder: "53-acquisition"
# status: active
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-532, ADR-5050
# anchors: ["twelve-factor-app", "least-privilege", "dry"]
# provides: []
# requires: ["53-acquisition/arr-factory"]
# ---
# 53-acquisition/531-core-arrs.nix — das unverzichtbare Kern-Trio in einer Datei.
#
# Die drei Module waren je ~1 KiB und riefen dieselbe Factory auf. Ihre
# Dienst-Nummern (532/533/536 -> Ports/UIDs 5320/5330/5360) kommen unveraendert
# aus der Registry; `medinix.sonarr|radarr|prowlarr.*` bleibt identisch.
#
# Prowlarr bleibt bewusst OHNE VPN-Killswitch (Indexer brauchen WAN-Zugang);
# der Killswitch ist ausschliesslich fuer SABnzbd reserviert.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ((import ./arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "sonarr";
      title = "Sonarr";
      description = "Serien-Verwaltung & Automatisierung";
      binaryName = "Sonarr";
      enableDescription = "Sonarr TV Series Manager";
      category = "tv";
      ramBudget = "1.5G";
      opsNotes = "Arr-Serien-Management mit Prowlarr- und SABnzbd-Kopplung.";
      extraOptions = {
        rootFolder = lib.mkOption {
          type = lib.types.str;
          default = config.medinix.storage.mediaRoot + "/series";
          description = "Arr root folder (API-configured via provisioning).";
        };
        qualityProfile = lib.mkOption {
          type = lib.types.str;
          default = "HD-1080p";
          description = "Arr quality profile name (API-configured via provisioning).";
        };
      };
    })
    ((import ./arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "radarr";
      title = "Radarr";
      description = "Filme-Verwaltung & Automatisierung";
      binaryName = "Radarr";
      enableDescription = "Radarr Movies Manager";
      category = "movies";
      ramBudget = "1.5G";
      opsNotes = "Arr-Filme-Management mit Prowlarr- und SABnzbd-Kopplung.";
      extraOptions = {
        rootFolder = lib.mkOption {
          type = lib.types.str;
          default = config.medinix.storage.mediaRoot + "/movies";
          description = "Arr root folder (API-configured via provisioning).";
        };
        qualityProfile = lib.mkOption {
          type = lib.types.str;
          default = "HD-1080p";
          description = "Arr quality profile name (API-configured via provisioning).";
        };
      };
    })
    ((import ./arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "prowlarr";
      title = "Prowlarr";
      description = "Indexer-Proxy & Integration";
      binaryName = "Prowlarr";
      enableDescription = "Prowlarr Indexer Proxy";
      role = "indexer";
      apiVersion = "v1";
      ramBudget = "512M";
      allowedPeers = [ "sabnzbd" ];
      updateMechanism = "External";
      opsNotes = "Indexer-Proxy für Sonarr, Radarr, Lidarr und Readarr.";
    })
  ];
}
