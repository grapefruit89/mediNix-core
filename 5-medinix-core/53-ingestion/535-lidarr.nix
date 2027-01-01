# ---
# id: "lidarr"
# kind: module
# num: 535
# title: "Lidarr (535)"
# status: active
# anchors: ["twelve-factor-app", "least-privilege", "separation-of-concerns", "dry"]
# upstream: "intern"
# provides: ["lidarr"]
# requires: ["arr-factory"]
# ---
# 53-ingestion/535-lidarr.nix — Lidarr as thin wrapper module that calls the
# arr-factory. Service number, port and UID come from the registry;
# `medinix.lidarr.*` remains unchanged. The core trio Sonarr/Radarr/Prowlarr
# lives in 531-core-arrs.nix. Readarr (534) was removed 2027-01-02 (Issue
# #306): upstream retired/archived since 2025-06-27, security risk, no
# replacement; number 534 stays free and is not reused.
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
      name = "lidarr";
      num = (import ../lib/programm-register.nix).numOf "lidarr";
      realization = "factory";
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
    })
  ];
}
