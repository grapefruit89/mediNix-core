# ---
# id: "simple"
# kind: doc
# title: "Minimale mediNix-Host-Konfiguration (Beispiel)"
# status: example
# anchors: ["least-privilege", "dry", "separation-of-concerns"]
# upstream: "intern"
# ---
# 5-medinix-core/host-examples/simple.nix — Minimal mediNix-core host config
#
# Use case: LAN-only media server, no VPN, no external access.
# What the host provides: disk mounts + storage paths.
# Everything else (services, Caddy, guardrails) comes from mediNix-core.
#
# After nixos-rebuild switch:
#   http://jellyfin.lan → Jellyfin (Caddy, LAN-only)
#   http://jellyfin.<domain> → Jellyfin (Caddy, LAN-only)
#
{ inputs, ... }:
{
  imports = [
    inputs.mediNix-core.nixosModules.default
  ];

  # ── Physical disk mounts (host responsibility) ─────────────────────────
  fileSystems."/mnt/ssd" = {
    device = "/dev/disk/by-label/SSD";
    fsType = "ext4";
    options = [ "nofail" ];
  };

  fileSystems."/mnt/hdd" = {
    device = "/dev/disk/by-label/media-01";
    fsType = "xfs";
    options = [
      "noatime"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  # ── mediNix-core ────────────────────────────────────────────────────────
  medinix = {
    enable = true;
    domain = "media.example.com"; # LAN unicast domain (NOT .local)

    # Storage — points to physical mount
    storage = {
      mediaRoot = "/mnt/ssd/media";
      metadataDir = "/mnt/ssd/cache";
      backends = {
        hot = "/mnt/ssd";
        cold = "/mnt/hdd";
      };
    };

    # Services — enable what you need
    jellyfin = {
      enable = true;
      # OIDC-Plugin gegen Pocket ID ist Pflicht; Admin-Credential optional.
      sso.enable = true;
      # systemd-creds encrypt --with-key=tpm2+host …
      adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
    };
    sonarr.enable = true;
    radarr.enable = true;
    prowlarr.enable = true;
    seerr.enable = true;

    # Ingress — Caddy, LAN-only: die 55-core-Dienste bleiben im Manifest
    # WAN-faehig (#257), werden hier aber per Vhost-Override effektiv auf
    # "internal" gesetzt. tls.mode = "internal" ist die LAN-CA und
    # legitimiert keine WAN-Exposition; fuer WAN waere ACME (acmeHost +
    # acmeCredential) oder tls.mode = "custom" noetig.
    ingress = {
      enable = true;
      # Kein implizites Vertrauen auf RFC1918: das LAN muss explizit stehen,
      # sonst bricht die Assertion den Build.
      trustedCidrs = [ "192.168.1.0/24" ];
      tls.mode = "internal";
      vhosts = {
        jellyfin.accessGroup = "internal";
        seerr.accessGroup = "internal";
      };
    };
  };
}
