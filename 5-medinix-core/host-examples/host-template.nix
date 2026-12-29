# ---
# id: "host-template"
# kind: doc
# title: "Blanko-Host (duenne Anbindung an nixosModules.minimal)"
# status: example
# anchors: ["declarative", "host-vs-guest", "least-privilege"]
# upstream: "intern"
# ---
# 5-medinix-core/host-examples/host-template.nix — Kopiervorlage fuer einen NEUEN Zielhost.
#
# Bindet die minimale mediNix-Rolle (`nixosModules.minimal`) ein. Alle
# konkreten Host-Werte (Disks/Mounts, IP, Keys, Domain) setzt der Host in
# diesem Wrapper bzw. in einer lokalen, nicht versionierten Datei.
#
# Benutzung:
#   1. Datei in das Host-Repo kopieren (z. B. machines/<host>/default.nix).
#   2. Alle REPLACE-Markierungen ersetzen.
#   3. GPU-Familie setzen — `lspci -nn -d ::0300` zeigt sie
#      (none | intel-legacy | intel-modern | amd | nvidia).
#   4. nixos-rebuild build; erst danach switch.
#
# Doku: docs/HOST-PROFILES.md
{ inputs, ... }:
{
  imports = [ inputs.mediNix-core.nixosModules.minimal ];

  # ── Host-Identitaet ────────────────────────────────────────────────────
  networking.hostName = "REPLACE-ME-HOSTNAME";

  services.openssh.enable = true;
  users.users.medinix = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB0templateExampleKeyNichtEchtGenutzt template-check@mediNix"
    ];
  };
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = "no";
  };

  # ── GPU-Familie (eine Zeile entscheidet alles Weitere) ─────────────────
  # intel-legacy = Gen 9…11 (z. B. Coffee Lake), intel-modern = Gen 12+ (Xe).
  medinix.host.gpu.vendor = "none"; # REPLACE-ME nach lspci -nn -d ::0300

  medinix = {
    enable = true;

    # Beispiel ohne WLAN: Recovery explizit aus (sonst braucht es wireless-Konfiguration).
    network.wlanRecovery.enable = false;

    # Platzhalter-Domain (RFC 2606), NICHT .local.
    domain = "media.example.com";

    # Disk-Pfade sind Platzhalter (/mnt/ssd, /mnt/hdd).
    # Echte Geraete hier ueberschreiben — by-label/by-uuid, nie /dev/sdX:
    # fileSystems."/mnt/ssd".device = "/dev/disk/by-uuid/REPLACE-ME";

    # SSH-Zugang: ausschliesslich Ed25519 (die Engine sperrt andere Typen).
    # security.loginKeys = [
    #   "ssh-ed25519 AAAA…REPLACE-ME benutzer@host"
    # ];

    # Jellyfin nutzt das OIDC-Plugin gegen Pocket ID (Pflicht); ein
    # Admin-Credential ist optionaler Bootstrap:
    #   systemd-creds encrypt --name=jellyfin-admin --with-key=host+tpm2 …
    jellyfin = {
      enable = true;
      sso.enable = true;
      adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
    };
    sonarr.enable = true;
    radarr.enable = true;
    prowlarr.enable = true;

    # Ingress: 55-core bleibt WAN-faehig. trustedCidrs ist Pflicht — mediNix
    # vertraut RFC1918 nicht implizit, und 511 weist Nicht-Privat-Netze ab.
    ingress = {
      enable = true;
      trustedCidrs = [ "10.0.0.0/24" ]; # REPLACE-ME eigenes LAN
      # WAN (55-core) braucht ACME/custom-TLS; tls.mode = "internal" ist
      # LAN-only und legitimiert kein WAN (#257). REPLACE-ME: eigene
      # Domain + versiegeltes ACME-Credential eintragen.
      tls = {
        mode = "off";
        acmeHost = "example.com"; # REPLACE-ME, muss domain abdecken
        acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
      };
    };
  };
}
