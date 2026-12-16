# ---
# id: "cluster-contract"
# num: 508
# title: "Cluster-Vertrag: gemeinsame Host-Werte fuer Server- und Player-Host"
# status: active
# anchors: ["ssot-principle", "separation-of-concerns"]
# upstream: "intern"
# ---
# Architektur (KISS-Default): Automatisches Finden im vertrauenswuerdigen Heim-LAN via
# nativem systemd-resolved mDNS (`.local`, z. B. `<server>.local` / `<player>.local`,
# ohne Avahi) + `IPAddressAllow` auf das LAN-Subnetz.
# Optionaler Ausbaupfad (`medinix.network.lanMesh`): Falls spaeter kryptografische
# Isolation im LAN oder Betrieb in fremden Netzen noetig wird, `lanMesh`
# (Punkt-zu-Punkt-WireGuard mit Endpoint `<server>.local:51820` und festen Tunnel-IPs)
# aktivieren; Trust-Bootstrap dann ueber `hostctl enroll` oder einen 256-Bit-Join-Key
# auf `MEDINIX_CFG` (nicht ueber USB-Seriennummern).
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
    serverHost = lib.mkOption {
      type = lib.types.str;
      default = "medinix-server.local";
      description = "mDNS-/LAN-Hostname des Server-Hosts als `.local`-Default ohne feste LAN-IP-Pflicht.";
    };
    playerHost = lib.mkOption {
      type = lib.types.str;
      default = "medinix-player.local";
      description = "mDNS-/LAN-Hostname des Player-Hosts als `.local`-Default ohne feste LAN-IP-Pflicht.";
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
