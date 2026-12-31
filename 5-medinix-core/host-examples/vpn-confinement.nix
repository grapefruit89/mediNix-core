# ---
# id: "vpn-confinement"
# kind: doc
# title: "Usenet-VPN-Confinement (Beispiel)"
# status: example
# anchors: ["defense-in-depth", "least-privilege", "separation-of-concerns"]
# upstream: "intern"
# ---
# 5-medinix-core/host-examples/vpn-confinement.nix — mediNix-core with VPN + Usenet Sandbox
#
# Use case: Internet-facing media server. SABnzbd + Prowlarr are sandboxed
# under WireGuard — their traffic never leaves the VPN tunnel (UID kill-switch).
# Jellyfin/Sonarr/Radarr are unaffected by the VPN.
#
# Host provides:
#   - Disk mounts
#   - WireGuard private key (TPM-sealed .cred)
#   - Cloudflare token (TPM-sealed .cred) for ACME + DDNS
#   - SABnzbd Usenet-provider credentials (TPM-sealed .cred)
#
{ inputs, ... }:
{
  imports = [
    inputs.mediNix-core.nixosModules.default
  ];

  # ── Physical disk mounts ───────────────────────────────────────────────
  fileSystems."/mnt/ssd" = {
    device = "/dev/disk/by-label/SSD";
    fsType = "ext4";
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

  # ── Host-Voraussetzungen fuer den VPN-Killswitch (ADR-52) ─────────────
  # Der Killswitch setzt nftables-Tabellen voraus; ohne nftables werden sie
  # deklariert, aber nie geladen - die eingeheerten UIDs entwichen dann.
  networking.nftables.enable = true;
  # Kein IPv6 auf diesem Host. Mit IPv6 muesste medinix.vpn.dns einen
  # IPv6-Resolver enthalten (525 leitet IPv6 ab, R16 fail-closed).
  networking.enableIPv6 = false;

  # ── mediNix-core ────────────────────────────────────────────────────────
  medinix = {
    enable = true;
    domain = "example.com";

    storage = {
      mediaRoot = "/mnt/ssd/media";
      metadataDir = "/mnt/ssd/cache";
      backends = {
        hot = "/mnt/ssd";
        cold = "/mnt/hdd";
      };
    };

    # Services
    jellyfin = {
      enable = true;
      # OIDC-Plugin gegen Pocket ID ist Pflicht; Admin-Credential optional.
      sso.enable = true;
      adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
    };
    sonarr.enable = true;
    radarr.enable = true;
    sabnzbd = {
      enable = true;
      # TPM-sealed credential: systemd-creds encrypt --with-key=tpm2+host usenet.env out.cred
      serverCredentialFile = "/var/lib/credstore.encrypted/sabnzbd-server.cred";
    };
    prowlarr.enable = true;

    # VPN — flake-managed WireGuard interface (526-vpn-interface.nix)
    vpn = {
      enable = true;
      interface = "vpn0";
      address = [ "10.64.0.2/32" ];
      dns = [ "10.64.0.1" ]; # VPN-internal resolver (no leak)

      peer = {
        publicKey = "PEER_PUBLIC_KEY_HERE";
        endpoint = "vpn.provider.com:51820";
        allowedIPs = [
          "0.0.0.0/0"
          "::/0"
        ];
        # TPM-sealed WireGuard PresharedKey (HNDL-Schutz, PP-26-4956)
        # systemd-creds encrypt --with-key=tpm2+host wg-psk.key wg-psk.cred
        presharedKeyCredentialPath = "/var/lib/credstore.encrypted/wg-psk.cred";
      };

      # TPM-sealed WireGuard private key
      # systemd-creds encrypt --with-key=tpm2+host wg-private.key wg-key.cred
      privateKeyCredentialPath = "/var/lib/credstore.encrypted/wg-key.cred";
    };

    # Usenet sandbox — SABnzbd + Prowlarr under UID kill-switch
    usenet-confinement.enable = true;

    # TLS — ACME wildcard via Cloudflare DNS-01 (no port 80/443 WAN needed).
    # mode = "off" + acmeHost: 514 besorgt das Zertifikat, 511 haengt es an die
    # vHosts. "acme" als mode gibt es nicht mehr (off | internal | custom).
    ingress = {
      # Kein implizites Vertrauen auf RFC1918: das LAN muss explizit stehen.
      trustedCidrs = [ "192.168.1.0/24" ];
      tls = {
        mode = "off";
        acmeHost = "example.com";
        # TPM-sealed Cloudflare token (CF_DNS_API_TOKEN=<token>)
        acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
      };
    };

    # DDNS — keep dynamic IP in sync with Cloudflare.
    # Its OWN token, NOT the ACME token (separate blast radius).
    dns.ddns = {
      enable = true;
      cloudflareTokenCredential = "/var/lib/credstore.encrypted/cf-ddns.cred";
    };
  };
}
