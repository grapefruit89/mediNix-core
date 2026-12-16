# ---
# id: "host-baseline"
# num: 500
# title: "Host Hygiene & Systemd Journald Baseline"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "site-reliability-engineering"]
# upstream: "intern"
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

  options.medinix.network.wlanRecovery = {
    enable = lib.mkEnableOption "Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime-Verzeichnis, 3-Stufen-Hotplug-Reset, S3-Resume)";
    interface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        WLAN-Link-Interface fuer Recovery-Regeln und Resume-Hook.
        null = konfiguriertes `medinix.host.wifiLinkName`, sonst alle wl*-Interfaces.
      '';
    };
    usbReset = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert Stufe 3 der Recovery (USB unbind/bind mit udevadm settle).";
    };
  };

  options.medinix.network.lanDiscovery = {
    enable = lib.mkEnableOption "Natives systemd-resolved mDNS (.local) & DNS-SD ohne Avahi";
    announceService = lib.mkEnableOption "Host per /etc/systemd/dnssd/medinix-server.dnssd im LAN ankuendigen";
    serviceType = lib.mkOption {
      type = lib.types.str;
      default = "_medinix._tcp";
      description = "DNS-SD-Servicetyp fuer die LAN-Ankuendigung.";
    };
    servicePort = lib.mkOption {
      type = lib.types.port;
      default = 5510;
      description = "TCP-Port fuer die LAN-Ankuendigung.";
    };
  };

  # Optionaler Ausbaupfad: Standard bleibt KISS `.local` via `lanDiscovery` + 508-cluster-contract.nix (ohne aktives WireGuard).
  # Trust-Bootstrap bei Aktivierung per `hostctl enroll` oder 256-Bit-Join-Key auf `MEDINIX_CFG` (nicht USB-Seriennummern).
  options.medinix.network.lanMesh = {
    enable = lib.mkEnableOption "Optionale, anonyme Peer-to-Peer WireGuard-LAN-Verbindung (Zero-Custom-Code)";
    interface = lib.mkOption {
      type = lib.types.str;
      default = "wg-lan";
      description = "Name des WireGuard-Interfaces.";
    };
    address = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Lokale Interface-Adresse inkl. Prefixlaenge (z. B. 10.0.0.1/24).";
    };
    listenPort = lib.mkOption {
      type = lib.types.port;
      default = 51820;
      description = "UDP-Listen-Port des WireGuard-Interfaces.";
    };
    privateKeyFile = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Pfad zur Datei mit dem privaten WireGuard-Schluessel.";
    };
    peers = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            publicKey = lib.mkOption {
              type = lib.types.str;
            };
            presharedKeyFile = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Pfad zu einer PSK-Datei (256-Bit, z. B. TPM-entsiegelt/systemd-creds); Pflicht fuer HNDL-Schutz.";
            };
            allowedIPs = lib.mkOption {
              type = lib.types.listOf lib.types.str;
            };
            endpoint = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
            };
            persistentKeepalive = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              default = 25;
            };
          };
        }
      );
      default = [ ];
      description = "Liste der WireGuard-Peers.";
    };
  };

  options.medinix.baseline.diagnoseTools.enable =
    lib.mkEnableOption "Diagnose-Werkzeuge (usbutils, iw, ethtool, pciutils) installieren";

  options.medinix.observability.journalUpload = {
    enable = lib.mkEnableOption "Natives systemd-journal-upload Richtung lokalem VictoriaLogs (/insert/journald, HTTP/1.1)";
    url = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Ziel-URL fuer systemd-journal-upload (z. B. http://127.0.0.1:9428/insert/journald).";
    };
  };

  options.medinix.observability.nodeExporter = {
    enable = lib.mkEnableOption "Prometheus node_exporter fuer Host-Metriken";
    port = lib.mkOption {
      type = lib.types.port;
      default = 9100;
      description = "TCP-Port fuer node_exporter.";
    };
    allowedCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Erlaubte Quell-CIDRs fuer LAN-Scrapes (leer = nur 127.0.0.1).";
    };
  };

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
        {
          assertion =
            let
              resolvedMdns = lib.attrByPath [ "Resolve" "MulticastDNS" ] "no" config.services.resolved.settings;
              resolvedActive = resolvedMdns == true || toString resolvedMdns == "yes";
              networkMdns = lib.any (
                net:
                let
                  v = net.networkConfig.MulticastDNS or false;
                in
                v == true || toString v == "yes"
              ) (builtins.attrValues config.systemd.network.networks);
              installer = config.medinix.installer.enable or false;
            in
            !(resolvedActive || networkMdns) || cfg.network.lanDiscovery.enable || installer;
          message = ''
            [mediNix/network] MulticastDNS ist aktiv, obwohl weder medinix.network.lanDiscovery.enable
            noch der Installer-Modus aktiv ist. mDNS nur ueber lanDiscovery/Installer erlauben.
          '';
        }
      ];
    })

    (lib.mkIf (baselineActive && cfg.hostHygiene.enable) {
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
        resolvedMdnsOnly =
          (config.services.resolved.enable or false)
          && (resolve.DNSStubListener or null) == "no"
          && (resolve.MulticastDNS or null) == "yes"
          && resolvedDns == [ "127.0.0.1" ];
        blockyModeOk =
          (!(config.services.resolved.enable or false) || resolvedMdnsOnly)
          && lib.all (s: isLoopbackDns (toString s)) nameservers
          && blockyOk;
      in
      {
        security.sudo.wheelNeedsPassword = lib.mkDefault false;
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

        services.avahi.enable = lib.mkDefault false;

        # Kein Boot-Block durch fehlendes Netz: networkd-wait-online aus.
        systemd.network.wait-online.enable = lib.mkForce false;
        boot.initrd.systemd.network.wait-online.enable = lib.mkForce false;

        services.resolved = lib.mkMerge [
          (lib.mkIf (!blockyActive) {
            enable = lib.mkOverride 900 true;
            settings.Resolve = {
              DNSOverTLS = "yes";
              LLMNR = "false";
              DNS = dotUpstreams;
              FallbackDNS = [ ];
              MulticastDNS = lib.mkIf cfg.network.lanDiscovery.enable "yes";
            };
          })
          (lib.mkIf (blockyActive && !cfg.network.lanDiscovery.enable) {
            enable = lib.mkOverride 900 false;
          })
          (lib.mkIf (blockyActive && cfg.network.lanDiscovery.enable) {
            enable = lib.mkOverride 900 true;
            settings.Resolve = {
              DNSStubListener = "no";
              MulticastDNS = "yes";
              LLMNR = "false";
              DNS = [ "127.0.0.1" ];
              FallbackDNS = [ ];
            };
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
        systemd.services.chronyd.serviceConfig = {
          ProtectHome = true;
          PrivateTmp = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          ProtectKernelLogs = true;
          ProtectHostname = true;
          RestrictNamespaces = true;
          LockPersonality = true;
          MemoryDenyWriteExecute = true;
          RestrictSUIDSGID = true;
          RestrictRealtime = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
            "AF_NETLINK"
          ];
          SystemCallArchitectures = "native";
        };
        # Natives nftables statt Legacy-iptables fuer alle Rollen.
        networking.nftables.enable = lib.mkDefault true;
        services.nscd.enableNsncd = lib.mkDefault true;

        # Boot-/Generationen-Hygiene und Energie-Defaults fuer alle Hosts.
        boot.loader.systemd-boot.configurationLimit = lib.mkDefault 10;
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

    (lib.mkIf (baselineActive && cfg.network.lanDiscovery.enable) {
      systemd.network.networks."10-lan-hotplug".networkConfig.MulticastDNS = lib.mkIf hotplugActive true;
      systemd.network.networks."20-wlan-hotplug".networkConfig.MulticastDNS = lib.mkIf hotplugActive true;
      networking.firewall.allowedUDPPorts = [ 5353 ];
      medinix.security.zones.extraLanInputRules = [ "udp dport 5353 counter accept" ];
      environment.etc."systemd/dnssd/medinix-server.dnssd" =
        lib.mkIf cfg.network.lanDiscovery.announceService
          {
            text = "[Service]\nName=%H\nType=${cfg.network.lanDiscovery.serviceType}\nPort=${toString cfg.network.lanDiscovery.servicePort}\n";
          };
    })

    (lib.mkIf (baselineActive && cfg.network.lanMesh.enable) {
      assertions = [
        {
          assertion = cfg.network.lanMesh.address != "";
          message = "[mediNix/network] medinix.network.lanMesh.enable erfordert eine lokale Adresse (address, z. B. 10.99.0.1/24).";
        }
        {
          assertion = cfg.network.lanMesh.privateKeyFile != "";
          message = "[mediNix/network] medinix.network.lanMesh.enable erfordert privateKeyFile.";
        }
        {
          assertion = lib.all (p: p.presharedKeyFile != null) cfg.network.lanMesh.peers;
          message = "[mediNix/network] Jeder lanMesh-WireGuard-Peer braucht presharedKeyFile (HNDL-Schutz, PP-26-4956).";
        }
      ];
      networking.wireguard.interfaces.${cfg.network.lanMesh.interface} = {
        ips = [ cfg.network.lanMesh.address ];
        listenPort = cfg.network.lanMesh.listenPort;
        privateKeyFile = cfg.network.lanMesh.privateKeyFile;
        peers = map (
          p:
          {
            inherit (p) publicKey allowedIPs;
          }
          // lib.optionalAttrs (p.presharedKeyFile != null) { inherit (p) presharedKeyFile; }
          // lib.optionalAttrs (p.endpoint != null) { inherit (p) endpoint; }
          // lib.optionalAttrs (p.persistentKeepalive != null) { inherit (p) persistentKeepalive; }
        ) cfg.network.lanMesh.peers;
      };
      networking.firewall.allowedUDPPorts = [ cfg.network.lanMesh.listenPort ];
      medinix.security.zones.extraLanInputRules = [
        "udp dport ${toString cfg.network.lanMesh.listenPort} counter accept"
      ];
    })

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
          linkConfig = {
            ActivationPolicy = "up";
            RequiredForOnline = "no";
          };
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
            || (config.services.openssh.settings.PermitRootLogin or "no") == "no";
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): SSH-Root-Login ist strikt verboten; PermitRootLogin muss \"no\" sein (kein yes, kein prohibit-password).";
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
        {
          assertion =
            !(config.services.openssh.enable or false)
            || (config.services.openssh.settings.PermitEmptyPasswords or false) == false;
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): SSH-PermitEmptyPasswords ist verboten (Zero-Password-Policy, nur Keys).";
        }
        {
          assertion =
            !(config.security.sudo.enable or false)
            || (config.security.sudo.wheelNeedsPassword or false) != true;
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): Interaktive sudo-Passwortabfrage (wheelNeedsPassword) ist verboten (Zero-Password-Policy).";
        }
        {
          assertion =
            let
              badUsers = lib.filter (
                u:
                let
                  pass = u.password or null;
                  initial = u.initialPassword or null;
                  passFile = u.passwordFile or null;
                  hashedFile = u.hashedPasswordFile or null;
                  initialHashed = u.initialHashedPassword or null;
                  hashed = u.hashedPassword or null;
                in
                pass != null
                || initial != null
                || passFile != null
                || hashedFile != null
                || initialHashed != null
                || !(hashed == null || hashed == "!" || hashed == "*")
              ) (lib.attrValues (lib.removeAttrs config.users.users [ "root" ]));
            in
            badUsers == [ ];
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): Interaktive Passwoerter sind gesperrt (Zero-Password-Policy: nur SSH-Keys, API-Keys, systemd-creds, TPM2/USB-Keyfile; Ausnahme: lokaler root-Break-Glass-Hash).";
        }
        {
          assertion =
            let
              forbidden = "home." + "arpa";
              hits =
                d:
                d != null
                && d != ""
                && (
                  let
                    low = lib.toLower d;
                  in
                  low == forbidden || lib.hasSuffix ("." + forbidden) low
                );
            in
            !(hits (config.medinix.host.domain or null)) && !(hits (config.networking.domain or null));
          message = "[mediNix/policy] VERBOTEN (Altlast/Policy): .home.${"arpa"} (RFC 8375) ist gesperrt; interne Namen ausschliesslich unter '*.lan'.";
        }
      ];
    })

    # ── Generische Diagnose-Werkzeuge ───────────────────────────────────────
    (lib.mkIf cfg.baseline.diagnoseTools.enable {
      environment.systemPackages = with pkgs; [
        usbutils
        iw
        ethtool
        pciutils
      ];
    })

    # ── Natives systemd-journal-upload (alle Rollen inkl. player) ──────────
    (lib.mkIf (baselineActive && cfg.observability.journalUpload.enable) {
      assertions = [
        {
          assertion = cfg.observability.journalUpload.url != "";
          message = "[mediNix/observability] medinix.observability.journalUpload.enable erfordert eine Ziel-URL (z. B. http://127.0.0.1:9428/insert/journald).";
        }
      ];

      services.journald.upload = {
        enable = true;
        settings.Upload.URL = cfg.observability.journalUpload.url;
      };

      systemd.services.systemd-journal-upload.serviceConfig = {
        CapabilityBoundingSet = "";
        AmbientCapabilities = "";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        ProtectClock = true;
        ProtectKernelLogs = true;
        ProtectHostname = true;
        RestrictNamespaces = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        RestrictSUIDSGID = true;
        RestrictRealtime = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
          "~@resources"
        ];
        SystemCallArchitectures = "native";
        UMask = "0077";
      };
    })

    # ── Prometheus node_exporter (alle Rollen inkl. player, CIDR-gepinnt) ──
    (lib.mkIf (baselineActive && cfg.observability.nodeExporter.enable) (
      let
        ne = cfg.observability.nodeExporter;
        cidrSet = "{ ${lib.concatStringsSep ", " ne.allowedCidrs} }";
      in
      {
        services.prometheus.exporters.node = {
          enable = true;
          inherit (ne) port;
          listenAddress = if ne.allowedCidrs == [ ] then "127.0.0.1" else "0.0.0.0";
          openFirewall = false;
        };

        systemd.services.prometheus-node-exporter.serviceConfig = {
          CapabilityBoundingSet = lib.mkForce "";
          AmbientCapabilities = lib.mkDefault "";
          NoNewPrivileges = lib.mkDefault true;
          ProtectHome = lib.mkForce true;
          PrivateTmp = lib.mkDefault true;
          ProtectKernelModules = lib.mkForce true;
          ProtectControlGroups = lib.mkForce true;
          ProtectClock = lib.mkForce true;
          ProtectKernelLogs = lib.mkDefault true;
          ProtectHostname = lib.mkDefault true;
          RestrictNamespaces = lib.mkDefault true;
          LockPersonality = lib.mkDefault true;
          MemoryDenyWriteExecute = lib.mkDefault true;
          RestrictSUIDSGID = lib.mkDefault true;
          RestrictRealtime = lib.mkDefault true;
          RestrictAddressFamilies = lib.mkForce [
            "AF_INET"
            "AF_INET6"
            "AF_NETLINK"
          ];
          SystemCallFilter = lib.mkForce [
            "@system-service"
            "~@privileged"
          ];
          SystemCallErrorNumber = lib.mkDefault "EPERM";
          SystemCallArchitectures = lib.mkDefault "native";
          UMask = lib.mkForce "0077";
          IPAddressDeny = "any";
          IPAddressAllow = [ "localhost" ] ++ ne.allowedCidrs;
        };

        networking.firewall.extraInputRules = lib.mkIf (ne.allowedCidrs != [ ]) ''
          ip saddr ${cidrSet} tcp dport ${toString ne.port} accept
        '';

        medinix.security.zones.extraLanInputRules = lib.mkIf (ne.allowedCidrs != [ ]) [
          "ip saddr ${cidrSet} tcp dport ${toString ne.port} counter accept"
        ];
      }
    ))

    # ── Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime, Reset) ──
    (lib.mkIf cfg.network.wlanRecovery.enable (
      let
        recIface =
          if cfg.network.wlanRecovery.interface != null then
            cfg.network.wlanRecovery.interface
          else
            cfg.host.wifiLinkName;
        secretsFile =
          if (config.networking.wireless.secretsFile or null) != null then
            lib.escapeShellArg (toString config.networking.wireless.secretsFile)
          else
            "";
        toolPath = lib.makeBinPath [
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.util-linux
          pkgs.systemd
          pkgs.iw
          pkgs.iproute2
          pkgs.wpa_supplicant
        ];
        recoveryScript = pkgs.writeShellScript "medinix-wlan-recovery" ''
          #!/bin/sh
          set -u
          if [ -n "''${MEDINIX_EXTRA_PATH:-}" ]; then
            export PATH="''${MEDINIX_EXTRA_PATH}:${toolPath}:/run/current-system/sw/bin"
          else
            export PATH="${toolPath}:/run/current-system/sw/bin"
          fi
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          RUN_ROOT="''${MEDINIX_RUN_DIR:-/run}"
          STATE_DIR="$RUN_ROOT/wlan-recovery"
          LOCK_FILE="$STATE_DIR/lock"
          WPA_CTL_DIR="''${MEDINIX_WPA_CTL_DIR:-/run/wpa_supplicant}"
          SECRETS_FILE=${secretsFile}

          is_wireless() {
            [ -d "$SYSFS_ROOT/class/net/$1" ] || return 1
            [ -d "$SYSFS_ROOT/class/net/$1/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$1/phy80211" ]
          }

          wpa_status() {
            wpa_cli -p "$WPA_CTL_DIR" -i "$1" status 2>/dev/null || true
          }

          wpa_networks() {
            wpa_cli -p "$WPA_CTL_DIR" -i "$1" list_networks 2>/dev/null || true
          }

          set_diag() {
            iface=$1
            diag=$2
            diag_file="$STATE_DIR/$iface.diag"
            old=$(cat "$diag_file" 2>/dev/null || true)
            if [ "$old" = "$diag" ]; then
              return 0
            fi
            if [ -z "$diag" ]; then
              rm -f "$diag_file" 2>/dev/null || true
              return 0
            fi
            echo "$diag" > "$diag_file" 2>/dev/null || true
            case "$diag" in
              no-wlan-config)
                echo "[wlan-recovery] $iface no configured WLAN network; skipping USB reset escalation" >&2
                ;;
              secret-missing)
                echo "[wlan-recovery] $iface configured WLAN secret file missing or unreadable; skipping USB reset escalation" >&2
                ;;
              auth-failed)
                echo "[wlan-recovery] $iface WLAN authentication failed (check credentials); skipping USB reset escalation" >&2
                ;;
              supplicant-inactive)
                echo "[wlan-recovery] $iface WLAN configuration/supplicant unavailable; recovery waiting" >&2
                ;;
              ap-unreachable)
                echo "[wlan-recovery] $iface WLAN AP unreachable; normal recovery active" >&2
                ;;
              device-missing)
                echo "[wlan-recovery] $iface device disappeared from sysfs" >&2
                ;;
              *)
                echo "[wlan-recovery] $iface diagnosis=$diag" >&2
                ;;
            esac
          }

          diagnose_iface() {
            iface=$1
            status=$2
            if ! systemctl is-active --quiet wpa_supplicant.service 2>/dev/null; then
              DIAG="supplicant-inactive"
              return 0
            fi
            if ! echo "$status" | grep -q '^wpa_state='; then
              DIAG="supplicant-unresponsive"
              return 0
            fi
            networks=$(wpa_networks "$iface")
            if ! echo "$networks" | grep -Eq '^[0-9]+[[:space:]]'; then
              DIAG="no-wlan-config"
              return 0
            fi
            if [ -n "$SECRETS_FILE" ] && [ ! -r "$SECRETS_FILE" ]; then
              DIAG="secret-missing"
              return 0
            fi
            if journalctl -u wpa_supplicant --since "-90s" --no-pager 2>/dev/null | grep -Eq '4-Way Handshake failed|pre-shared key may be incorrect|CTRL-EVENT-AUTH-REJECT|CTRL-EVENT-ASSOC-REJECT'; then
              DIAG="auth-failed"
              return 0
            fi
            DIAG="ap-unreachable"
            return 0
          }

          is_escalation_suppressed() {
            case "$1" in
              no-wlan-config|secret-missing|auth-failed|supplicant-inactive) return 0 ;;
              *) return 1 ;;
            esac
          }

          state_paths() {
            STATE_LAST="$STATE_DIR/$1.last"
            STATE_COUNT="$STATE_DIR/$1.count"
          }

          clear_state() {
            state_paths "$1"
            rm -f "$STATE_LAST" "$STATE_COUNT" "$STATE_DIR/$1.diag" 2>/dev/null || true
          }

          is_established() {
            echo "$1" | grep -Eq '^wpa_state=(COMPLETED|ASSOCIATING|ASSOCIATED|AUTHENTICATING|4WAY_HANDSHAKE|GROUP_HANDSHAKE)$'
          }

          stage1() {
            iface=$1
            status=$2
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            echo "[wlan-recovery] $iface attempt-action=stage1"
            ip link set "$iface" up 2>/dev/null || true
            if ! echo "$status" | grep -q '^wpa_state='; then
              echo "[wlan-recovery] $iface no wpa state/control socket; restarting wpa_supplicant" >&2
              systemctl try-restart wpa_supplicant.service 2>/dev/null || true
              return 0
            fi
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" bssid_ignore clear 2>/dev/null || true
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" reassociate 2>/dev/null || true
          }

          stage2() {
            iface=$1
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            echo "[wlan-recovery] $iface attempt-action=stage2"
            ip link set "$iface" down 2>/dev/null || true
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            ip link set "$iface" up 2>/dev/null || true
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" bssid_ignore clear 2>/dev/null || true
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" reassociate 2>/dev/null || true
          }

          stage3_usb_reset() {
            iface=$1
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            dev=$(readlink -f "$SYSFS_ROOT/class/net/$iface/device" 2>/dev/null || true)
            if [ -z "$dev" ] || [ ! -d "$dev" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: no sysfs device" >&2
              return 0
            fi
            subsys=$(readlink -f "$dev/subsystem" 2>/dev/null || true)
            case "$subsys" in
              */bus/usb) ;;
              *)
                echo "[wlan-recovery] $iface stage3 skipped: not USB-bound" >&2
                return 0
                ;;
            esac
            usbif=$(basename "$dev")
            case "$usbif" in
              *:*) ;;
              *)
                echo "[wlan-recovery] $iface stage3 skipped: no USB interface id" >&2
                return 0
                ;;
            esac
            usbdev_dir=$(dirname "$dev")
            if [ ! -e "$dev/driver" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: no driver binding" >&2
              return 0
            fi
            drv_dir=$(readlink -f "$dev/driver" 2>/dev/null || true)
            if [ -z "$drv_dir" ] || [ ! -d "$drv_dir" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: driver path unresolved" >&2
              return 0
            fi
            if [ ! -w "$drv_dir/unbind" ] || [ ! -w "$drv_dir/bind" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: unbind/bind not writable" >&2
              return 0
            fi
            # Bindungs-Race vor dem Reset erneut pruefen.
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            cur_dev=$(readlink -f "$SYSFS_ROOT/class/net/$iface/device" 2>/dev/null || true)
            [ "$cur_dev" = "$dev" ] || return 0
            if [ ! -e "$drv_dir/$usbif" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: interface $usbif not bound" >&2
              return 0
            fi
            echo "[wlan-recovery] $iface attempt-action=stage3 driver=$(basename "$drv_dir") interface=$usbif"
            if ! printf '%s' "$usbif" > "$drv_dir/unbind" 2>/dev/null; then
              echo "[wlan-recovery] $iface stage3 unbind failed" >&2
              return 0
            fi
            udevadm settle --timeout=5 2>/dev/null || true
            if [ ! -d "$usbdev_dir" ] || { [ ! -e "$dev" ] && [ ! -e "$SYSFS_ROOT/bus/usb/devices/$usbif" ]; }; then
              echo "[wlan-recovery] $iface stage3 device removed during reset; skip bind" >&2
              return 0
            fi
            if [ -e "$drv_dir/$usbif" ]; then
              echo "[wlan-recovery] $iface stage3 still bound after unbind; skip bind" >&2
              return 0
            fi
            if [ ! -w "$drv_dir/bind" ]; then
              echo "[wlan-recovery] $iface stage3 bind not writable" >&2
              return 0
            fi
            if ! printf '%s' "$usbif" > "$drv_dir/bind" 2>/dev/null; then
              echo "[wlan-recovery] $iface stage3 bind failed" >&2
              return 0
            fi
            udevadm settle --timeout=10 2>/dev/null || true
            if [ -e "$SYSFS_ROOT/class/net/$iface" ]; then
              ip link set "$iface" up 2>/dev/null || true
            fi
            status=$(wpa_status "$iface")
            if ! echo "$status" | grep -q '^wpa_state='; then
              systemctl try-restart wpa_supplicant.service 2>/dev/null || true
            fi
          }

          handle_iface() {
            iface=$1
            [ -n "$iface" ] || return 0
            case "$iface" in
              */*|.|..) return 0 ;;
            esac
            state_paths "$iface"
            if [ ! -e "$SYSFS_ROOT/class/net/$iface" ]; then
              [ -d "$STATE_DIR" ] || return 0
              set_diag "$iface" "device-missing"
              return 0
            fi
            is_wireless "$iface" || return 0
            status=$(wpa_status "$iface")
            if is_established "$status"; then
              if [ -f "$STATE_LAST" ] || [ -f "$STATE_COUNT" ] || [ -f "$STATE_DIR/$iface.diag" ]; then
                echo "[wlan-recovery] $iface healthy; clearing recovery state"
                clear_state "$iface"
              fi
              return 0
            fi
            if echo "$status" | grep -q '^wpa_state=SCANNING$'; then
              return 0
            fi
            mkdir -p "$STATE_DIR" 2>/dev/null || return 0
            diagnose_iface "$iface" "$status"
            set_diag "$iface" "$DIAG"
            if [ "$DIAG" = "supplicant-inactive" ]; then
              return 0
            fi
            last=0
            count=0
            if [ -f "$STATE_LAST" ]; then last=$(cat "$STATE_LAST" 2>/dev/null || echo 0); fi
            if [ -f "$STATE_COUNT" ]; then count=$(cat "$STATE_COUNT" 2>/dev/null || echo 0); fi
            case "$last" in ""|*[!0-9]*) last=0 ;; esac
            case "$count" in ""|*[!0-9]*) count=0 ;; esac
            now=$(date +%s)
            suppressed=0
            if is_escalation_suppressed "$DIAG"; then suppressed=1; fi
            if [ "$suppressed" -eq 1 ]; then
              if [ "$count" -le 0 ]; then
                wait_s=0
              elif [ "$count" -le 1 ]; then
                wait_s=300
              else
                wait_s=600
              fi
            elif [ "$count" -le 0 ]; then
              wait_s=0
            elif [ "$count" -le 2 ]; then
              wait_s=45
            else
              wait_s=90
              i=3
              while [ "$i" -lt "$count" ] && [ "$wait_s" -lt 600 ]; do
                wait_s=$((wait_s * 2))
                i=$((i + 1))
              done
              if [ "$wait_s" -gt 600 ]; then wait_s=600; fi
            fi
            if [ "$last" -gt 0 ] && [ $((now - last)) -lt "$wait_s" ]; then
              return 0
            fi
            stage=$((count % 3 + 1))
            if [ "$suppressed" -eq 1 ]; then stage=1; fi
            next_count=$((count + 1))
            echo "$now" > "$STATE_LAST" 2>/dev/null || true
            echo "$next_count" > "$STATE_COUNT" 2>/dev/null || true
            echo "[wlan-recovery] $iface unhealthy; attempt=$next_count stage=$stage cooldown=$wait_s reason=$DIAG"
            case "$stage" in
              1) stage1 "$iface" "$status" ;;
              2) stage2 "$iface" ;;
              3) stage3_usb_reset "$iface" ;;
            esac
            return 0
          }

          mkdir -p "$STATE_DIR" 2>/dev/null || exit 0
          exec 9>"$LOCK_FILE"
          flock -n 9 || exit 0

          case "''${1:-}" in
            --sweep)
              for p in "$SYSFS_ROOT"/class/net/*; do
                [ -e "$p" ] || [ -L "$p" ] || continue
                iface=$(basename "$p")
                handle_iface "$iface"
              done
              ;;
            *)
              iface="''${IFACE:-''${1:-}}"
              [ -n "$iface" ] || exit 0
              handle_iface "$iface"
              ;;
          esac
        '';
        resetScript = ''
          #!/bin/sh
          # networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
          IFACE="''${IFACE:-''${1:-}}"
          [ -n "$IFACE" ] || exit 0
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          [ -d "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
          if [ ! -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] && [ ! -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ]; then
            exit 0
          fi
          exec ${recoveryScript} "$IFACE"
        '';
        healthyScript = ''
          #!/bin/sh
          if [ -n "''${MEDINIX_EXTRA_PATH:-}" ]; then
            export PATH="''${MEDINIX_EXTRA_PATH}:${toolPath}:/run/current-system/sw/bin"
          else
            export PATH="${toolPath}:/run/current-system/sw/bin"
          fi
          # networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
          IFACE="''${IFACE:-''${1:-}}"
          [ -n "$IFACE" ] || exit 0
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          [ -d "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
          if [ ! -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] && [ ! -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ]; then
            exit 0
          fi
          RUN_ROOT="''${MEDINIX_RUN_DIR:-/run}"
          rm -f "$RUN_ROOT/wlan-recovery/$IFACE.last" "$RUN_ROOT/wlan-recovery/$IFACE.count" "$RUN_ROOT/wlan-recovery/$IFACE.diag" 2>/dev/null || true
          iw dev "$IFACE" set power_save off 2>/dev/null || true
        '';
        resumeCommands =
          if recIface != null then
            ''
              iface=${recIface}
              ${pkgs.iw}/bin/iw dev "$iface" set power_save off || true
              ${pkgs.iproute2}/bin/ip link set "$iface" up || true
              ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" bssid_ignore clear || true
              ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" reassociate || true
            ''
          else
            ''
              for p in /sys/class/net/*; do
                [ -d "$p/wireless" ] || [ -e "$p/phy80211" ] || continue
                iface=$(${pkgs.coreutils}/bin/basename "$p")
                ${pkgs.iw}/bin/iw dev "$iface" set power_save off || true
                ${pkgs.iproute2}/bin/ip link set "$iface" up || true
                ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" bssid_ignore clear || true
                ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" reassociate || true
              done
            '';
      in
      {
        services.udev.extraRules = lib.mkAfter ''
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iw}/bin/iw dev %k set power_save off"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iproute2}/bin/ip link set %k up"
        '';

        systemd.tmpfiles.rules = [
          "d /run/wpa_supplicant 0755 wpa_supplicant wpa_supplicant -"
          "d /run/wpa_supplicant/client 2770 root wpa_supplicant -"
        ]
        ++ lib.optional (
          recIface != null
        ) "L+ /run/wpa_supplicant/client/${recIface} - - - - /run/wpa_supplicant/${recIface}";

        systemd.services.wpa_supplicant = {
          unitConfig.StartLimitIntervalSec = 0;
          serviceConfig = {
            RuntimeDirectoryPreserve = "yes";
            Restart = "always";
            RestartSec = "2s";
          };
        };

        # Rechte-/Faehigkeitenmatrix (bewusst schmal):
        # - udev: Geraeteereignis, power_save/link-up nur fuer DEVTYPE=wlan
        # - systemd-networkd: Link/DHCP (Metrik 100/600, generischer Match)
        # - wpa_supplicant: Authentifizierung/PSK, laeuft als eigener Benutzer
        # - networkd-dispatcher: Event-Weiterleitung an das Recovery-Skript
        # - medinix-wlan-recovery.service: root nur fuer Link-/USB-Sysfs-Reset;
        #   CapabilityBoundingSet auf CAP_NET_ADMIN + CAP_DAC_OVERRIDE begrenzt
        #   (wpa_cli-Socket ist wpa_supplicant:wpa_supplicant 0770), Sandbox aktiv.
        systemd.services.medinix-wlan-recovery = {
          description = "mediNix generic WLAN recovery sweep";
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${recoveryScript} --sweep";
            CapabilityBoundingSet = [
              "CAP_NET_ADMIN"
              "CAP_DAC_OVERRIDE"
            ];
            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectSystem = "strict";
            ReadWritePaths = [ "/run" ];
            ProtectControlGroups = true;
            ProtectKernelModules = true;
            ProtectKernelLogs = true;
            ProtectClock = true;
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_NETLINK"
              "AF_INET"
              "AF_INET6"
            ];
            SystemCallArchitectures = "native";
            UMask = "0077";
          };
        };

        systemd.timers.medinix-wlan-recovery = {
          description = "mediNix generic WLAN recovery sweep timer";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "30s";
            OnUnitActiveSec = "30s";
            AccuracySec = "5s";
          };
        };

        powerManagement.resumeCommands = resumeCommands;

        services.networkd-dispatcher = {
          enable = true;
          rules."wlan-reset" = {
            onState = [
              "no-carrier"
              "off"
              "dormant"
            ];
            script = resetScript;
          };
          rules."wlan-healthy" = {
            onState = [
              "routable"
              "configured"
            ];
            script = healthyScript;
          };
        };
      }
    ))

    # ── Network Availability Contract: Fail-Closed-Invarianten ────────────
    (lib.mkIf (cfg.network.hotplug.enable || cfg.network.wlanRecovery.enable) (
      let
        lanNet = config.systemd.network.networks."10-lan-hotplug";
        wlanNet = config.systemd.network.networks."20-wlan-hotplug";
        lanDhcp = (lanNet.networkConfig.DHCP or "no") == "yes";
        wlanDhcp = (wlanNet.networkConfig.DHCP or "no") == "yes";
        lanMetric = lanNet.dhcpV4Config.RouteMetric or 1024;
        wlanMetric = wlanNet.dhcpV4Config.RouteMetric or 1024;
        allowedDhcp = cfg.host.allowedDhcpServers;
        allowlistOk =
          net:
          let
            usesDhcp = (net.networkConfig.DHCP or "no") == "yes";
          in
          !usesDhcp || (net.dhcpV4Config.AllowList or [ ]) == allowedDhcp;
        lanAllowlist = lanNet.dhcpV4Config.AllowList or [ ];
        wlanAllowlist = wlanNet.dhcpV4Config.AllowList or [ ];
        wirelessEnabled = config.networking.wireless.enable or false;
        wirelessNetworks = config.networking.wireless.networks or { };
        wlanConfigured = wirelessEnabled && wirelessNetworks != { };
        hasWifiMarkers = cfg.host.wifiMacAddress != null || cfg.host.wifiLinkName != null;
        recoveryRule = config.services.networkd-dispatcher.rules."wlan-reset" or null;
        healthyRule = config.services.networkd-dispatcher.rules."wlan-healthy" or null;
      in
      {
        assertions =
          lib.optionals cfg.network.hotplug.enable [
            {
              assertion = !(config.networking.networkmanager.enable or false);
              message = "[mediNix/network] NetworkManager ist mit generischem Hotplug verboten (konkurrierender Netzwerkmanager).";
            }
            {
              assertion = !(config.networking.wireless.iwd.enable or false);
              message = "[mediNix/network] iwd ist mit generischem Hotplug verboten (konkurrierender Netzwerkmanager).";
            }
            {
              assertion = !(config.networking.useDHCP or false);
              message = "[mediNix/network] networking.useDHCP muss mit generischem Hotplug aus sein (sonst konkurrierendes dhcpcd).";
            }
            {
              assertion = !(lanNet.matchConfig ? Name) && !(wlanNet.matchConfig ? Name);
              message = "[mediNix/network] Hotplug-Netze duerfen keine feste Schnittstellenbezeichnung matchen.";
            }
            {
              assertion = if lanDhcp && wlanDhcp then lanMetric < wlanMetric else wlanMetric > 0;
              message = "[mediNix/network] Ethernet muss bevorzugt sein: Ethernet-Routenmetrik (${toString lanMetric}) < WLAN-Fallback-Metrik (${toString wlanMetric}) (LAN-DHCP=${lib.boolToString lanDhcp}, WLAN-DHCP=${lib.boolToString wlanDhcp}).";
            }
            {
              assertion = allowlistOk lanNet && allowlistOk wlanNet;
              message = "[mediNix/network] Konfigurierte DHCP-Allowlist darf nicht ueberschrieben werden (Host=[${lib.concatStringsSep ", " allowedDhcp}], LAN=[${lib.concatStringsSep ", " lanAllowlist}], WLAN=[${lib.concatStringsSep ", " wlanAllowlist}]).";
            }
          ]
          ++ lib.optionals cfg.network.wlanRecovery.enable [
            {
              assertion = config.services.networkd-dispatcher.enable;
              message = "[mediNix/network] WLAN-Recovery erfordert networkd-dispatcher.";
            }
            {
              assertion =
                recoveryRule != null
                && healthyRule != null
                && recoveryRule.script != ""
                && healthyRule.script != "";
              message = "[mediNix/network] WLAN-Recovery-Regeln (wlan-reset/wlan-healthy) muessen erzeugt sein.";
            }
            {
              assertion = lib.hasInfix "ENV{DEVTYPE}==\"wlan\"" config.services.udev.extraRules;
              message = "[mediNix/network] Wireless-udev-Regel muss generisch ueber DEVTYPE==wlan matchen.";
            }
            {
              assertion = !(wirelessEnabled || hasWifiMarkers) || wlanConfigured;
              message = "[mediNix/network] WLAN ist aktiv/konfiguriert, aber networking.wireless.networks ist leer. Zugangsdaten konfigurieren oder WLAN-Recovery bewusst deaktivieren.";
            }
          ];
      }
    ))
  ];
}
