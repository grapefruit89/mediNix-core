# ---
# id: "core-arrs"
# kind: module
# num: 531
# title: "Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536)"
# status: active
# anchors: ["twelve-factor-app", "least-privilege", "dry"]
# upstream: "intern"
# provides: ["core-arrs", "sonarr", "radarr", "prowlarr"]
# requires: ["arr-factory"]
# ---
# 53-ingestion/531-core-arrs.nix — das unverzichtbare Kern-Trio in einer Datei.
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
  # _3 ingestion
  imports = [
    ((import ../lib/arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "sonarr";
      num = (import ../lib/programm-register.nix).numOf "sonarr";
      realization = "factory";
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
          default = "German 1080p HEVC";
          description = "Default quality profile name (SSoT: 537-recyclarr.nix/profile_sync.py; API-configured via provisioning).";
        };
      };
    })
    ((import ../lib/arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "radarr";
      num = (import ../lib/programm-register.nix).numOf "radarr";
      realization = "factory";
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
          default = "German 1080p HEVC";
          description = "Default quality profile name (SSoT: 537-recyclarr.nix/profile_sync.py; API-configured via provisioning).";
        };
      };
    })
    ((import ../lib/arr-factory.nix { inherit lib config pkgs; }).mk {
      name = "prowlarr";
      num = (import ../lib/programm-register.nix).numOf "prowlarr";
      realization = "factory";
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
