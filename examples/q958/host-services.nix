# ---
# id: "q958-example-host-services"
# title: "Q958 Host-Dienste: Zeit (NTS), GC, mDNS, fstrim, journald"
# domain: 50
# folder: "examples/q958"
# status: example
# complexity: 2
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "site-reliability-engineering"]
# ---
# examples/q958/host-services.nix — die vier Host-Dienste, die keine
# mediNix-Option haben (per SSH am 2026-12-10 gemessen):
#
#   /etc/nixos/10-network/chrony-nts.nix  -> chrony + NTS, timesyncd aus
#   /etc/nixos/00-core/nix.nix            -> auto-optimise + weekly GC/14d
#   /etc/nixos/10-network/network.nix     -> Avahi (nur Discovery)
#   /etc/nixos/30-storage/fstrim.nix      -> woechentliches TRIM
#   /etc/nixos/40-observability/journald.nix -> SystemMaxUse = 1G
#
# Sie gehoeren NICHT ins portable Flake: mediNix kennt nur journald-Limits
# (5-medinix-core/50-core/500-host-baseline.nix, 500 M) und verbietet mDNS als Web-Endpunkt
# (A-11). Avahi fuer reine Geraete-Discovery ist die dort genannte Ausnahme.
_: {
  # ── Host-Grundlagen: Sprache, Tastatur, Zeitzone, IPv6 ─────────────────
  # Gemessen (/etc/nixos/00-core/locale.nix). Der portable Flake setzt keine
  # Locale: LANG ist eine Eigenschaft des Menschen vor dem Geraet.
  i18n.defaultLocale = "de_DE.UTF-8";
  console.keyMap = "de-latin1-nodeadkeys";
  time.timeZone = "Europe/Berlin";

  # ── Zeit: chrony mit Network Time Security ──────────────────────────────
  # NTS authentifiziert den Zeitserver kryptografisch (kein blindes NTP).
  # timesyncd muss aus, sonst streiten zwei Zeitdienste.
  services.timesyncd.enable = false;
  services.chrony = {
    enable = true;
    servers = [
      "time.cloudflare.com"
      "ntp.zeitgitter.net"
      "ptbtime1.ptb.de"
    ];
    extraConfig = ''
      server time.cloudflare.com iburst nts
      server ntp.zeitgitter.net iburst nts
    '';
  };

  # ── Nix: Store optimieren + automatisches Aufraeumen ────────────────────
  # Ohne nix.gc waechst der Store unbegrenzt; 14 Tage ist der gemessene Wert.
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  # Ohne diese zwei Features ist `nix` auf dem Host blind: kein `nix build`,
  # kein Flake-Update. Gemessen: /etc/nix/nix.conf = "nix-command flakes".
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # ── mDNS: Discovery im LAN (NICHT als Web-Endpunkt) ─────────────────────
  # Consumer-Geraete (Drucker, Cast) finden den Host nur so. Kein Caddy-
  # vHost, keine .local-Webadresse — das bleibt A-11.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
      publish-workstation = true;
    };
  };

  # ── DNS: Host besitzt Blocky (mode = "external") ────────────────────────
  # Gemessen (/etc/nixos/10-network/blocky.nix): Blocky lauscht NUR auf
  # 127.0.0.1:53, mit Threat-Blocklisten und Quad9/Cloudflare-Upstreams.
  # `mode = "external"` sagt mediNix: nicht anfassen, nur customDNS mergen.
  # Ohne diesen Block wuerde 515 einen eigenen Listener auf 0.0.0.0:53 bauen
  # und die Blocklisten stillschweigend verlieren.
  medinix.blocky.mode = "external";
  services.resolved.enable = false;
  services.blocky = {
    enable = true;
    settings = {
      ports.dns = "127.0.0.1:53";
      upstreams.groups.default = [
        "https://dns.quad9.net/dns-query"
        "https://cloudflare-dns.com/dns-query"
      ];
      bootstrapDns = {
        upstream = "https://dns.quad9.net/dns-query";
        ips = [
          "9.9.9.9"
          "149.112.112.112"
        ];
      };
      blocking = {
        blackLists.threats = [
          "https://urlhaus.abuse.ch/downloads/hostfile/"
          "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/hosts/tif.light.txt"
        ];
        clientGroupsBlock.default = [ "threats" ];
        blockType = "zeroIp";
      };
      caching = {
        minTime = "5m";
        maxTime = "30m";
        prefetching = true;
      };
    };
  };

  # Blocky bindet Port 53 (< 1024) als DynamicUser: ohne CAP_NET_BIND_SERVICE
  # scheitert der Start. Die uebrigen Zeilen sind die gehaertete Fassung des
  # Hosts (10-network/blocky.nix) — bewusst hier, nicht in mediNix.
  systemd.services.blocky.serviceConfig = {
    AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
    CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
    NoNewPrivileges = true;
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
    ProtectClock = true;
    ProtectKernelTunables = true;
    ProtectControlGroups = true;
    RestrictNamespaces = true;
    LockPersonality = true;
    KeyringMode = "private";
    RemoveIPC = true;
    MemoryDenyWriteExecute = true;
  };

  # ── SSD: woechentliches TRIM ────────────────────────────────────────────
  services.fstrim.enable = true;

  # ── journald: 1G statt der 500M aus 500-host-baseline ───────────────────
  # Drop-in mit hoeherem Sortierschluessel (20- > 10-), damit es das
  # mediNix-Drop-in ueberschreibt, ohne dessen Datei anzufassen.
  # Werte gemessen an /etc/systemd/journald.conf (Ist-Zustand des Hosts).
  # Der Drop-in sortiert nach 10-mediNix.conf und gewinnt damit ohne mkForce.
  environment.etc."systemd/journald.conf.d/20-q958.conf".text = ''
    [Journal]
    Audit=keep
    SystemMaxUse=1G
    SystemMaxFileSize=128M
    RuntimeMaxUse=128M
    SystemKeepFree=2G
    MaxRetentionSec=1month
  '';
}
