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
  lanRouteMetric = 100;
  wlanRouteMetric = 600;
  # Einzige, eng begrenzte Klartext-DNS-Ausnahme: expliziter LAN-Resolver
  # fuer explizite Routing-Domains; alle anderen Links/Domains bleiben DoT.
  localDnsTlsMode = if cfg.network.localDns.enable then "no" else "yes";
  journalTls = lib.hasPrefix "https://" cfg.observability.journalUpload.url;
  journalUploadTls = journalTls || cfg.observability.journalUpload.discovery.enable;
  collectorDropin = "/run/systemd/journal-upload.conf.d/10-medinix-collector.conf";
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

  options.medinix.baseline.openssh.enable =
    lib.mkEnableOption "OpenSSH-Baseline (Key-only, kein Root-Login, Port 22, Restart=always)";

  options.medinix.baseline.zramSwap = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "zramSwap-Baseline aktivieren.";
    };
    memoryPercent = lib.mkOption {
      type = lib.types.nullOr lib.types.int;
      default = null;
      description = "Speicheranteil fuer zram; null = rollenabhaengig (Server 25, Player 50).";
    };
    algorithm = lib.mkOption {
      type = lib.types.str;
      default = "zstd";
      description = "Kompressionsalgorithmus fuer zramSwap.";
    };
    priority = lib.mkOption {
      type = lib.types.int;
      default = 100;
      description = "Swap-Prioritaet fuer zramSwap.";
    };
  };

  options.medinix.baseline.fstrim.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Periodisches fstrim aktivieren.";
  };

  options.medinix.baseline.locale = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Default-Locale der Host-Baseline; null = NixOS-Default.";
  };

  options.medinix.baseline.keyMap = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Konsolen-Keymap der Host-Baseline; null = NixOS-Default.";
  };

  options.medinix.baseline.nscd.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "nscd/nsncd-Baseline aktivieren; false entfernt die NSS-Module (schlanker Player).";
  };

  options.medinix.baseline.oomd.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "systemd-oomd-Baseline aktivieren.";
  };

  options.medinix.baseline.documentation.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.medinix.role != "player";
    description = "NixOS-/Man-Dokumentation aktivieren; Player-Rolle ist standardmaessig ohne Doku.";
  };

  options.medinix.network.hotplug.enable =
    lib.mkEnableOption "Generisches systemd-networkd Hotplug (Type=ether Kind=!* Metrik 100, Type=wlan Metrik 600)";

  options.medinix.network.wlanRecovery = {
    enable = lib.mkEnableOption "Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime-Verzeichnis, 3-Stufen-Hotplug-Reset, S3-Resume)";
    usbReset = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert Stufe 3 der Recovery (USB unbind/bind mit udevadm settle).";
    };
    health = lib.mkOption {
      type = lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Aktiviert passive Routen-/Metrik-Reconciliation und interfacegebundene TCP-Health-Probes.";
          };
          upstreamTargetsV4 = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  host = lib.mkOption { type = lib.types.str; };
                  port = lib.mkOption { type = lib.types.port; };
                };
              }
            );
            default = [
              {
                host = "1.1.1.1";
                port = 443;
              }
              {
                host = "9.9.9.9";
                port = 443;
              }
            ];
            description = "Zwei oder mehr unabhaengige IPv4-TCP-Pruefziele (mindestens zwei konfigurierbar).";
          };
          upstreamTargetsV6 = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  host = lib.mkOption { type = lib.types.str; };
                  port = lib.mkOption { type = lib.types.port; };
                };
              }
            );
            default = [
              {
                host = lib.concatStringsSep ":" [
                  "2606"
                  "4700"
                  "4700"
                  ""
                  "1111"
                ];
                port = 443;
              }
              {
                host = "2620:fe::fe";
                port = 443;
              }
            ];
            description = "Zwei oder mehr unabhaengige IPv6-TCP-Pruefziele (mindestens zwei konfigurierbar).";
          };
          timeoutSec = lib.mkOption {
            type = lib.types.ints.between 1 10;
            default = 2;
            description = "Verbindungs-/Antworttimeout je TCP-Probe in Sekunden.";
          };
          failThreshold = lib.mkOption {
            type = lib.types.ints.between 2 10;
            default = 2;
            description = "Anzahl aufeinanderfolgender Fehlproben vor einer Zurueckstufung (mindestens 2).";
          };
          successThreshold = lib.mkOption {
            type = lib.types.ints.between 2 10;
            default = 2;
            description = "Anzahl aufeinanderfolgender Erfolgsproben vor Failback (mindestens 2).";
          };
          cooldownSec = lib.mkOption {
            type = lib.types.ints.between 0 3600;
            default = 120;
            description = "Mindestabstand gegen erneute Zurueckstufung nach Failback (Flapping-Schutz).";
          };
          dnsProbeName = lib.mkOption {
            type = lib.types.str;
            default = "example.com";
            description = "Name fuer die separate DNS-Diagnose; beeinflusst nie die Pfadgesundheit.";
          };
        };
      };
      default = { };
      description = "Health-Probing und Routen-Reconciliation im bestehenden Recovery-Dienst.";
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

  # Eng begrenzte Ausnahme (Nutzerfreigabe 2026-12-17): lokaler, domain-
  # gerichteter LAN-DNS fuer Dienstnamen. Getrennt von mDNS (`lanDiscovery`)
  # und globalem DoT; die Port-53-Egress-Sperre erlaubt nur die exakte
  # konfigurierte Resolver-IP fuer DNS/53.
  options.medinix.network.localDns = {
    enable = lib.mkEnableOption "Domain-gerichteter LAN-DNS fuer lokale Dienstnamen (eng begrenzte Ausnahme)";
    server = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Einzelne IPv4-Adresse des vertrauenswuerdigen LAN-Resolvers.";
    };
    domains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Routing-Domains mit fuehrendem ~ (z. B. ~example.com); andere Namen bleiben bei globalem DoT.";
    };
  };

  # Optionaler Ausbaupfad: Standard bleibt KISS `.local` via `lanDiscovery` + 508-cluster-contract.nix (ohne aktives WireGuard).
  # Schluessel werden hostlokal deklariert; im 80/20-Pfad gibt es keinen Enrollment-Dienst.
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
      description = "Lokale Interface-Adresse inkl. Prefixlaenge (z. B. 192.0.2.1/24).";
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
    enable = lib.mkEnableOption "Natives systemd-journal-upload Richtung VictoriaLogs (/insert/journald, HTTPS mit Vertrauensanker; HTTP nur Loopback auf der Server-Rolle)";
    url = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Ziel-URL fuer systemd-journal-upload (z. B. https://127.0.0.1:9429/insert/journald auf dem Server oder https://<collector>.local:9429/insert/journald).";
    };
    trustedCertificateFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Pfad zu einer oeffentlichen CA-/Server-Zertifikatsdatei fuer HTTPS-Pinning (TrustedCertificateFile=).";
    };
    trustAnchorPem = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Deklarativer PEM-Vertrauensanker fuer HTTPS-Pinning; wird als schreibgeschuetzte Datei eingebunden.";
    };
    discovery = {
      enable = lib.mkEnableOption "DNS-SD-Discovery des Telemetrie-Collectors mit TLS-Pin-Pruefung";
      serviceType = lib.mkOption {
        type = lib.types.str;
        default = "_medinix-collector._tcp";
        description = "DNS-SD-Servicetyp der Collector-Faehigkeit.";
      };
      domain = lib.mkOption {
        type = lib.types.str;
        default = "local";
        description = "DNS-SD-Domaene fuer mDNS (ohne fuehrenden Punkt).";
      };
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
        # Einzige Ausnahme: exakt konfigurierter LAN-Resolver aus localDns.
        networking.nftables.tables.medinix-dns-egress = {
          family = "inet";
          content = ''
            chain output {
              type filter hook output priority 0; policy accept;
            ${lib.optionalString cfg.network.localDns.enable ''
              ip daddr ${cfg.network.localDns.server} meta l4proto { tcp, udp } th dport 53 accept
            ''}  oifname != "lo" meta l4proto { tcp, udp } th dport 53 reject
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
        services.nscd.enableNsncd = lib.mkDefault cfg.baseline.nscd.enable;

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

    # ── Gemeinsame Host-Baseline (Schalterbrett, rollenabhaengige Defaults) ──
    (lib.mkIf baselineActive (
      let
        b = cfg.baseline;
        zramMemory =
          if b.zramSwap.memoryPercent != null then
            b.zramSwap.memoryPercent
          else if cfg.role == "player" then
            50
          else
            25;
      in
      {
        assertions = [
          {
            assertion = !hotplugActive || !(config.networking.useDHCP or false);
            message = "[mediNix/baseline] networking.useDHCP muss false sein (systemd-networkd Hotplug ist die SSoT).";
          }
          {
            assertion = !config.users.mutableUsers;
            message = "[mediNix/baseline] users.mutableUsers muss false sein.";
          }
          {
            assertion =
              (config.users.users.medinix.uid or 1000) == 1000
              && (config.users.users.medinix.hashedPassword or "!") == "!";
            message = "[mediNix/baseline] User medinix muss UID 1000 und kein Passwort (hashedPassword=\"!\") haben.";
          }
          {
            assertion = !(config.users.users ? nixos) && !(config.users.users ? admin);
            message = "[mediNix/baseline] Schatten-Accounts 'nixos'/'admin' sind verboten.";
          }
        ];

        users = {
          mutableUsers = lib.mkDefault false;
          allowNoPasswordLogin = lib.mkDefault true;
          users.medinix = {
            isNormalUser = lib.mkDefault true;
            uid = lib.mkDefault 1000;
            hashedPassword = lib.mkDefault "!";
          }
          // lib.optionalAttrs (cfg.role == "server") {
            extraGroups = [ "media" ];
          };
        };

        i18n = lib.mkIf (b.locale != null) {
          defaultLocale = lib.mkDefault b.locale;
        };
        console = lib.mkIf (b.keyMap != null) {
          keyMap = lib.mkDefault b.keyMap;
        };

        services.fstrim.enable = lib.mkDefault b.fstrim.enable;
        services.nscd.enable = lib.mkDefault b.nscd.enable;
        services.nscd.enableNsncd = lib.mkDefault b.nscd.enable;
        system.nssModules = lib.mkIf (!b.nscd.enable) (lib.mkForce [ ]);
        systemd.oomd.enable = lib.mkDefault b.oomd.enable;

        zramSwap = lib.mkIf b.zramSwap.enable {
          enable = true;
          algorithm = lib.mkDefault b.zramSwap.algorithm;
          memoryPercent = lib.mkDefault zramMemory;
          priority = lib.mkDefault b.zramSwap.priority;
        };

        documentation = lib.mkIf (!b.documentation.enable) {
          enable = false;
          nixos.enable = false;
          man.enable = false;
        };

        services.openssh = lib.mkIf b.openssh.enable {
          enable = true;
          openFirewall = lib.mkDefault true;
          ports = lib.mkDefault [ 22 ];
          settings = {
            PermitRootLogin = lib.mkDefault "no";
            PasswordAuthentication = lib.mkDefault false;
            KbdInteractiveAuthentication = lib.mkDefault false;
            PermitEmptyPasswords = lib.mkDefault false;
            MaxAuthTries = lib.mkDefault 3;
            LoginGraceTime = lib.mkDefault "30s";
          };
        };

        systemd.services.sshd = lib.mkIf b.openssh.enable {
          serviceConfig.Restart = lib.mkDefault "always";
        };
      }
    ))

    (lib.mkIf (baselineActive && cfg.network.lanDiscovery.enable) (
      let
        dnssdText = "# mediNix capability announcement\n[Service]\nName=%H\nType=${cfg.network.lanDiscovery.serviceType}\nPort=${toString cfg.network.lanDiscovery.servicePort}\n";
        dnssdFile = pkgs.writeText "medinix-server.dnssd" dnssdText;
      in
      {
        systemd.network.networks."10-lan-hotplug".networkConfig.MulticastDNS = lib.mkIf hotplugActive true;
        systemd.network.networks."20-wlan-hotplug".networkConfig.MulticastDNS = lib.mkIf hotplugActive true;
        networking.firewall.allowedUDPPorts = [ 5353 ];
        medinix.security.zones.extraLanInputRules = [ "udp dport 5353 counter accept" ];
        environment.etc."systemd/dnssd/medinix-server.dnssd" =
          lib.mkIf cfg.network.lanDiscovery.announceService
            {
              text = dnssdText;
            };
        systemd.services.systemd-resolved.restartTriggers =
          lib.optionals cfg.network.lanDiscovery.announceService
            [
              dnssdFile
            ];
        system.activationScripts.medinix-hostname-sync = {
          deps = [ "etc" ];
          text = ''
            ${pkgs.systemd}/bin/hostnamectl set-hostname ${lib.escapeShellArg config.networking.hostName} || true
          '';
        };
      }
    ))

    (lib.mkIf (baselineActive && cfg.network.localDns.enable) {
      assertions = [
        {
          assertion = hotplugActive;
          message = "[mediNix/network] medinix.network.localDns.enable erfordert medinix.network.hotplug.enable (Link-Konfiguration).";
        }
        {
          assertion = builtins.match "[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+" cfg.network.localDns.server != null;
          message = "[mediNix/network] medinix.network.localDns.server muss eine einzelne IPv4-Adresse sein.";
        }
        {
          assertion = !(isLoopbackDns cfg.network.localDns.server);
          message = "[mediNix/network] medinix.network.localDns.server darf kein Loopback-Resolver sein.";
        }
        {
          assertion =
            cfg.network.localDns.domains != [ ]
            && lib.all (d: lib.hasPrefix "~" d && lib.stringLength d > 1) cfg.network.localDns.domains;
          message = "[mediNix/network] medinix.network.localDns.domains muss nicht-leere Routing-Domains mit fuehrendem ~ enthalten.";
        }
      ];

      systemd.network.networks = {
        "10-lan-hotplug".networkConfig = {
          DNS = [ cfg.network.localDns.server ];
          Domains = cfg.network.localDns.domains;
          DNSOverTLS = localDnsTlsMode;
        };
        "20-wlan-hotplug".networkConfig = {
          DNS = [ cfg.network.localDns.server ];
          Domains = cfg.network.localDns.domains;
          DNSOverTLS = localDnsTlsMode;
        };
      };
    })

    (lib.mkIf (baselineActive && cfg.network.lanMesh.enable) {
      assertions = [
        {
          assertion = cfg.network.lanMesh.address != "";
          message = "[mediNix/network] medinix.network.lanMesh.enable erfordert eine lokale Adresse (address, z. B. 192.0.2.1/24).";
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
          routes = lib.optional (cfg.host.networkMode == "static" && cfg.host.lanGateway != null) {
            Destination = "0.0.0.0/0";
            Gateway = cfg.host.lanGateway;
            Metric = lanRouteMetric;
          };
          networkConfig =
            if cfg.host.networkMode == "static" then
              {
                Address = [ "${cfg.host.lanIp}/${toString cfg.host.lanPrefixLength}" ];
                IPv6AcceptRA = false;
                ConfigureWithoutCarrier = false;
                IgnoreCarrierLoss = "3s";
                DNSDefaultRoute = false;
              }
              // lib.optionalAttrs (cfg.host.lanNameservers != [ ]) {
                DNS = cfg.host.lanNameservers;
              }
            else
              {
                DHCP = "yes";
                IPv6AcceptRA = true;
                ConfigureWithoutCarrier = false;
                IgnoreCarrierLoss = "3s";
                DNSDefaultRoute = false;
              };
          dhcpV4Config = lib.mkIf (cfg.host.networkMode == "dhcp") (
            {
              RouteMetric = lanRouteMetric;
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
            RouteMetric = lanRouteMetric;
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
            RouteMetric = wlanRouteMetric;
            UseDNS = false;
            UseDomains = false;
          };
          dhcpV4Config = {
            RouteMetric = wlanRouteMetric;
            SendRelease = false;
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
      systemd.oomd = lib.mkIf cfg.baseline.oomd.enable {
        enable = lib.mkDefault true;
        enableRootSlice = lib.mkDefault true;
        enableSystemSlice = lib.mkDefault true;
        enableUserSlices = lib.mkDefault true;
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
          assertion =
            cfg.observability.journalUpload.discovery.enable || cfg.observability.journalUpload.url != "";
          message = "[mediNix/observability] medinix.observability.journalUpload.enable erfordert eine Ziel-URL oder aktivierte Discovery.";
        }
        {
          assertion =
            !(
              cfg.observability.journalUpload.trustAnchorPem != ""
              && cfg.observability.journalUpload.trustedCertificateFile != null
            );
          message = "[mediNix/observability] trustAnchorPem und trustedCertificateFile duerfen nicht gleichzeitig gesetzt sein.";
        }
        {
          assertion =
            !cfg.observability.journalUpload.discovery.enable
            || cfg.observability.journalUpload.trustAnchorPem != ""
            || cfg.observability.journalUpload.trustedCertificateFile != null;
          message = "[mediNix/observability] journalUpload.discovery.enable erfordert einen TLS-Vertrauensanker.";
        }
        {
          assertion =
            !journalTls
            || cfg.observability.journalUpload.trustAnchorPem != ""
            || cfg.observability.journalUpload.trustedCertificateFile != null;
          message = "[mediNix/observability] Eine https-Ziel-URL erfordert einen TLS-Vertrauensanker.";
        }
        {
          assertion =
            let
              url = cfg.observability.journalUpload.url;
              loopbackHttp = builtins.match "http://127\\.0\\.0\\.1(:[0-9]+)?(/.*)?" url != null;
            in
            url == "" || lib.hasPrefix "https://" url || ((cfg.role or "") == "server" && loopbackHttp);
          message = "[mediNix/observability] journalUpload.url muss https:// verwenden (http:// nur fuer explizites 127.0.0.1 auf der Server-Rolle).";
        }
      ];

      services.journald.upload = {
        enable = true;
        settings.Upload = {
          URL = cfg.observability.journalUpload.url;
        }
        // lib.optionalAttrs (cfg.observability.journalUpload.trustAnchorPem != "") {
          TrustedCertificateFile = toString (
            pkgs.writeText "medinix-journal-upload-trust-anchor.pem" cfg.observability.journalUpload.trustAnchorPem
          );
        }
        // lib.optionalAttrs (cfg.observability.journalUpload.trustedCertificateFile != null) {
          TrustedCertificateFile = cfg.observability.journalUpload.trustedCertificateFile;
        }
        // lib.optionalAttrs journalUploadTls {
          ServerCertificateFile = "-";
          ServerKeyFile = "-";
        };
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
        TimeoutStopSec = 10;
      };
      systemd.services.systemd-journal-upload.unitConfig =
        lib.mkIf cfg.observability.journalUpload.discovery.enable
          {
            ConditionPathExists = collectorDropin;
          };
    })

    # ── Collector-Discovery (DNS-SD) mit TLS-Pin-Pruefung ────────────────
    (lib.mkIf
      (
        baselineActive
        && cfg.observability.journalUpload.enable
        && cfg.observability.journalUpload.discovery.enable
      )
      (
        let
          ju = cfg.observability.journalUpload;
          trustAnchorFile =
            if ju.trustAnchorPem != "" then
              toString (pkgs.writeText "medinix-journal-upload-trust-anchor.pem" ju.trustAnchorPem)
            else
              ju.trustedCertificateFile or "";
          caFile = trustAnchorFile;
          resolver = pkgs.writeShellApplication {
            name = "medinix-collector-resolve";
            runtimeInputs = with pkgs; [
              systemd
              curl
              coreutils
              gawk
              gnugrep
            ];
            text = ''
              set -euo pipefail
              service_type=${lib.escapeShellArg ju.discovery.serviceType}
              domain=${lib.escapeShellArg ju.discovery.domain}
              ca=${lib.escapeShellArg caFile}
              ptr="$service_type.$domain"
              dropin_dir="/run/systemd/journal-upload.conf.d"
              dropin="$dropin_dir/10-medinix-collector.conf"
              instances="$(resolvectl query --cache=no --type=PTR "$ptr" 2>/dev/null | awk '$2 == "IN" && $3 == "PTR" { print $4 }' | sort -u || true)"
              chosen=""
              cert_args=(--cacert "$ca")
              mapfile -t instance_list <<< "$instances"
              for instance in "''${instance_list[@]}"; do
                if [ -z "$instance" ]; then
                  continue
                fi
                srv="$(resolvectl query --cache=no --type=SRV "$instance" 2>/dev/null | awk '$2 == "IN" && $3 == "SRV" { print $6, $7 }' | head -n 1 || true)"
                if [ -z "$srv" ]; then
                  continue
                fi
                port="''${srv%% *}"
                target="''${srv#* }"
                target="''${target%.}"
                if [ -z "$port" ] || [ -z "$target" ]; then
                  continue
                fi
                url="https://$target:$port/insert/journald"
                if curl --silent --show-error --fail --max-time 4 "''${cert_args[@]}" "https://$target:$port/health" >/dev/null 2>&1; then
                  chosen="$url"
                  break
                fi
              done
              if [ -z "$chosen" ]; then
                echo "collector-discovery: no verified candidate; keeping last target"
                exit 0
              fi
              desired="$(printf '[Upload]\nURL=%s\n' "$chosen")"
              if [ -f "$dropin" ] && [ "$(cat "$dropin")" = "$desired" ]; then
                echo "collector-discovery: unchanged $chosen"
                exit 0
              fi
              printf '%s\n' "$desired" > "$dropin"
              chmod 0644 "$dropin"
              systemctl restart systemd-journal-upload.service
              echo "collector-discovery: using $chosen"
            '';
          };
        in
        {
          systemd.tmpfiles.rules = [
            "d /run/systemd/journal-upload.conf.d 0755 root root -"
          ];
          systemd.services.medinix-collector-resolve = {
            description = "DNS-SD-Discovery des Telemetrie-Collectors mit TLS-Pruefung";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${resolver}/bin/medinix-collector-resolve";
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
              ReadWritePaths = [ "/run/systemd/journal-upload.conf.d" ];
              UMask = "0022";
            };
          };
          systemd.timers.medinix-collector-resolve = {
            description = "Periodische Collector-Discovery mit TLS-Pruefung";
            wantedBy = [ "timers.target" ];
            timerConfig = {
              OnBootSec = "15s";
              OnUnitActiveSec = "20s";
              AccuracySec = "5s";
              Unit = "medinix-collector-resolve.service";
            };
          };
        }
      )
    )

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
        secretsFile =
          if (config.networking.wireless.secretsFile or null) != null then
            lib.escapeShellArg (toString config.networking.wireless.secretsFile)
          else
            "";
        health = cfg.network.wlanRecovery.health;
        maxRouteMetric = lib.foldl' lib.max 0 [
          lanRouteMetric
          wlanRouteMetric
        ];
        demoteMetric = maxRouteMetric + 1000;
        upstreamTargetsV4 = lib.concatMapStringsSep " " (
          t: "${t.host} ${toString t.port}"
        ) health.upstreamTargetsV4;
        upstreamTargetsV6 = lib.concatMapStringsSep " " (
          t: "${t.host} ${toString t.port}"
        ) health.upstreamTargetsV6;
        toolPath = lib.makeBinPath [
          pkgs.coreutils
          pkgs.curl
          pkgs.glibc.bin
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
          HEALTH_ENABLE=${if health.enable then "1" else "0"}
          WATCH_INTERVAL_SECONDS="''${MEDINIX_WATCH_INTERVAL_SEC:-60}"
          LAN_METRIC=${toString lanRouteMetric}
          WLAN_METRIC=${toString wlanRouteMetric}
          DEMOTE_METRIC=${toString demoteMetric}
          HEALTH_TIMEOUT=${toString health.timeoutSec}
          FAIL_THRESHOLD=${toString health.failThreshold}
          OK_THRESHOLD=${toString health.successThreshold}
          COOLDOWN_SECONDS=${toString health.cooldownSec}
          DNS_PROBE_NAME=${lib.escapeShellArg health.dnsProbeName}
          UPSTREAM_V4=${lib.escapeShellArg upstreamTargetsV4}
          UPSTREAM_V6=${lib.escapeShellArg upstreamTargetsV6}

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
            if journalctl -u wpa_supplicant --since "-90s" --no-pager 2>/dev/null | grep -Eq '4-Way Handshake failed|pre-shared key may be incorrect|CTRL-EVENT-AUTH-REJECT|CTRL-EVENT-ASSOC-REJECT'; then
              DIAG="auth-failed"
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
            rm -f "$STATE_LAST" "$STATE_COUNT" "$STATE_DIR/$1.diag" "$STATE_DIR/$1.transient" 2>/dev/null || true
          }

          is_connected() {
            echo "$1" | grep -Eq '^wpa_state=COMPLETED$'
          }

          # Zwischenzustaende sind nur kurz gesund; ein haengender Zustand wird
          # nach einer Grace-Zeit ueber den bestehenden Recovery-Pfad eskaliert.
          is_transient() {
            echo "$1" | grep -Eq '^wpa_state=(SCANNING|ASSOCIATING|ASSOCIATED|AUTHENTICATING|4WAY_HANDSHAKE|GROUP_HANDSHAKE)$'
          }

          # --- Generische Pfadgesundheit, Routen- und Metrik-Reconciliation ---
          managed_iface() {
            iface=$1
            [ -n "$iface" ] || return 1
            case "$iface" in */*|.|..) return 1 ;; esac
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 1
            [ -e "$SYSFS_ROOT/class/net/$iface/device" ] || return 1
            return 0
          }

          iface_carrier_up() {
            c="$SYSFS_ROOT/class/net/$1/carrier"
            if [ -r "$c" ]; then
              [ "$(cat "$c" 2>/dev/null || echo 0)" = "1" ]
            else
              return 0
            fi
          }

          iface_metric() {
            if is_wireless "$1"; then
              printf '%s' "$WLAN_METRIC"
            else
              printf '%s' "$LAN_METRIC"
            fi
          }

          read_num() {
            v=$(cat "$1" 2>/dev/null || true)
            case "$v" in
              ""|*[!0-9]*) printf '%s' "$2" ;;
              *) printf '%s' "$v" ;;
            esac
          }

          default_routes() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              ip -4 route show default dev "$iface" 2>/dev/null || true
            else
              ip -6 route show default dev "$iface" 2>/dev/null || true
            fi
          }

          route_metric_of() {
            m=$(printf '%s\n' "$1" | grep -o 'metric [0-9][0-9]*' | head -n1 | cut -d' ' -f2)
            if [ -n "$m" ]; then printf '%s' "$m"; else printf '1024'; fi
          }

          route_gw_of() {
            g=$(printf '%s\n' "$1" | grep -o 'via [^ ]*' | head -n1 | cut -d' ' -f2)
            printf '%s' "$g"
          }

          route_has_metric() {
            family=$1
            iface=$2
            wanted=$3
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 1
            found=0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              if [ "$(route_metric_of "$line")" = "$wanted" ]; then found=1; fi
            done <<NETROUTES
          $lines
          NETROUTES
            [ "$found" -eq 1 ]
          }

          route_all_metrics() {
            family=$1
            iface=$2
            wanted=$3
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 1
            ok=0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              if [ "$(route_metric_of "$line")" != "$wanted" ]; then return 1; fi
              ok=1
            done <<NETROUTES
          $lines
          NETROUTES
            [ "$ok" -eq 1 ]
          }

          has_global_addr() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              [ -n "$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null | grep 'inet ')" ]
            else
              [ -n "$(ip -6 -o addr show dev "$iface" scope global 2>/dev/null | grep 'inet6 ')" ]
            fi
          }

          family_active() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              has_global_addr 4 "$iface"
              return $?
            fi
            if has_global_addr 6 "$iface"; then return 0; fi
            [ -n "$(default_routes 6 "$iface")" ]
          }

          route_del_line() {
            family=$1
            iface=$2
            line=$3
            m=$(route_metric_of "$line")
            gw=$(route_gw_of "$line")
            if [ -n "$gw" ]; then
              if [ "$family" = "4" ]; then
                ip -4 route del default via "$gw" dev "$iface" metric "$m" 2>/dev/null || true
              else
                ip -6 route del default via "$gw" dev "$iface" metric "$m" 2>/dev/null || true
              fi
            else
              if [ "$family" = "4" ]; then
                ip -4 route del default dev "$iface" metric "$m" 2>/dev/null || true
              else
                ip -6 route del default dev "$iface" metric "$m" 2>/dev/null || true
              fi
            fi
          }

          remove_defaults_except_metric() {
            family=$1
            iface=$2
            keep=$3
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              [ "$(route_metric_of "$line")" = "$keep" ] && continue
              route_del_line "$family" "$iface" "$line"
            done <<NETROUTES
          $lines
          NETROUTES
          }

          add_default_route() {
            family=$1
            iface=$2
            gw=$3
            metric=$4
            if [ -n "$gw" ]; then
              if [ "$family" = "4" ]; then
                ip -4 route add default via "$gw" dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -4 route replace default via "$gw" dev "$iface" metric "$metric" 2>/dev/null
              else
                ip -6 route add default via "$gw" dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -6 route replace default via "$gw" dev "$iface" metric "$metric" 2>/dev/null
              fi
            else
              if [ "$family" = "4" ]; then
                ip -4 route add default dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -4 route replace default dev "$iface" metric "$metric" 2>/dev/null
              else
                ip -6 route add default dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -6 route replace default dev "$iface" metric "$metric" 2>/dev/null
              fi
            fi
          }

          is_demoted() {
            [ -f "$STATE_DIR/health/$2.$1.demoted" ]
          }

          reconcile_route() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            is_demoted "$family" "$iface" && return 0
            family_active "$family" "$iface" || return 0
            iface_carrier_up "$iface" || return 0
            expected=$(iface_metric "$iface")
            lines=$(default_routes "$family" "$iface")
            gw=""
            if [ -n "$lines" ]; then
              gw=$(route_gw_of "$(printf '%s\n' "$lines" | head -n1)")
              if [ -n "$gw" ]; then printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true; fi
            else
              gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            fi
            if route_all_metrics "$family" "$iface" "$expected"; then
              return 0
            fi
            echo "[network-health] $iface v$family route-mismatch expected=$expected action=reconcile" >&2
            if [ -n "$lines" ]; then
              while IFS= read -r line; do
                [ -n "$line" ] || continue
                route_del_line "$family" "$iface" "$line"
              done <<NETROUTES
          $lines
          NETROUTES
            fi
            networkctl reconfigure "$iface" >/dev/null 2>&1 || true
            if ! route_has_metric "$family" "$iface" "$expected"; then
              if [ -n "$gw" ]; then add_default_route "$family" "$iface" "$gw" "$expected" || true; fi
            fi
            route_all_metrics "$family" "$iface" "$expected" || remove_defaults_except_metric "$family" "$iface" "$expected"
            printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.reconcile" 2>/dev/null || true
            if route_all_metrics "$family" "$iface" "$expected"; then
              echo "[network-health] $iface v$family route-restored metric=$expected" >&2
            else
              echo "[network-health] $iface v$family route-restore-pending" >&2
            fi
          }

          maintain_demoted() {
            family=$1
            iface=$2
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            is_demoted "$family" "$iface" || return 0
            family_active "$family" "$iface" || return 0
            iface_carrier_up "$iface" || return 0
            gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            if [ -z "$gw" ]; then
              lines=$(default_routes "$family" "$iface")
              if [ -n "$lines" ]; then
                gw=$(route_gw_of "$(printf '%s\n' "$lines" | head -n1)")
                if [ -n "$gw" ]; then printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true; fi
              fi
            fi
            if ! route_has_metric "$family" "$iface" "$DEMOTE_METRIC"; then
              if add_default_route "$family" "$iface" "$gw" "$DEMOTE_METRIC"; then
                echo "[network-health] $iface v$family demoted-route-restored metric=$DEMOTE_METRIC" >&2
              else
                echo "[network-health] $iface v$family demoted-route-add-failed" >&2
                return 1
              fi
            fi
            remove_defaults_except_metric "$family" "$iface" "$DEMOTE_METRIC"
            return 0
          }

          demote_path() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 1
            is_demoted "$family" "$iface" && return 0
            last_restore=$(read_num "$STATE_DIR/health/$iface.$family.last_restore" 0)
            if [ "$last_restore" -gt 0 ] && [ $((now - last_restore)) -lt "$COOLDOWN_SECONDS" ]; then
              echo "[network-health] $iface v$family demote-cooldown" >&2
              return 0
            fi
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 0
            first=$(printf '%s\n' "$lines" | head -n1)
            gw=$(route_gw_of "$first")
            if [ -n "$gw" ]; then printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true; fi
            if ! add_default_route "$family" "$iface" "$gw" "$DEMOTE_METRIC"; then
              echo "[network-health] $iface v$family demote-add-failed" >&2
              return 1
            fi
            remove_defaults_except_metric "$family" "$iface" "$DEMOTE_METRIC"
            printf '1\n' > "$STATE_DIR/health/$iface.$family.demoted" 2>/dev/null || true
            printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.demoted_at" 2>/dev/null || true
            printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.last_demote" 2>/dev/null || true
            echo "[network-health] $iface v$family demoted metric=$DEMOTE_METRIC" >&2
            return 0
          }

          restore_path() {
            family=$1
            iface=$2
            now=$3
            is_demoted "$family" "$iface" || return 0
            expected=$(iface_metric "$iface")
            gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            if ! route_has_metric "$family" "$iface" "$expected"; then
              if [ -n "$gw" ]; then add_default_route "$family" "$iface" "$gw" "$expected" || true; fi
            fi
            if route_has_metric "$family" "$iface" "$expected"; then
              remove_defaults_except_metric "$family" "$iface" "$expected"
              rm -f "$STATE_DIR/health/$iface.$family.demoted" "$STATE_DIR/health/$iface.$family.demoted_at" 2>/dev/null || true
              printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.last_restore" 2>/dev/null || true
              printf '0\n' > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
              printf '0\n' > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
              echo "[network-health] $iface v$family restored metric=$expected" >&2
              return 0
            fi
            echo "[network-health] $iface v$family restore-pending" >&2
            return 1
          }

          probe_tcp() {
            family=$1
            iface=$2
            host=$3
            port=$4
            if [ "$family" = "4" ]; then
              url="http://$host:$port/"
            else
              url="http://[$host]:$port/"
            fi
            tc=$(curl --interface "$iface" --connect-timeout "$HEALTH_TIMEOUT" --max-time "$HEALTH_TIMEOUT" --silent --output /dev/null --write-out '%{time_connect}' "$url" 2>/dev/null || true)
            case "$tc" in
              ""|"0"|"0.000000") return 1 ;;
              *) return 0 ;;
            esac
          }

          upstream_probe_any() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              targets="$UPSTREAM_V4"
            else
              targets="$UPSTREAM_V6"
            fi
            [ -n "$targets" ] || return 1
            set -- $targets
            while [ "$#" -ge 2 ]; do
              host=$1
              port=$2
              shift 2
              if probe_tcp "$family" "$iface" "$host" "$port"; then
                return 0
              fi
            done
            return 1
          }

          probe_gateway_neighbor() {
            family=$1
            iface=$2
            gw=$3
            [ -n "$gw" ] || return 1
            neigh=$(ip -"$family" neigh get "$gw" dev "$iface" 2>/dev/null || true)
            printf '%s\n' "$neigh" | grep -q 'lladdr' || return 1
            if printf '%s\n' "$neigh" | grep -Eq 'FAILED|INCOMPLETE'; then return 1; fi
            return 0
          }

          managed_ifaces() {
            for p in "$SYSFS_ROOT"/class/net/*; do
              [ -e "$p" ] || [ -L "$p" ] || continue
              iface=$(basename "$p")
              [ "$iface" = "lo" ] && continue
              managed_iface "$iface" || continue
              printf '%s\n' "$iface"
            done
          }

          iface_effective_metric() {
            family=$1
            iface=$2
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 1
            min=""
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              m=$(route_metric_of "$line")
              if [ -z "$min" ] || [ "$m" -lt "$min" ]; then min=$m; fi
            done <<NETROUTES
          $lines
          NETROUTES
            [ -n "$min" ] || return 1
            printf '%s' "$min"
          }

          preferred_iface() {
            family=$1
            best=""
            best_metric=""
            for iface in $(managed_ifaces); do
              iface_carrier_up "$iface" || continue
              m=$(iface_effective_metric "$family" "$iface" 2>/dev/null || true)
              [ -n "$m" ] || continue
              if [ -z "$best_metric" ] || [ "$m" -lt "$best_metric" ]; then
                best=$iface
                best_metric=$m
              fi
            done
            printf '%s' "$best"
          }

          has_healthy_alternate() {
            family=$1
            iface=$2
            for other in $(managed_ifaces); do
              [ "$other" = "$iface" ] && continue
              if is_demoted "$family" "$other"; then continue; fi
              if [ "$(cat "$STATE_DIR/health/$other.$family.probe" 2>/dev/null || true)" = "ok" ] \
                && [ -n "$(default_routes "$family" "$other")" ]; then
                return 0
              fi
            done
            return 1
          }

          probe_path() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            managed_iface "$iface" || return 0
            pfile="$STATE_DIR/health/$iface.$family.probe"
            if ! iface_carrier_up "$iface"; then
              printf 'skip\n' > "$pfile" 2>/dev/null || true
              return 0
            fi
            if is_demoted "$family" "$iface"; then
              maintain_demoted "$family" "$iface" || true
            else
              reconcile_route "$family" "$iface" "$now" || true
            fi
            if ! family_active "$family" "$iface"; then
              printf 'skip\n' > "$pfile" 2>/dev/null || true
              return 0
            fi
            lines=$(default_routes "$family" "$iface")
            if [ -z "$lines" ]; then
              printf 'fail\n' > "$pfile" 2>/dev/null || true
              return 0
            fi
            first=$(printf '%s\n' "$lines" | head -n1)
            gw=$(route_gw_of "$first")
            if [ -n "$gw" ]; then
              printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true
            else
              gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            fi
            upstream_ok=0
            if upstream_probe_any "$family" "$iface"; then upstream_ok=1; fi
            gateway_ok=0
            if [ "$upstream_ok" -eq 1 ]; then
              gateway_ok=1
            elif probe_gateway_neighbor "$family" "$iface" "$gw"; then
              gateway_ok=1
            fi
            result=fail
            if [ "$gateway_ok" -eq 1 ] && [ "$upstream_ok" -eq 1 ]; then result=ok; fi
            old=$(cat "$pfile" 2>/dev/null || true)
            printf '%s\n' "$result" > "$pfile" 2>/dev/null || true
            if [ "$old" != "$result" ]; then
              echo "[network-health] $iface v$family probe=$result gateway=$gateway_ok upstream=$upstream_ok" >&2
            fi
          }

          dns_probe() {
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            if timeout "$HEALTH_TIMEOUT" getent ahostsv4 "$DNS_PROBE_NAME" >/dev/null 2>&1; then
              result=ok
            else
              result=fail
            fi
            f="$STATE_DIR/health/dns.probe"
            old=$(cat "$f" 2>/dev/null || true)
            printf '%s\n' "$result" > "$f" 2>/dev/null || true
            if [ "$old" != "$result" ]; then
              echo "[network-health] dns probe=$result name=$DNS_PROBE_NAME" >&2
            fi
          }

          apply_health() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            managed_iface "$iface" || return 0
            result=$(cat "$STATE_DIR/health/$iface.$family.probe" 2>/dev/null || true)
            fail=$(read_num "$STATE_DIR/health/$iface.$family.fail" 0)
            okn=$(read_num "$STATE_DIR/health/$iface.$family.ok" 0)
            if [ "$result" = "ok" ]; then
              fail=0
              okn=$((okn + 1))
              if [ "$okn" -gt "$OK_THRESHOLD" ]; then okn=$OK_THRESHOLD; fi
              if is_demoted "$family" "$iface"; then
                if [ "$okn" -ge "$OK_THRESHOLD" ]; then
                  restore_path "$family" "$iface" "$now" || true
                fi
              fi
              printf '%s\n' "$fail" > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
              printf '%s\n' "$okn" > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
              return 0
            fi
            if [ "$result" = "fail" ]; then
              okn=0
              fail=$((fail + 1))
              printf '%s\n' "$fail" > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
              printf '%s\n' "$okn" > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
              if is_demoted "$family" "$iface"; then
                maintain_demoted "$family" "$iface" || true
                return 0
              fi
              if [ "$fail" -lt "$FAIL_THRESHOLD" ]; then return 0; fi
              pref=$(preferred_iface "$family")
              if [ "$pref" != "$iface" ]; then return 0; fi
              if ! has_healthy_alternate "$family" "$iface"; then
                echo "[network-health] $iface v$family fail-no-healthy-alternate" >&2
                return 0
              fi
              demote_path "$family" "$iface" "$now" || true
              return 0
            fi
            printf '0\n' > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
            printf '0\n' > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
            return 0
          }

          health_sweep() {
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            ifaces=$(managed_ifaces)
            [ -n "$ifaces" ] || return 0
            now=$(date +%s)
            dns_probe
            for family in 4 6; do
              for iface in $ifaces; do
                probe_path "$family" "$iface" "$now"
              done
              for iface in $ifaces; do
                apply_health "$family" "$iface" "$now"
              done
            done
          }

          internet_healthy() {
            if [ "$HEALTH_ENABLE" = "1" ]; then
              for iface in $(managed_ifaces); do
                [ "$(cat "$STATE_DIR/health/$iface.4.probe" 2>/dev/null || true)" = "ok" ] && return 0
                [ "$(cat "$STATE_DIR/health/$iface.6.probe" 2>/dev/null || true)" = "ok" ] && return 0
              done
              return 1
            fi
            for p in "$SYSFS_ROOT"/class/net/*; do
              [ -e "$p" ] || [ -L "$p" ] || continue
              iface=$(basename "$p")
              is_wireless "$iface" || continue
              if is_connected "$(wpa_status "$iface")"; then return 0; fi
            done
            return 1
          }

          watch_sweep() {
            while :; do
              any_wireless=0
              for p in "$SYSFS_ROOT"/class/net/*; do
                [ -e "$p" ] || [ -L "$p" ] || continue
                iface=$(basename "$p")
                is_wireless "$iface" || continue
                any_wireless=1
                handle_iface "$iface"
              done
              # Kein WLAN-Adapter (mehr) vorhanden: sofort beenden, kein Dauerlauf.
              [ "$any_wireless" -eq 1 ] || return 0
              health_sweep
              internet_healthy && return 0
              sleep "$WATCH_INTERVAL_SECONDS"
            done
          }

          stage1() {
            iface=$1
            status=$2
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            echo "[wlan-recovery] $iface attempt-action=stage1"
            ip link set "$iface" up 2>/dev/null || true
            if ! echo "$status" | grep -q '^wpa_state='; then
              echo "[wlan-recovery] $iface no wpa state/control socket; restarting wpa_supplicant" >&2
              systemctl restart wpa_supplicant.service 2>/dev/null || true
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
              systemctl restart wpa_supplicant.service 2>/dev/null || true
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
            if is_connected "$status"; then
              if [ -f "$STATE_LAST" ] || [ -f "$STATE_COUNT" ] || [ -f "$STATE_DIR/$iface.diag" ] || [ -f "$STATE_DIR/$iface.transient" ]; then
                echo "[wlan-recovery] $iface healthy; clearing recovery state"
                clear_state "$iface"
              fi
              return 0
            fi
            if is_transient "$status"; then
              transient_state=$(echo "$status" | grep '^wpa_state=' | cut -d= -f2 | head -n1)
              mkdir -p "$STATE_DIR" 2>/dev/null || return 0
              tnow=$(date +%s)
              transient_file="$STATE_DIR/$iface.transient"
              prev=$(cat "$transient_file" 2>/dev/null || true)
              prev_state=''${prev%% *}
              prev_since=''${prev##* }
              case "$prev_since" in ""|*[!0-9]*) prev_since=0 ;; esac
              if [ "$prev_state" != "$transient_state" ] || [ "$prev_since" -eq 0 ]; then
                printf '%s %s\n' "$transient_state" "$tnow" > "$transient_file" 2>/dev/null || true
                return 0
              fi
              if [ $((tnow - prev_since)) -lt 45 ]; then
                return 0
              fi
            else
              rm -f "$STATE_DIR/$iface.transient" 2>/dev/null || true
            fi
            mkdir -p "$STATE_DIR" 2>/dev/null || return 0
            prev_diag=""
            if [ -f "$STATE_DIR/$iface.diag" ]; then
              prev_diag=$(cat "$STATE_DIR/$iface.diag" 2>/dev/null || true)
            fi
            diagnose_iface "$iface" "$status"
            set_diag "$iface" "$DIAG"
            if [ "$DIAG" = "supplicant-inactive" ]; then
              echo "[wlan-recovery] $iface supplicant inactive; starting wpa_supplicant" >&2
              systemctl start wpa_supplicant.service 2>/dev/null || true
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
            # Supprimierte Diagnosen duerfen keinen alten Eskalationszaehler
            # in einen spaeteren echten Recovery-Fall tragen.
            if [ "$suppressed" -eq 0 ] && is_escalation_suppressed "$prev_diag"; then
              last=0
              count=0
            fi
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
            --health)
              health_sweep
              ;;
            --watch)
              watch_sweep
              ;;
            --sweep)
              for p in "$SYSFS_ROOT"/class/net/*; do
                [ -e "$p" ] || [ -L "$p" ] || continue
                iface=$(basename "$p")
                handle_iface "$iface"
              done
              health_sweep
              ;;
            *)
              iface="''${IFACE:-''${1:-}}"
              [ -n "$iface" ] || exit 0
              handle_iface "$iface"
              health_sweep
              ;;
          esac
        '';
        resetScript = ''
          #!/bin/sh
          # networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
          IFACE="''${IFACE:-''${1:-}}"
          [ -n "$IFACE" ] || exit 0
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          [ -e "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
          if [ -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/device" ]; then
            ${recoveryScript} "$IFACE" || true
            ${pkgs.systemd}/bin/systemctl --no-block start medinix-wlan-recovery.service >/dev/null 2>&1 || true
          fi
          exit 0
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
          [ -e "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
          is_wlan=0
          if [ -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ]; then
            is_wlan=1
          fi
          if [ "$is_wlan" = "1" ]; then
            RUN_ROOT="''${MEDINIX_RUN_DIR:-/run}"
            rm -f "$RUN_ROOT/wlan-recovery/$IFACE.last" "$RUN_ROOT/wlan-recovery/$IFACE.count" "$RUN_ROOT/wlan-recovery/$IFACE.diag" "$RUN_ROOT/wlan-recovery/$IFACE.transient" 2>/dev/null || true
            iw dev "$IFACE" set power_save off 2>/dev/null || true
          elif [ ! -e "$SYSFS_ROOT/class/net/$IFACE/device" ]; then
            exit 0
          fi
          ${recoveryScript} --health || true
          ${pkgs.systemd}/bin/systemctl --no-block start medinix-wlan-recovery.service >/dev/null 2>&1 || true
        '';
        resumeCommands = ''
          for p in /sys/class/net/*; do
            [ -d "$p/wireless" ] || [ -e "$p/phy80211" ] || continue
            iface=$(${pkgs.coreutils}/bin/basename "$p")
            ${pkgs.iw}/bin/iw dev "$iface" set power_save off || true
            ${pkgs.iproute2}/bin/ip link set "$iface" up || true
            ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" bssid_ignore clear || true
            ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" reassociate || true
          done
          ${pkgs.systemd}/bin/systemctl --no-block start medinix-wlan-recovery.service || true
        '';
      in
      {
        services.udev.extraRules = lib.mkAfter ''
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iw}/bin/iw dev %k set power_save off"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iproute2}/bin/ip link set %k up"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="/run/current-system/systemd/bin/systemctl --no-block restart wpa_supplicant.service"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="/run/current-system/systemd/bin/systemctl --no-block start medinix-wlan-recovery.service"
        '';

        systemd.tmpfiles.rules = [
          "d /run/wpa_supplicant 0755 wpa_supplicant wpa_supplicant -"
          "d /run/wpa_supplicant/client 2770 root wpa_supplicant -"
        ];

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
            Type = "simple";
            ExecStart = "${recoveryScript} --watch";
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

        # Kein periodischer Recovery-Timer: Ereignisse (udev, networkd-dispatcher,
        # Resume) starten den Dienst; --watch prueft nur bei fehlendem Internet
        # und vorhandenem WLAN-Adapter einmal pro Minute, bis es wieder geht.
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
        lanNet = config.systemd.network.networks."10-lan-hotplug" or { };
        wlanNet = config.systemd.network.networks."20-wlan-hotplug" or { };
        lanDhcp = (lanNet.networkConfig.DHCP or "no") == "yes";
        wlanDhcp = (wlanNet.networkConfig.DHCP or "no") == "yes";
        lanRoutes = lanNet.routes or [ ];
        lanStaticDefaultRoutes = lib.filter (r: (r.Destination or "") == "0.0.0.0/0") lanRoutes;
        lanStaticMetric =
          if lanStaticDefaultRoutes != [ ] then
            let
              route = lib.head lanStaticDefaultRoutes;
            in
            route.Metric or 1024
          else
            1024;
        lanMetric = if lanDhcp then lanNet.dhcpV4Config.RouteMetric or 1024 else lanStaticMetric;
        wlanMetric = wlanNet.dhcpV4Config.RouteMetric or 1024;
        lanHasDefault = lanDhcp || (cfg.host.networkMode == "static" && cfg.host.lanGateway != null);
        lanV6Metric = lanNet.ipv6AcceptRAConfig.RouteMetric or 1024;
        wlanV6Metric = wlanNet.ipv6AcceptRAConfig.RouteMetric or 1024;
        lanIPv6RA = lanNet.networkConfig.IPv6AcceptRA or false;
        wlanIPv6RA = wlanNet.networkConfig.IPv6AcceptRA or false;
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
        wirelessSecretsFile = config.networking.wireless.secretsFile or null;
        wirelessSecretsFileOk = wirelessSecretsFile != null && toString wirelessSecretsFile != "";
        wirelessInterfacesEmpty = (config.networking.wireless.interfaces or [ ]) == [ ];
        wirelessNetworksOk = lib.all (
          name:
          let
            net = wirelessNetworks.${name};
            ssid = net.ssid or name;
            psk = net.psk or null;
            pskRaw = net.pskRaw or null;
            ssidOk = ssid != null && toString ssid != "";
            pskOk = (psk != null && toString psk != "") || (pskRaw != null && toString pskRaw != "");
          in
          name != "" && ssidOk && pskOk
        ) (lib.attrNames wirelessNetworks);
        wlanConfigured = wirelessEnabled && wirelessNetworks != { };
        dispatcherRules = config.services.networkd-dispatcher.rules or { };
        recoveryRule = dispatcherRules."wlan-reset" or null;
        healthyRule = dispatcherRules."wlan-healthy" or null;
        resetRuleStates = (dispatcherRules."wlan-reset" or { }).onState or [ ];
        healthyRuleStates = (dispatcherRules."wlan-healthy" or { }).onState or [ ];
        wpaSvcPresent = builtins.hasAttr "wpa_supplicant" (config.systemd.services or { });
        wlanNetPresent = builtins.hasAttr "20-wlan-hotplug" (config.systemd.network.networks or { });
        wlanMatch = wlanNet.matchConfig or { };
        wlanNetCfg = wlanNet.networkConfig or { };
        wlanLinkCfg = wlanNet.linkConfig or { };
        recoverySvcPresent = builtins.hasAttr "medinix-wlan-recovery" (config.systemd.services or { });
        recoveryTimerPresent = builtins.hasAttr "medinix-wlan-recovery" (config.systemd.timers or { });
        recoverySvc = (config.systemd.services or { }).medinix-wlan-recovery or { };
        recoverySvcCaps = recoverySvc.serviceConfig.CapabilityBoundingSet or [ ];
        recoveryExecStart = toString (recoverySvc.serviceConfig.ExecStart or "");
        udevWlanLines = lib.filter (
          line: lib.hasInfix "SUBSYSTEM==\"net\"" line && lib.hasInfix "ENV{DEVTYPE}==\"wlan\"" line
        ) (lib.splitString "\n" config.services.udev.extraRules);
        udevHasTryRestart = lib.any (
          line: lib.hasInfix "try-restart wpa_supplicant.service" line
        ) udevWlanLines;
        usbWifiLinkPresent = builtins.hasAttr "10-usb-wifi" (config.systemd.network.links or { });
        health = cfg.network.wlanRecovery.health;
        probeTargetsOk =
          targets:
          lib.length targets >= 2
          && lib.length (lib.unique (map (t: t.host) targets)) == lib.length targets
          && lib.all (t: t.host != "" && t.port > 0) targets;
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
              assertion =
                if lanHasDefault then lanMetric > 0 && wlanMetric > 0 && lanMetric < wlanMetric else wlanMetric > 0;
              message = "[mediNix/network] Ethernet muss bevorzugt sein: Ethernet-Routenmetrik (${toString lanMetric}) < WLAN-Fallback-Metrik (${toString wlanMetric}) (LAN-DHCP=${lib.boolToString lanDhcp}, WLAN-DHCP=${lib.boolToString wlanDhcp}).";
            }
            {
              assertion =
                if lanIPv6RA && wlanIPv6RA then
                  lanV6Metric > 0 && wlanV6Metric > 0 && lanV6Metric < wlanV6Metric
                else
                  true;
              message = "[mediNix/network] Ethernet muss auch fuer IPv6-Router-Advertisement bevorzugt sein: LAN-RA-Metrik (${toString lanV6Metric}) < WLAN-RA-Metrik (${toString wlanV6Metric}).";
            }
            {
              assertion =
                (lanNet.networkConfig.DNSDefaultRoute or null) == false
                && (wlanNet.networkConfig.DNSDefaultRoute or null) == false;
              message = "[mediNix/network] DNSDefaultRoute muss auf LAN/WLAN-Hotplug false sein (globale DNS-Aufloesung, kein linkgebundenes DNS-Default-Routing).";
            }
            {
              assertion =
                (lanNet.dhcpV4Config.UseDNS or false) == false
                && (wlanNet.dhcpV4Config.UseDNS or false) == false
                && (lanNet.dhcpV6Config.UseDNS or false) == false
                && (wlanNet.dhcpV6Config.UseDNS or false) == false
                && (lanNet.ipv6AcceptRAConfig.UseDNS or false) == false
                && (wlanNet.ipv6AcceptRAConfig.UseDNS or false) == false;
              message = "[mediNix/network] DHCP/RA darf kein DNS uebernehmen (UseDNS=false; DNS nur ueber systemd-resolved/DoT bzw. Blocky).";
            }
            {
              assertion =
                (!lanDhcp || (lanNet.dhcpV4Config.SendRelease or null) == false)
                && (!wlanDhcp || (wlanNet.dhcpV4Config.SendRelease or null) == false);
              message = "[mediNix/network] DHCP-Lease darf bei Link-Flap nicht freigegeben werden (SendRelease=false auf LAN und WLAN).";
            }
            {
              assertion =
                (lanNet.linkConfig.ActivationPolicy or "") == "up"
                && (wlanNet.linkConfig.ActivationPolicy or "") == "up"
                && (lanNet.linkConfig.RequiredForOnline or "") == "no"
                && (wlanNet.linkConfig.RequiredForOnline or "") == "no";
              message = "[mediNix/network] Hotplug-Links muessen ActivationPolicy=up und RequiredForOnline=no setzen (automatischer Link-Up, kein Boot-Block).";
            }
            {
              assertion = wlanDhcp;
              message = "[mediNix/network] WLAN-Hotplug muss DHCP=yes konfigurieren.";
            }
            {
              assertion = allowlistOk lanNet && allowlistOk wlanNet;
              message = "[mediNix/network] Konfigurierte DHCP-Allowlist darf nicht ueberschrieben werden (Host=[${lib.concatStringsSep ", " allowedDhcp}], LAN=[${lib.concatStringsSep ", " lanAllowlist}], WLAN=[${lib.concatStringsSep ", " wlanAllowlist}]).";
            }
            {
              assertion = config.systemd.network.enable or false;
              message = "[mediNix/network] Generisches Hotplug erfordert systemd-networkd (systemd.network.enable = true).";
            }
            {
              assertion =
                !(config.networking.wireless.enable or false)
                || (config.networking.wireless.autoDetectInterfaces or true);
              message = "[mediNix/network] WLAN-Hotplug erfordert automatische Interface-Erkennung (networking.wireless.autoDetectInterfaces = true).";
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
              assertion = recoverySvcPresent && recoveryExecStart != "" && !recoveryTimerPresent;
              message = "[mediNix/network] WLAN-Recovery muss ereignisgetriggert als Dienst ohne Dauertimer laufen (kein systemd.timers.medinix-wlan-recovery; Start nur per udev/networkd-dispatcher/Resume; bei fehlendem Internet 60-s-Watch nur mit WLAN-Adapter). Fix: Timer nicht einfuehren.";
            }
            {
              assertion = !(lib.hasInfix "KERNEL==\"wl" config.services.udev.extraRules);
              message = "[mediNix/network] Wireless-udev-Regel darf kein Interface-Namenspraefix (wl*) verwenden.";
            }
            {
              assertion =
                lib.hasInfix "ENV{DEVTYPE}==\"wlan\"" config.services.udev.extraRules
                && lib.hasInfix "iw dev %k set power_save off" config.services.udev.extraRules
                && lib.hasInfix "ip link set %k up" config.services.udev.extraRules
                && lib.hasInfix "restart wpa_supplicant.service" config.services.udev.extraRules
                && lib.hasInfix "start medinix-wlan-recovery.service" config.services.udev.extraRules
                && !(lib.hasInfix "ATTR{address}" config.services.udev.extraRules)
                && !(lib.hasInfix "ATTRS{address}" config.services.udev.extraRules);
              message = "[mediNix/network] Wireless-udev-Regel muss generisch ueber DEVTYPE==wlan mit %k matchen (kein MAC-/Interface-Pin), Power-Save aus/Link-Up setzen, wpa_supplicant neu starten und die begrenzte Recovery anstossen.";
            }
            {
              assertion =
                wpaSvcPresent
                && (config.systemd.services.wpa_supplicant.serviceConfig.Restart or "") == "always"
                && (config.systemd.services.wpa_supplicant.unitConfig.StartLimitIntervalSec or null) == 0
                && (config.systemd.services.wpa_supplicant.serviceConfig.RuntimeDirectoryPreserve or "") == "yes";
              message = "[mediNix/network] wpa_supplicant muss dauerhaft neu starten (Restart=always, StartLimitIntervalSec=0, RuntimeDirectoryPreserve=yes).";
            }
            {
              assertion = wlanConfigured;
              message = "[mediNix/network] WLAN-Recovery verlangt networking.wireless.enable = true und nichtleere networking.wireless.networks; sonst gibt es kein WLAN-Profil fuer den generischen Stick. Fix: WLAN-Zugang konfigurieren oder Recovery deaktivieren.";
            }
            {
              assertion = wirelessSecretsFileOk;
              message = "[mediNix/network] WLAN-Recovery braucht eine nichtleere secretsFile (networking.wireless.secretsFile), sonst fehlen PSK/Geheimnisse beim Reconnect. Fix: secretsFile setzen.";
            }
            {
              assertion = cfg.network.hotplug.enable;
              message = "[mediNix/network] WLAN-Recovery braucht generisches Hotplug (medinix.network.hotplug.enable = true); sonst fehlen 10-lan-/20-wlan-hotplug und die Metrik-/DHCP-Vertraege. Fix: Hotplug aktivieren oder Recovery deaktivieren.";
            }
            {
              assertion = config.systemd.network.enable or false;
              message = "[mediNix/network] WLAN-Recovery braucht systemd-networkd (systemd.network.enable = true), weil 20-wlan-hotplug und DHCP sonst nicht ausgefuehrt werden. Fix: systemd.network.enable = true setzen.";
            }
            {
              assertion = wpaSvcPresent;
              message = "[mediNix/network] WLAN-Recovery braucht die wpa_supplicant-Unit (networking.wireless.enable = true); ohne sie laeuft der udev-Restart ins Leere. Fix: Wireless aktivieren.";
            }
            {
              assertion = config.networking.wireless.autoDetectInterfaces or false;
              message = "[mediNix/network] WLAN-Recovery braucht autoDetectInterfaces (networking.wireless.autoDetectInterfaces = true), sonst wird kein wechselnder Stick erkannt. Fix: nicht ausschalten.";
            }
            {
              assertion = !(config.networking.wireless.userControlled or false);
              message = "[mediNix/network] WLAN-Recovery verbietet userControlled (networking.wireless.userControlled = false), weil dann wpa_supplicant/Interfaces nicht mehr vom deklarativen Root-Profil gesteuert werden. Fix: false lassen.";
            }
            {
              assertion =
                wlanNetPresent
                && (wlanMatch.Type or "") == "wlan"
                && !(wlanMatch ? Name)
                && (wlanNetCfg.DHCP or "") == "yes"
                && (wlanLinkCfg.ActivationPolicy or "") == "up"
                && (wlanLinkCfg.RequiredForOnline or "") == "no";
              message = "[mediNix/network] 20-wlan-hotplug muss generisch sein (Type=wlan, kein Name-Match, DHCP=yes, ActivationPolicy=up, RequiredForOnline=no); sonst greift der Hotplug-Vertrag nicht. Fix: Unit nicht ueberschreiben.";
            }
            {
              assertion =
                lib.hasInfix "--no-block restart wpa_supplicant.service" config.services.udev.extraRules
                && !udevHasTryRestart;
              message = "[mediNix/network] Die generische Wireless-udev-Regel muss --no-block restart wpa_supplicant.service nutzen und darf kein try-restart enthalten (sonst kein Neustart aus activating). Fix: Regel in 500-host-baseline beibehalten.";
            }
            {
              assertion =
                recoverySvcPresent
                && builtins.elem "CAP_NET_ADMIN" recoverySvcCaps
                && (recoverySvc.serviceConfig.Type or "") == "simple"
                && lib.hasInfix "--watch" recoveryExecStart
                && !recoveryTimerPresent;
              message = "[mediNix/network] WLAN-Recovery muss ereignisgetriggert mit Fault-Watch laufen (Type=simple, ExecStart --watch: bei fehlendem Internet 60-s-Pruefung nur solange ein WLAN-Adapter steckt), CAP_NET_ADMIN besitzen und darf keinen periodischen Timer haben. Fix: Service nicht entfernen, keinen Timer einfuehren.";
            }
            {
              assertion =
                resetRuleStates == [
                  "no-carrier"
                  "off"
                  "dormant"
                ]
                &&
                  healthyRuleStates == [
                    "routable"
                    "configured"
                  ];
              message = "[mediNix/network] networkd-dispatcher braucht wlan-reset onState [no-carrier, off, dormant] und wlan-healthy [routable, configured]; sonst greifen Reset/Healthy nicht. Fix: Regeln in 500-host-baseline beibehalten.";
            }
            {
              assertion = wirelessInterfacesEmpty;
              message = "[mediNix/network] WLAN-Recovery verbietet feste Interface-Listen (networking.wireless.interfaces muss leer sein); jeder USB-WLAN-Dongle in jedem Port wird ueber DEVTYPE=wlan/autoDetectInterfaces erkannt. Fix: interfaces nicht setzen.";
            }
            {
              assertion = wirelessNetworksOk;
              message = "[mediNix/network] Jedes WLAN-Profil braucht eine nichtleere SSID und einen WLAN-Schluessel (psk oder pskRaw, z. B. ext:-Referenz auf secretsFile); sonst kann wpa_supplicant nicht authentifizieren. Fix: SSID und Key in networking.wireless.networks konfigurieren.";
            }
            {
              assertion = !usbWifiLinkPresent;
              message = "[mediNix/network] WLAN-Recovery verbietet systemd.network.links.\"10-usb-wifi\" (MAC-/Link-Pin), weil der Stick generisch ueber DEVTYPE=wlan laufen muss. Fix: kein 10-usb-wifi-Link setzen.";
            }
            {
              assertion =
                !health.enable
                || (
                  probeTargetsOk health.upstreamTargetsV4
                  && probeTargetsOk health.upstreamTargetsV6
                  && health.dnsProbeName != ""
                );
              message = "[mediNix/network] Health-Probe erfordert mindestens zwei unabhaengige IPv4- und IPv6-TCP-Pruefziele und einen DNS-Diagnosenamen.";
            }
          ];
      }
    ))
  ];
}
