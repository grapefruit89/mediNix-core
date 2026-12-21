# ---
# id: "cluster-contract"
# kind: module
# num: 508
# title: "Cluster-Vertrag: gemeinsame Host-Werte fuer Server-, Player- und Observer-Host"
# status: active
# anchors: ["ssot-principle", "separation-of-concerns"]
# upstream: "intern"
# ---
# Architektur (KISS-Default): Automatisches Finden im vertrauenswuerdigen Heim-LAN via
# nativem systemd-resolved mDNS (`.local`, z. B. `<server>.local` / `<player>.local`,
# ohne Avahi) + `IPAddressAllow` auf das LAN-Subnetz.
# Sicherheitsgrenze (80/20): TLS authentifiziert den Collector gegenueber dem Player
# (Zertifikats-Pinning); Client-Authentifizierung entfaellt bewusst. Die Zugriffsgrenze
# fuer den LAN-Ingest bleibt lanCidrs + IPAddressAllow.
# Optionaler Ausbaupfad (`medinix.network.lanMesh`): Falls spaeter kryptografische
# Isolation im LAN oder Betrieb in fremden Netzen noetig wird, `lanMesh`
# (Punkt-zu-Punkt-WireGuard mit Endpoint `<server>.local:51820` und festen Tunnel-IPs)
# aktivieren; die Schluessel werden hostlokal deklariert (kein Enrollment-Dienst
# im 80/20-Pfad).
#
# Externer Collector: `medinix.cluster.collectorHost` leer lassen = Server-Rolle
# bleibt lokaler Collector (bisheriges Verhalten). Gesetzt = Server/Player senden
# an den genannten Host; der Server startet dann keine zentrale Victoria-Instanz
# mehr. Die observer-Rolle ist selbst der Collector.
# 50-foundation/508-cluster-contract.nix — gemeinsamer Vertrag zwischen Server-,
# Player- und Observer-Host. Die konkreten Werte kommen aus den jeweiligen
# host-examples/*/local.nix; hier stehen nur Schema und generische Defaults.
{ config, lib, ... }:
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
    lanCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "LAN-Subnetz-CIDRs der vertrauenswuerdigen Heim-LAN-Zone (keine Geraete-IP-Allowlist).";
    };
    collectorServiceType = lib.mkOption {
      type = lib.types.str;
      default = "_medinix-collector._tcp";
      description = "DNS-SD-Servicetyp der Collector-Faehigkeit (Rolle/Faehigkeit, kein Hostname).";
    };
    collectorHost = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = ''
        Optionaler expliziter Hostname/IP des Observability-Collectors (z. B.
        observer-/VPS-Rolle). Leer = Server-Rolle bleibt lokaler Collector.
        Gesetzt = Server/Player senden an diesen Host (HTTPS, Vertrauensanker
        ueber collectorTrustAnchorPem oder trustedCertificateFile).
      '';
    };
    collectorTrustAnchorPem = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Oeffentliches Collector-Zertifikat (PEM) als deklarativer Vertrauensanker fuer HTTPS-Pinning auf Server/Player/Observer.";
    };
    collectorScrapeTargets = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Explizite Prometheus-Scrape-Ziele (host:port) fuer die observer-Rolle, z. B. Server-/Player-node_exporter.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (config.medinix.role == "server" && config.medinix.cluster.collectorHost == "") {
      medinix.victoria.logs.ingestAllowedCidrs = lib.mkDefault config.medinix.cluster.lanCidrs;
      medinix.victoria.metrics.extraScrapeTargets = lib.mkDefault [
        "${config.medinix.cluster.playerHost}:${toString config.medinix.observability.nodeExporter.port}"
      ];
      medinix.network.lanDiscovery.serviceType = lib.mkDefault config.medinix.cluster.collectorServiceType;
      medinix.network.lanDiscovery.servicePort = lib.mkDefault config.medinix.victoria.logs.ingestPort;
      medinix.observability.journalUpload.url = lib.mkDefault (
        if (config.medinix.victoria.logs.tls.enable or false) then
          "https://127.0.0.1:${toString config.medinix.victoria.logs.ingestPort}/insert/journald"
        else
          "http://127.0.0.1:${toString config.medinix.victoria.logs.port}/insert/journald"
      );
      medinix.observability.journalUpload.trustedCertificateFile =
        lib.mkIf (config.medinix.victoria.logs.tls.enable or false)
          (lib.mkDefault "/var/lib/medinix/tls/collector.crt");
    })
    (lib.mkIf (config.medinix.role == "server" && config.medinix.cluster.collectorHost != "") {
      medinix.observability.journalUpload.url = lib.mkDefault "https://${config.medinix.cluster.collectorHost}:${toString config.medinix.victoria.logs.ingestPort}/insert/journald";
      medinix.observability.journalUpload.trustAnchorPem = lib.mkDefault config.medinix.cluster.collectorTrustAnchorPem;
    })
    (lib.mkIf (config.medinix.role == "player") {
      medinix.observability.journalUpload.discovery.enable = lib.mkDefault (
        config.medinix.cluster.collectorHost == "" && config.medinix.cluster.collectorTrustAnchorPem != ""
      );
      medinix.observability.journalUpload.url = lib.mkDefault (
        if config.medinix.cluster.collectorHost != "" then
          "https://${config.medinix.cluster.collectorHost}:${toString config.medinix.victoria.logs.ingestPort}/insert/journald"
        else if config.medinix.observability.journalUpload.discovery.enable then
          ""
        else if config.medinix.cluster.collectorTrustAnchorPem != "" then
          "https://${config.medinix.cluster.serverHost}:${toString config.medinix.victoria.logs.ingestPort}/insert/journald"
        else
          ""
      );
      medinix.observability.journalUpload.trustAnchorPem = lib.mkDefault config.medinix.cluster.collectorTrustAnchorPem;
      medinix.observability.journalUpload.discovery.serviceType =
        lib.mkDefault config.medinix.cluster.collectorServiceType;
      medinix.observability.nodeExporter.allowedCidrs = lib.mkDefault config.medinix.cluster.lanCidrs;
    })
    (lib.mkIf (config.medinix.role == "observer") {
      medinix.victoria.logs.ingestAllowedCidrs = lib.mkDefault config.medinix.cluster.lanCidrs;
      medinix.victoria.metrics.extraScrapeTargets = lib.mkDefault config.medinix.cluster.collectorScrapeTargets;
      medinix.network.lanDiscovery.serviceType = lib.mkDefault config.medinix.cluster.collectorServiceType;
      medinix.network.lanDiscovery.servicePort = lib.mkDefault config.medinix.victoria.logs.ingestPort;
      medinix.observability.journalUpload.url = lib.mkDefault (
        if (config.medinix.victoria.logs.tls.enable or false) then
          "https://127.0.0.1:${toString config.medinix.victoria.logs.ingestPort}/insert/journald"
        else
          "http://127.0.0.1:${toString config.medinix.victoria.logs.port}/insert/journald"
      );
      medinix.observability.journalUpload.trustedCertificateFile =
        lib.mkIf (config.medinix.victoria.logs.tls.enable or false)
          (lib.mkDefault "/var/lib/medinix/tls/collector.crt");
    })
  ];
}
