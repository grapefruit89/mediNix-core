# ---
# id: "host-template"
# title: "Blanko-Host-Vorlage (Kopiervorlage fuer einen echten Zielhost)"
# domain: 50
# folder: "examples/host-template"
# status: example
# complexity: 2
# last_reviewed: 2026-12-10
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth", "least-privilege"]
# ---
# examples/host-template/host.nix — Kopiervorlage, KEIN Default-Modul.
#
# Zweck: zeigen, welche Entscheidungen ein Host treffen MUSS und welche er an
# mediNix-core delegiert. Alle Werte hier sind Platzhalter (RFC-5737-Netze,
# "REPLACE-…"-Labels) — diese Datei enthaelt bewusst KEINE echte IP, keine
# Disk-UUID und kein Secret.
#
# Benutzung:
#   1. Datei in das Host-Repo kopieren (z. B. machines/<host>/default.nix).
#   2. Alle REPLACE-Markierungen durch echte Werte ersetzen.
#   3. GPU-Familie setzen — `lspci -nn -d ::0300` zeigt sie (siehe README).
#   4. nixos-rebuild build; erst danach switch.
#
# Was der Host liefert: Disks/Mounts, GPU-Familie, LAN-CIDR, SSH-Keys.
# Was mediNix-core liefert: Services, Caddy, Registry/UIDs, Härtung, Backups.
#
{ inputs, ... }:
{
  imports = [
    inputs.mediNix-core.nixosModules.default
    ./gpu.nix
  ];

  # ── 1. Physische Datentraeger (Host-Wahrheit) ──────────────────────────
  # by-label/by-uuid statt /dev/sdX: Namen sind stabil, Kernel-Buchstaben
  # sind es nicht. nofail + Timeout: ein fehlendes Medium darf den Boot
  # nicht blockieren (Headless-Host ohne Bildschirm).
  fileSystems."/mnt/ssd" = {
    device = "/dev/disk/by-label/REPLACE-ME-SSD";
    fsType = "ext4";
    options = [
      "noatime"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  fileSystems."/mnt/hdd" = {
    device = "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
    fsType = "xfs";
    options = [
      "noatime"
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  # ── 2. GPU-Familie (eine Zeile entscheidet alles Weitere) ──────────────
  # none | intel-legacy | intel-modern | amd | nvidia
  # intel-legacy = Gen 9…11 (z. B. Coffee Lake), intel-modern = Gen 12+ (Xe).
  medinix.host.gpu.vendor = "none"; # REPLACE-ME nach lspci -nn -d ::0300

  # ── 3. Host-Identitaet ─────────────────────────────────────────────────
  networking.hostName = "REPLACE-ME-HOSTNAME";

  # ── 4. mediNix-core ────────────────────────────────────────────────────
  medinix = {
    enable = true;
    domain = "media.example.com"; # Beispiel-Domain (RFC 2606), NICHT .local

    # Speicher-SSOT: alles, was mediNix ueber Pfade wissen muss.
    storage = {
      mediaRoot = "/mnt/ssd/media";
      metadataDir = "/mnt/ssd/metadata";
      backends = {
        hot = "/mnt/ssd";
        cold = "/mnt/hdd";
      };
    };

    # SSH-Zugang: ausschliesslich Ed25519 (die Engine sperrt andere Typen).
    # security.loginKeys = [
    #   "ssh-ed25519 AAAA…REPLACE-ME benutzer@host"
    # ];

    # Media-Kern. Jellyfin braucht ein Passwort als systemd-creds-Blob —
    # ohne Credential bricht der Build (fail-closed):
    #   systemd-creds encrypt --name=jellyfin-admin --with-key=host+tpm2 …
    jellyfin = {
      enable = true;
      adminPasswordCredential = "/var/lib/credstore.encrypted/jellyfin-admin.cred";
      # accel wird aus medinix.host.gpu.vendor abgeleitet — nicht hier setzen.
      # renderDevice = "/dev/dri/renderD128"; # nur bei mehreren GPUs noetig
    };
    sonarr.enable = true;
    radarr.enable = true;
    prowlarr.enable = true;

    # Ingress: LAN-only, kein ACME. trustedCidrs ist Pflicht — mediNix
    # vertraut RFC1918 nicht implizit, und 511 weist Nicht-Privat-Netze ab
    # (fail-closed). 10.0.0.0/24 ist ein privater Platzhalter, kein echtes LAN.
    ingress = {
      enable = true;
      trustedCidrs = [ "10.0.0.0/24" ]; # REPLACE-ME eigenes LAN
      tls.mode = "off";
    };
  };
}
