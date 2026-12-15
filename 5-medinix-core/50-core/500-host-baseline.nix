# ---
# id: "500-host-baseline"
# title: "Host Hygiene & Systemd Journald Baseline"
# domain: 50
# folder: 50-core
# status: active
# complexity: 1
# last_reviewed: 2026-10-12
# links:
#   adr: ADR-0003
# anchors: ["least-privilege", "defense-in-depth", "declarative", "site-reliability-engineering"]
# ---
{
  config,
  lib,
  pkgs,
  ...
}@args:

let
  cfg = config.medinix;
  self = args.self or null;
  # Legacy-Übergang bis Schritt 7
  baselineActive = cfg.baseline.enable || cfg.enable;
  hotplugActive = cfg.network.hotplug.enable;
  isLoopbackDns = s: s == "127.0.0.1" || s == "::1";
  hasSni = s: lib.hasInfix "#" s && builtins.match ".*#.+" s != null;
in
{
  options.medinix.hostHygiene = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert mediNix Host-Hygiene, Journald-Limits und Anti-Pattern-Wächter.";
    };
  };

  options.medinix.baseline.enable = lib.mkEnableOption "mediNix Host-Baseline (Boot-Hygiene, GC, wait-online, resolved-Aus, Host-Hygiene-Assertions)";

  options.medinix.network.hotplug.enable =
    lib.mkEnableOption "Generisches systemd-networkd Hotplug (Type=ether Kind=!* Metrik 100, Type=wlan Metrik 600)";

  config = lib.mkMerge [
    (lib.mkIf (baselineActive || cfg.enable) {
      assertions = [
        {
          assertion =
            !((config.system.autoUpgrade.enable or false) && (config.system.autoUpgrade.allowReboot or false));
          message = "[mediNix/hostHygiene] 'system.autoUpgrade.allowReboot = true' ist verboten! Unkontrollierte Reboots gefährden laufende Datenbank- und Transcode-Jobs.";
        }
        # sshd muss dauerhaft laufen (A-90, geerntet aus v5 ADR-012): Socket-
        # Aktivierung startet pro Verbindung eine Instanz. Der Host ist dann
        # ohne offenen SSH-Port unsichtbar UND ohne Lauscher - ein Netzwerk-
        # oder firewalld-Fehler ist nicht mehr am offenen Port erkennbar, und
        # jede Verbindung zahlt den Kaltstart. Ein Headless-Server braucht den
        # laufenden Daemon als Messpunkt, nicht als Sparmassnahme.
        {
          assertion =
            !((config.services.openssh.enable or false) && (config.services.openssh.startWhenNeeded or false));
          message = ''
            [mediNix/hostHygiene] 'services.openssh.startWhenNeeded = true' ist verboten!
            sshd muss dauerhaft laufen (ADR-012 im Legacy-Repo, Anti-Pattern A-90).
            Ein socket-aktivierter sshd hat keinen offenen Port, an dem man einen
            Netzwerk-/Firewall-Fehler erkennt, und startet pro Verbindung neu.
            Fix: services.openssh.startWhenNeeded = false (Default) — oder den Host
            bewusst ohne SSH betreiben, dann aber services.openssh.enable = false.
          '';
        }
        # Aussperrschutz 1/2 (A-101-Klasse, portabel): sshd an, aber niemand
        # kann sich anmelden. Ein Host mit offenem Port und ohne Key ist
        # entweder unerreichbar oder — schlimmer — offen fuer Passwoerter.
        # Geprueft wird nur die Existenz EINES Weges, nicht wer oder welcher
        # Key: Ports, User und Keys sind Host-Wissen.
        {
          assertion =
            let
              prl = config.services.openssh.settings.PermitRootLogin or "no";
              # PermitRootLogin kann bool sein ("no" vs. false) — beides ist
              # "kein Root-Login".
              rootAllowed = prl != "no" && prl != false;
              loginCapable =
                u:
                ((u.isNormalUser or false) || ((u.uid or null) == 0 && rootAllowed))
                && (
                  let
                    sh = u.shell or null;
                  in
                  sh == null || !(lib.hasSuffix "/nologin" (toString sh) || lib.hasSuffix "/false" (toString sh))
                );
              hasKeys =
                u:
                (u.openssh.authorizedKeys.keys or [ ]) != [ ] || (u.openssh.authorizedKeys.keyFiles or [ ]) != [ ];
            in
            !(config.services.openssh.enable or false)
            || lib.any (u: loginCapable u && hasKeys u) (builtins.attrValues config.users.users);
          message = ''
            [mediNix/hostHygiene] sshd ist aktiv, aber KEIN login-faehiger User hat
            autorisierte Keys (weder openssh.authorizedKeys.keys noch keyFiles).
            Das ist ein Aussperrrisiko: der Host ist per SSH nicht erreichbar —
            oder (bei Passwort-Login) ungeschuetzt. Fix: medinix.security.loginKeys
            setzen oder einen Host-User mit keyFiles (authorized_keys.d) versorgen.
          '';
        }
        # Aussperrschutz 2/2: der Port, auf dem sshd lauscht, muss in der
        # Firewall offen sein — sonst lauscht er nur fuer localhost. Gilt nur,
        # wenn die Host-Firewall ueberhaupt aktiv ist und nicht bereits eine
        # eigene Zonen-Firewall (medinix.security.zones) die Freigabe macht.
        {
          assertion =
            let
              firewallClaims =
                (config.networking.firewall.enable or false) && !(config.medinix.security.zones.enable or false);
              ports = config.services.openssh.ports or [ ];
              missing = builtins.filter (
                p: !(builtins.elem p (config.networking.firewall.allowedTCPPorts or [ ]))
              ) ports;
            in
            !(config.services.openssh.enable or false) || !firewallClaims || (ports != [ ] && missing == [ ]);
          message = ''
            [mediNix/hostHygiene] SSH-Ports sind nicht (alle) in der Firewall
            freigegeben. services.openssh.ports lauscht, networking.firewall
            verwirft. Fix: jeden SSH-Port in networking.firewall.allowedTCPPorts
            eintragen (oder bewusst networking.firewall.enable = false bzw. die
            Zonen-Firewall nutzen).
          '';
        }
        # Bewusst KEINE Pruefung auf `services.logrotate.enable`: nixpkgs setzt in
        # nixos/modules/system/boot/systemd.nix selbst Eintraege fuer
        # /var/log/wtmp und /var/log/btmp. Dadurch ist der Default von `enable`
        # bereits true, ohne dass der Host etwas tut. Die alte Fassung schlug
        # deshalb je nach nixpkgs-Stand zufaellig fehl (Host e554fab: true,
        # mediNix-CI 3ec6363: false) - Versions-Skew, kein Architekturverstoss.
        # Geprueft wird jetzt das eigentliche Ziel: der Host bringt keine EIGENEN
        # logrotate-Settings mit, sondern ueberlaesst das journald.
        {
          assertion =
            let
              upstreamDefaults = [
                "/var/log/wtmp"
                "/var/log/btmp"
              ];
              ownSettings = builtins.filter (name: !(builtins.elem name upstreamDefaults)) (
                builtins.attrNames (config.services.logrotate.settings or { })
              );
            in
            ownSettings == [ ];
          message = "[mediNix/hostHygiene] Eigene logrotate-Settings erkannt! mediNix nutzt natives systemd-journald mit SystemMaxUse - Host-Logrotation ist unnoetig.";
        }
      ];
    })

    (lib.mkIf (cfg.enable && cfg.hostHygiene.enable) {
      services.logrotate.enable = lib.mkDefault false;
      # Vorher `RateLimitIntervalSec=0` + `RateLimitBurst=0` = UNBEGRENZT.
      # Folge: ein Log-Sturm (Dienst in Fehlerschleife, SSH-Bruteforce,
      # fehlerhafter Container) schreibt bis SystemMaxUse (500M) voll und
      # verdraengt dabei genau die Ereignisse, die man danach auswertet.
      # SystemKeepFree=2G verhindert nur, dass die Platte ganz vollaeuft -
      # nicht, dass die Vorfallspur verschwindet.
      #
      # Best Practice: die systemd-Vorgabe. `RateLimitBurst=10000` pro 30 s ist
      # der Default aus journald.conf(5) - eine Abweichung braucht Messwerte
      # (Sptzenrate je 30-s-Fenster aus `journalctl -o json`), nicht Geschmack.
      #
      # Zwei Eigenschaften, die man kennen muss (journald.conf(5)):
      #   1. Die Grenze gilt PRO DIENST, nicht systemweit. 50 Dienste in
      #      Fehlerschleife erzeugen weiterhin 50x den Burst.
      #   2. Das effektive Limit wird mit einem Faktor aus dem freien
      #      Plattenplatz multipliziert.
      #
      # Verworfene Alternative: 0/0 behalten und nur ueber SystemMaxUse
      # begrenzen. Dann ist die Aufbewahrungsdauer eine Funktion der
      # Angriffsintensitaet - der Angreifer bestimmt, wie weit zurueck die
      # Spur reicht.
      environment.etc."systemd/journald.conf.d/10-mediNix.conf".text = ''
        [Journal]
        Storage=persistent
        SystemMaxUse=500M
        SystemMaxFileSize=50M
        SystemKeepFree=2G
        MaxRetentionSec=2week
        RateLimitIntervalSec=30s
        RateLimitBurst=10000
      '';
    })

    (lib.mkIf baselineActive (
      let
        blockyActive = cfg.enable && (config.services.blocky.enable or false);
        dotUpstreams = [
          "9.9.9.9#dns.quad9.net"
          "149.112.112.112#dns.quad9.net"
          "1.1.1.1#cloudflare-dns.com"
          "1.0.0.1#cloudflare-dns.com"
        ];
        resolve = config.services.resolved.settings.Resolve or { };
        resolvedDns = resolve.DNS or [ ];
        fallbackDns = resolve.FallbackDNS or [ ];
        fallbackEmpty =
          fallbackDns == [ ] || (lib.isList fallbackDns && lib.all (s: toString s == "") fallbackDns);
        nameservers = config.networking.nameservers or [ ];
        blockyUpstreams = config.services.blocky.settings.upstreams.groups.default or [ ];
        blockyOk =
          blockyUpstreams != [ ] && lib.all (u: lib.hasPrefix "tcp-tls:" (toString u)) blockyUpstreams;
        networks = lib.attrValues (config.systemd.network.networks or { });
        badUseDns = lib.any (
          n:
          (n.dhcpV4Config.UseDNS or false) == true
          || (n.dhcpV6Config.UseDNS or false) == true
          || (n.ipv6AcceptRAConfig.UseDNS or false) == true
        ) networks;
        resolvedOk =
          (config.services.resolved.enable or false)
          && (resolve.DNSOverTLS or null) == "yes"
          && fallbackEmpty
          && resolvedDns != [ ]
          && lib.all (s: hasSni (toString s)) resolvedDns
          && lib.all (s: isLoopbackDns (toString s) || hasSni (toString s)) nameservers;
        blockyModeOk =
          !(config.services.resolved.enable or false)
          && lib.all (s: isLoopbackDns (toString s)) nameservers
          && blockyOk;
      in
      {
        assertions = [
          {
            assertion = if blockyActive then blockyModeOk else resolvedOk;
            message = "[mediNix/dns] Veraltet & unsicher — nur DNS-over-TLS (DoT) erlaubt. Erwartet: striktes DoT (DNSOverTLS=yes), leerer Fallback, SNI-gepinnte Upstreams und keine LAN-DHCP-DNS — ODER aktives Blocky mit ausschließlich tcp-tls:-Upstreams und Loopback-Nameserver.";
          }
          {
            assertion = !badUseDns;
            message = "[mediNix/dns] Veraltet & unsicher — nur DNS-over-TLS (DoT) erlaubt. systemd-networkd darf kein DHCP-DNS übernehmen (UseDNS darf nicht aktiv sein).";
          }
        ];

        # Kein Boot-Block durch fehlendes Netz: networkd-wait-online aus.
        systemd.network.wait-online.enable = lib.mkForce false;
        boot.initrd.systemd.network.wait-online.enable = lib.mkForce false;

        services.resolved = lib.mkMerge [
          (lib.mkIf (!blockyActive) {
            enable = lib.mkOverride 900 true;
            settings.Resolve = {
              DNSOverTLS = "yes";
              DNS = dotUpstreams;
              FallbackDNS = [ ];
            };
          })
          (lib.mkIf blockyActive {
            enable = lib.mkOverride 900 false;
          })
        ];
        networking.nameservers = lib.mkDefault (if blockyActive then [ "127.0.0.1" ] else dotUpstreams);

        # Port-53-Egress-Sperre: Klartext-DNS verlaesst den Host nie.
        networking.nftables.tables.medinix-dns-egress = {
          family = "inet";
          content = ''
            chain output {
              type filter hook output priority 0; policy accept;
              oifname != "lo" meta l4proto { tcp, udp } th dport 53 reject
            }
          '';
        };
        # NTS-only Baseline: systemd-timesyncd ist unauthentifiziert und unsicher;
        # chrony mit NTS (RFC 8915) ist Pflicht fuer alle Rollen != none.
        services.timesyncd.enable = lib.mkDefault false;
        services.chrony = {
          enable = lib.mkDefault true;
          enableNTS = lib.mkDefault true;
          servers = lib.mkDefault [
            "ptbtime1.ptb.de"
            "ptbtime2.ptb.de"
            "ptbtime3.ptb.de"
            "nts.netnod.se"
            "time.cloudflare.com"
          ];
          extraConfig = lib.mkAfter ''
            authselectmode require
            ntsdumpdir /var/lib/chrony
            makestep 1.0 3
          '';
        };
        # Natives nftables statt Legacy-iptables fuer alle Rollen.
        networking.nftables.enable = lib.mkDefault true;

        # Boot-/Generationen-Hygiene und Energie-Defaults fuer alle Hosts.
        boot.loader.systemd-boot.configurationLimit = lib.mkDefault 8;
        nix.gc.automatic = lib.mkDefault true;
        nix.gc.dates = lib.mkDefault "weekly";
        nix.gc.options = lib.mkDefault "--delete-older-than 14d";
        nix.settings.auto-optimise-store = lib.mkDefault false;
        nix.settings.connect-timeout = lib.mkDefault 5;
        nix.optimise.automatic = lib.mkDefault true;
        nix.optimise.dates = lib.mkDefault "weekly";
        powerManagement.cpuFreqGovernor = lib.mkDefault "schedutil";
      }
    ))

    (lib.mkIf hotplugActive {
      # Netzwerk-Hotplug fuer ALLE Hosts: systemd-networkd mit Wildcards.
      systemd.network.enable = lib.mkDefault true;
      networking.networkmanager.enable = lib.mkDefault false;
      networking.useDHCP = lib.mkDefault false;

      systemd.network.networks = {
        "10-lan-hotplug" = {
          matchConfig = {
            Type = "ether";
            Kind = "!*";
          };
          networkConfig =
            if cfg.host.networkMode == "static" then
              (
                {
                  Address = [ "${cfg.host.lanIp}/${toString cfg.host.lanPrefixLength}" ];
                  IPv6AcceptRA = false;
                  ConfigureWithoutCarrier = false;
                  IgnoreCarrierLoss = "3s";
                }
                // lib.optionalAttrs (cfg.host.lanGateway != null) {
                  Gateway = cfg.host.lanGateway;
                }
                // lib.optionalAttrs (cfg.host.lanNameservers != [ ]) {
                  DNS = cfg.host.lanNameservers;
                }
                // {
                  DNSDefaultRoute = false;
                }
              )
            else
              (
                {
                  DHCP = "yes";
                  IPv6AcceptRA = true;
                  ConfigureWithoutCarrier = false;
                  IgnoreCarrierLoss = "3s";
                }
                // {
                  DNSDefaultRoute = false;
                }
              );
          dhcpV4Config = lib.mkIf (cfg.host.networkMode == "dhcp") (
            {
              RouteMetric = 100;
              SendRelease = false;
              UseNTP = false;
              UseDNS = false;
              UseDomains = false;
            }
            // lib.optionalAttrs (cfg.host.allowedDhcpServers != [ ]) {
              AllowList = cfg.host.allowedDhcpServers;
            }
          );
          dhcpV6Config = {
            UseNTP = false;
            UseDNS = false;
            UseDomains = false;
          };
          ipv6AcceptRAConfig = {
            UseDNS = false;
            UseDomains = false;
          };
          linkConfig = {
            ActivationPolicy = "up";
            RequiredForOnline = "no";
          };
        };
        "20-wlan-hotplug" = {
          matchConfig = {
            Type = "wlan";
          };
          networkConfig = {
            DHCP = "yes";
            IPv6AcceptRA = true;
            DNSDefaultRoute = false;
          };
          ipv6AcceptRAConfig = {
            UseDNS = false;
            UseDomains = false;
          };
          dhcpV4Config = {
            RouteMetric = 600;
            UseNTP = false;
            UseDNS = false;
            UseDomains = false;
          }
          // lib.optionalAttrs (cfg.host.allowedDhcpServers != [ ]) {
            AllowList = cfg.host.allowedDhcpServers;
          };
          dhcpV6Config = {
            UseNTP = false;
            UseDNS = false;
            UseDomains = false;
          };
          linkConfig.RequiredForOnline = "no";
        };
      };

      # USB-WLAN-Stick optional portunabhaengig auf den Host-Link-Namen pinnen.
      systemd.network.links."10-usb-wifi" =
        lib.mkIf (cfg.host.wifiMacAddress != null && cfg.host.wifiLinkName != null)
          {
            matchConfig.MACAddress = lib.toLower cfg.host.wifiMacAddress;
            linkConfig.Name = cfg.host.wifiLinkName;
          };
      # PCI-Ethernet-Runtime-PM sperren, damit Hotplug-Wakeups stabil bleiben.
      services.udev.extraRules = lib.mkAfter ''
        ACTION=="add", SUBSYSTEM=="pci", ATTR{class}=="0x020000", TEST=="power/control", ATTR{power/control}="on"
      '';

      # Natives NixOS-Wireless-Hotplug: keine festen interfaces, Auto-Detect an.
      networking.wireless.autoDetectInterfaces = lib.mkDefault true;
    })

    (lib.mkIf cfg.enable {
      # ── systemd-oomd: die Bruecke von Direktive zu Wirkung ───────────────
      # 50-core/503-policies.nix setzt pro Dienst
      #   ManagedOOMMemoryPressure = "kill"
      #   ManagedOOMMemoryPressureLimit = "80%"
      # Diese Direktiven werden ausschliesslich vom Userspace-Daemon
      # systemd-oomd ausgewertet. Ohne ihn sind sie Dekoration: der Kernel-
      # OOM-Killer greift weiterhin, aber ohne PSI-Fruehwarnung, ohne
      # Slice-Bewusstsein und ohne die 80%-Schwelle. Root- und System-Slice
      # sind Pflicht, sonst gilt die Policy nur fuer User-Sessions.
      systemd.oomd = {
        enable = true;
        enableRootSlice = true;
        enableSystemSlice = true;
        enableUserSlices = true;
      };

      system.nixos.label = lib.mkIf (
        self != null
      ) "${config.system.nixos.version}-${self.shortRev or "dirty"}";
      system.configurationRevision = lib.mkIf (self != null) (self.rev or null);
    })

    # Vollstaendige Verbots-Ratsche (Altlast/Policy): strickt hinter baselineActive
    # und role != "none", damit mediNix-zero-side-effects unberuehrt bleibt.
    (lib.mkIf (baselineActive && cfg.role != "none") {
      assertions = [
        {
          assertion = !(config.virtualisation.docker.enable or false);
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): Docker ist als Container-Engine verboten; mediNix nutzt native systemd-Services (Zero-Container).";
        }
        {
          assertion = !(config.virtualisation.podman.enable or false);
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): Podman ist als Container-Engine verboten; mediNix nutzt native systemd-Services (Zero-Container).";
        }
        {
          assertion = (config.virtualisation.oci-containers.containers or { }) == { };
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): OCI-Container (virtualisation.oci-containers.containers) sind verboten; mediNix nutzt native systemd-Services.";
        }
        {
          assertion = !(config.services.tailscale.enable or false);
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): Tailscale ist als VPN-/Netz-Overlay verboten; native WireGuard + UID-nftables.";
        }
        {
          assertion = !(config.services.hd-idle.enable or false);
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): hd-idle ist als externer Spindown-Daemon verboten; native Disk-Power-Policy nutzen.";
        }
        {
          assertion =
            let
              bfs = config.boot.supportedFilesystems or [ ];
              zfsActive =
                (lib.isAttrs bfs && (bfs.zfs or false) == true) || (lib.isList bfs && builtins.elem "zfs" bfs);
            in
            !zfsActive && !(config.services.zfs.autoScrub.enable or false);
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): ZFS (boot.supportedFilesystems oder services.zfs.autoScrub) ist in Core-Rollen verboten.";
        }
        {
          assertion =
            !(config.services.openssh.enable or false)
            || lib.elem (config.services.openssh.settings.PermitRootLogin or "no") [
              "no"
              "prohibit-password"
            ];
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): SSH-Root-Login mit Passwort/ohne Keys ist verboten; PermitRootLogin darf nur \"no\" oder \"prohibit-password\" (Key-only) sein.";
        }
        {
          assertion =
            !(config.services.openssh.enable or false)
            || (config.services.openssh.settings.PasswordAuthentication or false) == false;
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): SSH-Passwort-Authentifizierung ist verboten (nur Keys).";
        }
        {
          assertion =
            !(config.services.openssh.enable or false)
            || (config.services.openssh.settings.KbdInteractiveAuthentication or false) == false;
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): SSH-KbdInteractiveAuthentication ist verboten (nur Keys).";
        }
      ];
    })
  ];
}
