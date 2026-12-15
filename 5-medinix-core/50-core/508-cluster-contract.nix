# ---
# id: "508-cluster-contract"
# title: "Cluster-Vertrag: gemeinsame Host-Werte fuer Server- und Player-Host"
# domain: 50
# folder: "50-core"
# status: active
# complexity: 2
# last_reviewed: 2026-12-14
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth", "host-vs-guest"]
# provides: ["options.medinix.cluster"]
# requires: []
# ---
# 50-core/508-cluster-contract.nix — gemeinsamer Vertrag zwischen Server- und
# Player-Host. Die konkreten Werte kommen aus den jeweiligen host-examples/*/
# local.nix; hier stehen nur Schema und generische Defaults.
{ lib, ... }:
{
  options.medinix.cluster = {
    serverLanIp = lib.mkOption {
      type = lib.types.str;
      default = "192.0.2.10";
      description = "LAN-IP des Server-/Reverse-Proxy-Hosts (Host-Wert).";
    };
    playerLanIp = lib.mkOption {
      type = lib.types.str;
      default = "192.0.2.20";
      description = "LAN-IP des Player-Hosts (Host-Wert).";
    };
    jellyfinDomain = lib.mkOption {
      type = lib.types.str;
      default = "jellyfin.example.com";
      description = "Jellyfin-Domain im gemeinsamen Cluster.";
    };
    idDomain = lib.mkOption {
      type = lib.types.str;
      default = "id.example.com";
      description = "Identity-/OIDC-Domain im gemeinsamen Cluster.";
    };
  };
}
