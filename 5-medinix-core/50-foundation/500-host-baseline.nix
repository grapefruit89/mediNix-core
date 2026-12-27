# ---
# id: "host-baseline"
# kind: module
# num: 500
# title: "Host Hygiene, Network & Systemd Journald Baseline"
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
  # Allgemeine Standardwerte (keine Host-Policy).
  loopbackV4 = "127.0.0.1";
  loopbackV6 = "::1";
  adminUid = 1000;
  chronyStateDir = "/var/lib/chrony";
  isLoopbackDns = s: s == loopbackV4 || s == loopbackV6;
  hasSni = s: lib.hasInfix "#" s && builtins.match ".*#.+" s != null;
  lanRouteMetric = 100;
  wlanRouteMetric = 600;
  timeFloorFile = "/var/lib/medinix/time-floor";
  persistPaths =
    let
      manifest = cfg.manifest or { };
      statePaths = lib.concatLists (
        lib.mapAttrsToList (
          _name: meta:
          lib.optional (
            (meta.enable or false) && (meta.stateDir or null) != null && (meta.persist or true)
          ) meta.stateDir
        ) manifest
      );
    in
    lib.unique (statePaths ++ (cfg.persist.extraPaths or [ ]) ++ [ cfg.secrets.secretsDir ]);
  persistServices = lib.attrNames (
    lib.filterAttrs (_name: meta: (meta.enable or false) && (meta.stateMode or "") == "stateful") (
      cfg.manifest or { }
    )
  );
  timeBootstrapScript = pkgs.writeShellScriptBin "mediNix-time-bootstrap" ''
    set -eu
    floor_file=${lib.escapeShellArg timeFloorFile}
    now="$(${pkgs.coreutils}/bin/date +%s)"
    floor=0
    if [ -r "$floor_file" ]; then
      floor="$(${pkgs.coreutils}/bin/cat "$floor_file" 2>/dev/null || true)"
      case "$floor" in ""|*[!0-9]*) floor=0 ;; esac
    fi
    action="''${1:-boot}"
    if [ "$action" = "boot" ] && [ "$floor" -gt "$now" ]; then
      ${pkgs.coreutils}/bin/date -u -s "@$floor"
      now="$floor"
    fi
    if [ "$action" = "save" ] || [ "$now" -gt "$floor" ]; then
      ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$floor_file")"
      ${pkgs.coreutils}/bin/printf '%s\n' "$now" > "$floor_file"
    fi
  '';
  timeGatePost = pkgs.writeShellScriptBin "mediNix-time-gate-post" ''
    set -eu
    if [ "''${SERVICE_RESULT:-}" != "success" ]; then
      ${pkgs.coreutils}/bin/mkdir -p /run/medinix
      printf 'LAN-Notbetrieb: time-sync.target nicht erreicht (%s)\n' "''${SERVICE_RESULT:-timeout}" > /run/medinix/lan-emergency
    fi
  '';
  policies = import ./503-policies.nix { inherit lib config; };
  # Einzige, eng begrenzte Klartext-DNS-Ausnahme: expliziter LAN-Resolver
  # fuer explizite Routing-Domains; alle anderen Links/Domains bleiben DoT.
  localDnsTlsMode = if cfg.network.localDns.enable then "no" else "yes";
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

  options.medinix.timeBootstrap.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Letzte bekannte Zeit als Untergrenze speichern und beim Boot setzen,
      bevor chrony/NTS startet (Issue #103). ACME wartet auf das Zeit-Gate;
      Caddy startet mit vorhandenem Zertifikat; Timeout = LAN-Notbetrieb mit
      Alarm; kein unauthentifizierter NTP-Fallback.
    '';
  };

  options.medinix.timeBootstrap.gateTimeoutSec = lib.mkOption {
    type = lib.types.int;
    default = 120;
    description = ''
      Zeitfenster fuer time-sync.target, bevor der LAN-Notbetrieb mit Alarm
      ausgeloest wird (Issue #103). Muss positiv sein.
    '';
  };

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
          && resolvedDns == [ loopbackV4 ];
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
              DNS = [ loopbackV4 ];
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
            ntsdumpdir ${chronyStateDir}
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
              (config.users.users.medinix.uid or adminUid) == adminUid
              && (config.users.users.medinix.hashedPassword or "!") == "!";
            message = "[mediNix/baseline] User medinix muss UID ${toString adminUid} und kein Passwort (hashedPassword=\"!\") haben.";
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
            uid = lib.mkDefault adminUid;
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

    (lib.mkIf (baselineActive && cfg.network.lanMesh.enable) (
      let
        credDir = "/run/credentials/wireguard-${cfg.network.lanMesh.interface}.service";
        peerCreds = lib.imap0 (i: p: {
          inherit p;
          credName = "wg-preshared-key-${toString i}";
        }) cfg.network.lanMesh.peers;
      in
      {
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
          peers = map (
            { p, credName }:
            {
              inherit (p) publicKey allowedIPs;
              presharedKeyFile = "${credDir}/${credName}";
            }
            // lib.optionalAttrs (p.endpoint != null) { inherit (p) endpoint; }
            // lib.optionalAttrs (p.persistentKeepalive != null) { inherit (p) persistentKeepalive; }
          ) peerCreds;
        }
        // builtins.listToAttrs [
          {
            name = "privateKeyFile";
            value = lib.concatStringsSep "/" [
              credDir
              "wg-private-key"
            ];
          }
        ];
        systemd.services."wireguard-${cfg.network.lanMesh.interface}".serviceConfig = {
          LoadCredentialEncrypted = [
            "wg-private-key:${cfg.network.lanMesh.privateKeyFile}"
          ]
          ++ lib.concatLists (
            map (
              { p, credName }:
              lib.optional (p.presharedKeyFile != null) "${credName}:${p.presharedKeyFile}"
            ) peerCreds
          );
        };
        networking.firewall.allowedUDPPorts = [ cfg.network.lanMesh.listenPort ];
        medinix.security.zones.extraLanInputRules = [
          "udp dport ${toString cfg.network.lanMesh.listenPort} counter accept"
        ];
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

      # Generischer WLAN-Namensschutz: systemd-udev behaelt den vom Kernel
      # vergebenen Geraetenamen (mit Index) statt auf wlp... umzubenennen.
      # networkd-dispatcher 2.2.4 cached sonst den Vor-Rename-Namen und ruft
      # fuer Hooks ein nicht mehr existierendes Interface auf ("iw <name> link"
      # -> CalledProcessError); wlan-healthy/player-network-ready feuern dann
      # nicht. Match nur nach Geraetetyp, kein MAC-/Port-/Interface-Pin.
      systemd.network.links."10-wlan-keep-kernel-name" = {
        matchConfig = {
          Type = "wlan";
        };
        linkConfig = {
          NamePolicy = [ "keep" ];
        };
      };

      # Generischer USB-Modeswitch fuer Sticks, die zunaechst als CD-ROM/Storage
      # erscheinen und dann in den WLAN-Modus wechseln. Kein Host-/Port-Pin und
      # keine geraetespezifische ID; nur die Standard-udev-Datenbank. Ein
      # defekter Stick mit spaeterem Reset-Loop wird dadurch nicht repariert,
      # aber die Initialerkennung bleibt generisch.
      hardware.usb-modeswitch.enable = lib.mkDefault true;

      # PCI-Ethernet-Runtime-PM sperren, damit Hotplug-Wakeups stabil bleiben.
      services.udev.extraRules = lib.mkAfter ''
        ACTION=="add", SUBSYSTEM=="pci", ATTR{class}=="0x020000", TEST=="power/control", ATTR{power/control}="on"
      '';

      # Natives NixOS-Wireless-Hotplug: keine festen interfaces, Auto-Detect an.
      networking.wireless.autoDetectInterfaces = lib.mkDefault true;
    })

    (lib.mkIf cfg.enable {
      # ── systemd-oomd: die Bruecke von Direktive zu Wirkung ───────────────
      # 50-foundation/503-policies.nix setzt pro Dienst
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
        wirelessNetworksOnlyCredentials = lib.all (
          name:
          let
            net = wirelessNetworks.${name};
          in
          (net.bssid or null) == null
          && (net.hidden or false) == false
          && (net.priority or null) == null
          && (net.auth or null) == null
          && (net.extraConfig or "") == ""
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
        wlanNameLink = (config.systemd.network.links or { })."10-wlan-keep-kernel-name" or { };
        wlanNameLinkMatch = wlanNameLink.matchConfig or { };
        wlanNameLinkCfg = wlanNameLink.linkConfig or { };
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
              assertion =
                !(lib.hasPrefix "/run/credentials/" (toString wirelessSecretsFile))
                || !(lib.any (p: lib.hasPrefix "/run/credentials/" (toString p)) (
                  config.systemd.services.wpa_supplicant.serviceConfig.BindReadOnlyPaths or [ ]
                ));
              message = "[mediNix/network] networking.wireless.secretsFile darf im Credential-Namespace (/run/credentials/<unit>/...) nicht zusaetzlich als BindReadOnlyPaths gebunden werden: die Quelle existiert im Host-Namespace nicht (systemd 226/NAMESPACE). Fix: 505 entfernt den Bind bei Credential-Pfaden; nicht wieder einfuehren.";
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
                wlanMatch == {
                  Type = "wlan";
                }
                && !(wlanNetCfg ? Address)
                && !(wlanNetCfg ? Addresses)
                && !(wlanNetCfg ? Gateway)
                && (wlanNet.routes or [ ]) == [ ]
                && (wlanNet.addresses or [ ]) == [ ];
              message = "[mediNix/network] 20-wlan-hotplug darf weder Name/MAC/Path/Driver/Property noch feste Address/Gateway/Routen kennen: nur Type=wlan + DHCP. Fix: Host-Pinning/Static-IP aus der WLAN-Konfiguration entfernen.";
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
              assertion = wirelessNetworksOnlyCredentials;
              message = "[mediNix/network] WLAN-Profile duerfen ausschliesslich SSID und Passwort enthalten (kein BSSID, hidden, priority, auth oder extraConfig). Fix: Zusatzfelder entfernen; Verbindung generisch per SSID+PSK/DHCP.";
            }
            {
              assertion = !usbWifiLinkPresent;
              message = "[mediNix/network] WLAN-Recovery verbietet systemd.network.links.\"10-usb-wifi\" (MAC-/Link-Pin), weil der Stick generisch ueber DEVTYPE=wlan laufen muss. Fix: kein 10-usb-wifi-Link setzen.";
            }
            {
              assertion =
                wlanNameLinkMatch == {
                  Type = "wlan";
                }
                && (wlanNameLinkMatch.Type or "") == "wlan"
                && !(wlanNameLinkMatch ? MACAddress)
                && !(wlanNameLinkMatch ? Name)
                && !(wlanNameLinkMatch ? OriginalName)
                && (wlanNameLinkCfg.NamePolicy or [ ]) == [ "keep" ];
              message = "[mediNix/network] systemd.network.links.\"10-wlan-keep-kernel-name\" muss generisch Type=wlan mit NamePolicy=keep bleiben (kein MAC-/Port-/Namens-Pin); sonst verliert networkd-dispatcher nach dem udev-Rename (Kernelname -> wlp...) das Interface und Hooks wie wlan-healthy/player-network-ready feuern nicht.";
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

    (lib.mkIf (baselineActive && cfg.persist.enable) {
      assertions = [
        {
          assertion = lib.all (p: builtins.isString p && lib.hasPrefix "/" p) persistPaths;
          message = "[mediNix/persist] Jeder Persistenz-Pfad muss absolut sein.";
        }
        {
          assertion = lib.all (p: !(lib.hasPrefix "/tmp" p) && !(lib.hasPrefix "/run" p)) persistPaths;
          message = "[mediNix/persist] Persistenz-Liste darf keine fluechtigen /tmp- oder /run-Pfade enthalten.";
        }
        {
          assertion = lib.all (p: builtins.isString p) persistServices;
          message = "[mediNix/persist] Dienstnamen muessen Strings sein.";
        }
      ];
      environment.etc."medinix/persist-paths.json".text = builtins.toJSON {
        wipe = false;
        paths = persistPaths;
        services = persistServices;
      };
    })

    (lib.mkIf (baselineActive && cfg.timeBootstrap.enable) {
      assertions = [
        {
          assertion = cfg.timeBootstrap.gateTimeoutSec > 0;
          message = "[mediNix/timeBootstrap] gateTimeoutSec muss positiv sein (#103).";
        }
      ];
      systemd.services.mediNix-time-bootstrap = {
        description = "mediNix Zeit-Bootstrap: letzte bekannte Zeit als Untergrenze setzen";
        wantedBy = [ "sysinit.target" ];
        after = [ "local-fs.target" ];
        before = [
          "chronyd.service"
          "time-sync.target"
        ];
        serviceConfig = policies.base // {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${timeBootstrapScript}/bin/mediNix-time-bootstrap boot";
          ExecStop = "${timeBootstrapScript}/bin/mediNix-time-bootstrap save";
          PrivateUsers = false;
          ProtectClock = false;
          CapabilityBoundingSet = [ "CAP_SYS_TIME" ];
          AmbientCapabilities = [ "CAP_SYS_TIME" ];
          StateDirectory = "medinix";
          MemoryDenyWriteExecute = true;
          PrivateDevices = true;
        };
      };
      systemd.services.mediNix-time-gate = {
        description = "mediNix Zeit-Gate: systemd warten auf Zeitsync, Timeout = LAN-Notbetrieb + Alarm";
        wantedBy = [ "multi-user.target" ];
        after = [
          "mediNix-time-bootstrap.service"
          "local-fs.target"
          "network-online.target"
        ];
        wants = [
          "time-sync.target"
          "network-online.target"
        ];
        unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = policies.base // {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.systemd}/lib/systemd/systemd-time-wait-sync";
          TimeoutStartSec = cfg.timeBootstrap.gateTimeoutSec;
          ExecStopPost = lib.getExe timeGatePost;
          PrivateUsers = false;
          RuntimeDirectory = "medinix";
          MemoryDenyWriteExecute = true;
          PrivateDevices = true;
        };
      };
    })
  ];
}
