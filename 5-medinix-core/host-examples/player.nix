# ---
# id: "player-example"
# title: "Anonymes Player-Fixture (nixosModules.player)"
# domain: 50
# folder: "host-examples"
# status: example
# complexity: 1
# last_reviewed: 2026-12-15
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "least-privilege"]
# ---
# 5-medinix-core/host-examples/player.nix — anonymes, rein synthetisches
# Player-Beispiel. Keine echten Host-Werte; Adressen sind RFC 5737.
{ inputs, ... }:
{
  imports = [ inputs.mediNix-core.nixosModules.player ];

  networking.hostName = "medinix-player";

  # Synthetisches WLAN-Profil, damit die fail-closed Recovery-Vertraege
  # (wireless.enable + networks + secretsFile) im Player-Beispiel greifen.
  networking.wireless = {
    enable = true;
    secretsFile = "/run/secrets/wireless.env";
    networks."example-wlan".pskRaw = "ext:example";
  };

  services.openssh.enable = true;
  users.users.medinix = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB0playerExampleKeyNichtEchtGenutzt player-check@mediNix"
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

    cluster = {
      serverLanIp = "192.0.2.10";
      playerLanIp = "192.0.2.20";
    };
  };
}
