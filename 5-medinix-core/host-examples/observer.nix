# ---
# id: "observer-example"
# kind: doc
# title: "Anonymes Observer-Fixture (nixosModules.observer)"
# status: example
# anchors: ["declarative", "host-vs-guest", "least-privilege"]
# upstream: "intern"
# ---
# 5-medinix-core/host-examples/observer.nix — anonymes, rein synthetisches
# Observer-/VPS-Beispiel. Keine echten Host-Werte; Adressen sind RFC 5737.
{ inputs, ... }:
{
  imports = [ inputs.mediNix-core.nixosModules.observer ];

  networking.hostName = "medinix-observer";

  services.openssh.enable = true;
  users.users.medinix = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB0observerExampleKeyNichtEchtGenutzt observer-check@mediNix"
    ];
  };
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = "no";
  };

  medinix = {
    domain = "example.com";

    # Beispiel ohne WLAN: Recovery explizit aus (sonst braucht es wireless-Konfiguration).
    network.wlanRecovery.enable = false;

    # Der Observer ist selbst Collector; lokale Telemetrie bleibt bewusst
    # loopback-only im lite-Tier.
    observability = {
      nodeExporter.enable = true;
      journalUpload.enable = true;
    };
  };
}
