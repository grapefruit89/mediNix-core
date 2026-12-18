# ---
# id: "server-example"
# title: "Anonymes Server-Fixture (nixosModules.server)"
# domain: 50
# folder: "host-examples"
# status: example
# complexity: 1
# last_reviewed: 2026-12-15
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "least-privilege"]
# ---
# 5-medinix-core/host-examples/server.nix — anonymes, rein synthetisches
# Server-Beispiel. Keine echten Host-Werte; Adressen sind RFC 5737.
{ inputs, ... }:
{
  imports = [ inputs.mediNix-core.nixosModules.server ];

  networking.hostName = "medinix-server";

  services.openssh.enable = true;
  users.users.medinix = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB0serverExampleKeyNichtEchtGenutzt server-check@mediNix"
    ];
  };
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = "no";
  };

  medinix = {
    domain = "example.com";
    host.gpu.vendor = "intel-legacy";

    # Beispiel ohne WLAN: Recovery explizit aus (sonst braucht es wireless-Konfiguration).
    network.wlanRecovery.enable = false;

    cluster = {
      serverLanIp = "192.0.2.10";
      playerLanIp = "192.0.2.20";
    };

    ingress = {
      enable = true;
      trustedCidrs = [ "10.0.0.0/24" ];
      tls.mode = "off";
    };

    jellyfin = {
      enable = true;
      adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
    };
    sonarr.enable = true;
    radarr.enable = true;
    prowlarr.enable = true;
  };
}
