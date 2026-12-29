# ---
# id: "extended-arrs"
# kind: module
# num: 534
# title: "Extended Arr Pair: Readarr (534), Lidarr (535)"
# status: active
# anchors: ["twelve-factor-app", "least-privilege", "separation-of-concerns", "dry"]
# upstream: "intern"
# provides: ["extended-arrs", "readarr", "lidarr"]
# requires: ["arr-factory"]
# ---
# 53-ingestion/534-extended-arrs.nix — extended *arr pair in one file.
#
# Readarr (534) and Lidarr (535) are thin wrapper modules that call the same
# arr-factory. Their service numbers, ports and UIDs continue to come from the
# registry; `medinix.readarr.*` and `medinix.lidarr.*` remain unchanged.
# The core trio Sonarr/Radarr/Prowlarr lives in 531-core-arrs.nix.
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
      name = "readarr";
      num = (import ../lib/programm-register.nix).numOf "readarr";
      realization = "factory";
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
    })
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
