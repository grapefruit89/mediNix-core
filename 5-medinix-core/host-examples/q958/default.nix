# ---
# id: "q958-example-default"
# title: "Q958 Living Example — Einstiegspunkt (Fujitsu Esprimo Q958)"
# domain: 50
# folder: "host-examples/q958"
# status: example
# complexity: 3
# last_reviewed: 2026-12-10
# links:
#   adr: ADR-0000
# anchors: ["declarative", "single-source-of-truth", "least-privilege", "host-vs-guest"]
# ---
# 5-medinix-core/host-examples/q958/default.nix — Living Example: ein echter Host, der das portable
# Flake einbindet. Nichts hier wird von mediNix-core importiert; die Datei ist
# Vorlage und Pruefling (flake check `mediNix-example-q958`) zugleich.
#
# Aufteilung nach der Architektur-Grenze (Nix Drama/
# host-invarianz-gast-vs-diktator.md):
#   Host (hier):  Disks, Kernel/Boot, sysctl, SSH-Policy, GPU-Familie, LAN
#   Gast (Flake): Services, Ports/UIDs, Caddy, Haertung, Backups
#
# Echte Werte (Disk-Labels, Domain, SSH-Keys, WG-Endpunkt) gehoeren NICHT in
# dieses Repo. Sie kommen aus einer lokalen, nicht versionierten `local.nix`
# (siehe local.nix.example, per .gitignore ausgeschlossen).
{ inputs, lib, ... }:
{
  imports = [
    # Das Referenzprofil bringt Disks/Boot/Kernel/sysctl/SSH/GPU-Familie,
    # chrony+NTS, nix.gc, Avahi, fstrim, journald und Blocky mit.
    # Der Inhalt lebt in 5-medinix-core/50-core/505-profile-q958.nix.
    inputs.mediNix-core.nixosModules.q958
  ]
  # Optional: echte Host-Werte, nur auf dem Zielrechner vorhanden.
  ++ lib.optional (builtins.pathExists ./local.nix) ./local.nix;

  medinix = {
    enable = true;

    # Hardware-Eckdaten (belegt: LEGACY-Q958-HARVEST §5, i3-9100 / 16 GB).
    hardware.ramGB = lib.mkDefault 16;

    # Platzhalter-Domain (RFC 2606); local.nix ueberschreibt sie.
    domain = lib.mkDefault "media.example.com";

    cluster = {
      serverLanIp = lib.mkDefault "192.0.2.10";
      playerLanIp = lib.mkDefault "192.0.2.20";
      jellyfinDomain = lib.mkDefault "jellyfin.m7c5.de";
      idDomain = lib.mkDefault "id.m7c5.de";
    };

    # Media-Kern. Jellyfin braucht ein Credential (fail-closed), sonst bricht
    # der Build: systemd-creds encrypt --name=jellyfin-admin --with-key=host+tpm2
    jellyfin = {
      enable = lib.mkDefault true;
      adminPasswordCredential = lib.mkDefault "/var/lib/credstore.encrypted/jellyfin-admin.cred";
      # accel kommt aus dem Profil (intel-legacy) — nicht doppelt setzen.
    };
    sonarr.enable = lib.mkDefault true;
    radarr.enable = lib.mkDefault true;
    prowlarr.enable = lib.mkDefault true;

    # Monitoring: Gatus prueft u. a. die mergerfs-Pools (582).
    gatus.enable = lib.mkDefault true;

    # HDD-Schutz: smartd mit `-n standby,q` (weckt keine schlafende Platte).
    diskHealth.enable = lib.mkDefault true;

    # Mover nur bei Platznot (Piggyback), kein HDD-Wake im Leerlauf.
    mover = {
      enable = lib.mkDefault true;
      mode = lib.mkDefault "ondemand";
      # Pflicht (fail-closed, kein Default): Staging auf Tier B, Archiv auf
      # EINER physischen HDD (nicht der Union — 570 lehnt mergerfs als
      # Mover-Ziel ab).
      stagingDir = lib.mkDefault "/mnt/cache/staging";
      archiveDir = lib.mkDefault "/mnt/disk1/archive";
    };

    # Ingress: LAN-only, kein ACME. trustedCidrs ist Pflicht; 10.0.0.0/24 ist
    # ein privater Platzhalter (511 weist Nicht-Privat-Netze ab).
    ingress = {
      enable = lib.mkDefault true;
      trustedCidrs = lib.mkDefault [ "10.0.0.0/24" ];
      tls.mode = lib.mkDefault "off";
    };

    # GeoIP-Allowlist: das lebende Beispiel aktiviert den Mechanismus selbst,
    # damit `mediNix-example-q958` Tabelle, Oneshot und Fail-Open-Pfad mitbaut.
    # Laender und Ports bleiben per mkDefault ueberschreibbar (local.nix).
    hostIntegration.nftables = lib.mkDefault "managed";
    security.geoip = {
      enable = lib.mkDefault true;
      countries = lib.mkDefault [
        "DE"
        "AT"
        "LT"
      ];
      excludeHostingAsns = lib.mkDefault true;
      ports = lib.mkDefault [ 443 ];
    };
  };

  # Host-Identitaet — Platzhalter, in local.nix ersetzen.
  networking.hostName = lib.mkDefault "q958";
}
