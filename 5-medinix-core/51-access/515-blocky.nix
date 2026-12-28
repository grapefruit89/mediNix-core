# ---
# id: "blocky"
# kind: module
# num: 515
# title: "Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi)"
# status: "active"
# anchors: ["separation-of-concerns", "least-privilege", "defense-in-depth", "poka-yoke"]
# upstream: "github:0xERR0R/blocky"
# changelog: "https://github.com/0xERR0R/blocky/releases"
# version_source: "nixpkgs"
# provides: ["blocky"]
# requires: ["framework", "ingress-access", "service-factory"]
# package: "blocky"
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  active = cfg.enable && (cfg.blocky.enable or true);

  # Chameleon wie in 511-caddy: mediNix entscheidet, ob es den DNS-Listener
  # BESITZT oder sich an einen bereits laufenden Blocky ANHAENGT. Der Host
  # sagt das ueber `medinix.blocky.mode`. Auto-Erkennung ueber
  # `services.blocky.enable` waere hier eine Rekursion, weil mediNix diese
  # Option selbst setzt - anders als Caddy, wo 511 `services.caddy.enable`
  # nie schreibt.
  #
  #   "managed"  = mediNix besitzt Blocky: Port, Upstreams, Blocklisten.
  #   "external" = Der Host betreibt Blocky bereits. mediNix fasst weder
  #                `enable` noch `ports` an, haengt customDNS an und setzt
  #                additiv die systemd-Haertung SystemCallErrorNumber=EPERM.
  managed = active && cfg.blocky.mode == "managed";
  external = active && cfg.blocky.mode == "external";

  meta = config.medinix.manifest.blocky;
  ia = import ../lib/ingress-access.nix { inherit lib; };
  targetIp = cfg.host.lanIp or meta.ip;

  # Jeder aktive, exponierte Dienst bekommt explizite Records aus derselben
  # Routenquelle wie Caddy/DDNS/Landingpage:
  #   <dienst>.lan und (bei gesetzter Host-Domain) <dienst>.<domain> + Alias
  # Keine Basis-Mappings "lan"/"<domain>" mehr: Blockys customDNS wuerde diese
  # als Wildcard fuer ALLE Subdomains beantworten (inkl. Tippfehler und
  # abgeschalteter Dienste). splitHorizon = false liefert keine generierten
  # Service-Records.
  manifest = config.medinix.manifest or { };
  routes = ia.routesOf cfg manifest;
  routeHosts = lib.unique (lib.concatMap (r: r.hosts) (lib.attrValues routes));
  landingLanHost = lib.optional (cfg.ingress.enable && cfg.ingress.landing.enable) "dashboard.lan";
  serviceHosts = lib.unique (routeHosts ++ landingLanHost);

  generatedMapping =
    if cfg.ingress.splitHorizon then
      lib.listToAttrs (map (host: lib.nameValuePair host targetIp) serviceHosts)
    else
      { };

  localRecordNames = lib.attrNames cfg.blocky.localRecords;
  mappingCollisions = lib.intersectLists (lib.attrNames generatedMapping) localRecordNames;

  # localRecords werden ergaenzt, duerfen generierte Namen aber nicht still
  # ueberschreiben (Assertion unten).
  customMapping = generatedMapping // cfg.blocky.localRecords;

  customDnsSettings = {
    customTTL = "5m";
    filterUnmappedTypes = true;
    mapping = customMapping;
  };

  # #168: Hagezi-Listen auf immutable Commit gepinnt (kein @latest).
  # Update = Pin bewusst anheben + CI; Fallback: Blocky-Download-Cache
  # (loading.downloads.cachePath) behaelt letzte bekannte Liste, Refresh
  # 24h; Abruf-/Hash-Fehler darf keine stille leere Liste erzeugen
  # (Assertion unten gegen @latest, loading.strategy = "fast").
  # Luigi 2026-12-27: gambling/popupads/leere ads-Gruppe entfernt.
  hageziPin = "e3ecf06ea1f0fb55d552796dcfc1ac38c73a4bef";
  # #168: phishing.army hat keine immutable URL (taegliche
  # Neuveroeffentlichung, Expires 4h). Ein fetchurl-Hash-Pin auf die
  # bewegliche URL macht jede CI nach dem naechsten Upstream-Lauf rot
  # (hash mismatch, #214-Folge). Deshalb eingecheckter Snapshot:
  # phishing-army-extended.txt, Stand Manifest generated_at
  # 2026-12-28T17:00:53Z, 147135 Eintraege, 3193801 Bytes,
  # sha256 42074b92af2618fb224bd3fa32f19605b53428c25542ed4467ee635e5069de59.
  # Fallback: Snapshot bleibt letzte bekannte Liste, kein Laufzeit-
  # Abruf, keine stille leere Liste; fehlende Datei bricht die Eval,
  # Hash-Drift macht tools/tests/test_ingress_hardening.py rot.
  # Update-Weg (bewusster PR, nie automatisch): Manifest laden
  # (phishing.army/download/phishing-army-manifest.json), Datei laden,
  # sha256 gegen Manifest pruefen, Snapshot ersetzen, Stand-Zeilen
  # hier und Hash im Test aktualisieren, verify + CI gruen.
  phishingList = ./phishing-army-extended.txt;
  defaultDenylists = {
    threats = [
      "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/wildcard/tif.mini.txt"
      "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/wildcard/fake.txt"
    ];
    phishing = [
      "${phishingList}"
    ];
    ads_hagezi_light = [
      "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@${hageziPin}/wildcard/light.txt"
    ];
  };

  effectiveDenylists = defaultDenylists // cfg.blocky.denylists;
in
{
  options.medinix.blocky = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Blocky Split-DNS für LAN (ersetzt mDNS/Avahi).";
    };
    localRecords = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        "jellyfin.example.com" = "192.0.2.10";
      };
      description = ''
        Zusaetzliche lokale DNS-A-Records (FQDN -> IPv4) fuer Split-DNS,
        z. B. Dienste, die auf einem anderen LAN-Host liegen. Wird mit dem
        generierten expliziten Service-Mapping zusammengefuehrt; eine
        Kollision mit einem generierten Namen bricht den Build (fail-closed).
      '';
    };
    mode = lib.mkOption {
      type = lib.types.enum [
        "managed"
        "external"
      ];
      default = "managed";
      description = ''
        Wer besitzt den DNS-Listener?

        "managed"  = mediNix konfiguriert Blocky vollstaendig (enable,
                     ports.dns = 0.0.0.0:53, Upstreams, Blocklisten).
        "external" = Ein Host-Blocky laeuft bereits (eigener Port, eigene
                     Upstreams, eigene Blocklisten). mediNix setzt weder
                     `enable` noch `ports` und haengt `customDNS` an - ein
                     Attrset, das sich Schluessel fuer Schluessel mergen
                     laesst. Zusaetzlich setzt mediNix die systemd-Haertung
                     `SystemCallErrorNumber = "EPERM"` als mkDefault; die
                     Blocky-Konfiguration des Hosts bleibt sonst unberuehrt.

        Auto-Erkennung gibt es bewusst nicht: mediNix setzt
        `services.blocky.enable` selbst, ein Test darauf waere eine Rekursion.
      '';
    };
    allowlistFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/etc/blocky/allowlist-ads.txt";
      description = ''
        Optionaler Host-Pfad zu einer Allowlist, die Blocky zusaetzlich zu den
        Denylists ausliefert (Gruppe "ads"). Bewusst `str` und nicht `path`:
        ein `path` muesste schon zur Evaluierungszeit existieren und wuerde
        `nix eval` auf einem fremden Rechner ohne die Datei brechen.

        Die Datei bleibt Eigentum des Hosts und wird zur Laufzeit editierbar
        gehalten - deshalb ist `/nix/store` als Ziel verboten (Assertion).
        Der Dienst bekommt sie als ReadOnlyPaths; ohne Eintrag bleibt
        ProtectHome des `network`-Profils unangetastet.
      '';
    };

    listenAddresses = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "0.0.0.0:53" ];
      description = ''
        DNS-Listener-Adressen im managed-Modus (Blocky `ports.dns`).
        Beispiel fuer Split-DNS nur lokal + LAN: [ "127.0.0.1:53" "<lanIp>:53" ].
      '';
    };

    upstreams = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "tcp-tls:1.1.1.1:853"
        "tcp-tls:1.0.0.1:853"
      ];
      description = "DoT-Upstreams der Default-Gruppe im managed-Modus.";
    };

    denylists = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      default = defaultDenylists;
      description = ''
        Blocky-Denylists je Gruppe (Domain-, Dateipfad- oder URL-Eintraege).
        Hosts koennen einzelne Gruppen ergaenzen; die Basisgruppen kommen aus 515.
      '';
    };

    allowlists = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      default = { };
      description = "Blocky-Allowlists je Gruppe (Domain-, Dateipfad- oder URL-Eintraege).";
    };

    caching = {
      exclude = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "/^example\\.com$/" ];
        description = "Blocky-Caching-Ausschlussmuster.";
      };
      minTime = lib.mkOption {
        type = lib.types.str;
        default = "5m";
        description = "Minimale Cache-Dauer.";
      };
      maxTime = lib.mkOption {
        type = lib.types.str;
        default = "30m";
        description = "Maximale Cache-Dauer.";
      };
      prefetching = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Blocky-Cache-Prefetching aktivieren.";
      };
    };
  };

  config = lib.mkIf active {
    # Die Allowlist ist Host-Eigentum und muss zur Laufzeit editierbar bleiben.
    # Ein Pfad im Nix-Store waere nach dem naechsten Rebuild unsichtbar (neuer
    # Hash) und wuerde die Liste stillschweigend auf den Build-Stand einfrieren.
    assertions = [
      {
        assertion = lib.all (urls: lib.all (u: !(lib.hasInfix "@latest" u)) urls) (
          lib.attrValues effectiveDenylists
        );
        message = "[mediNix/515-blocky] Denylists duerfen kein @latest enthalten (#168, immutable Pins).";
      }
      {
        # #168/#212: Kein ungehashter Laufzeit-Abruf mehr. HTTP(S)-
        # Denylist-URLs sind nur als jsdelivr-Commit-Pin erlaubt;
        # alles andere kommt als Store-Pfad (fetchurl-Hash-Pin) oder
        # Host-Datei herein.
        assertion = lib.all (
          urls:
          lib.all (
            u:
            !(lib.hasPrefix "http://" u || lib.hasPrefix "https://" u)
            || builtins.match "https://cdn\.jsdelivr\.net/gh/[^@]+@[0-9a-f]{40}/.*" u != null
          ) urls
        ) (lib.attrValues effectiveDenylists);
        message = "[mediNix/515-blocky] HTTP-Denylists nur als jsdelivr-Commit-Pin (40 Hex) oder Store-/Host-Pfad (#168, kein ungehashter Laufzeit-Abruf).";
      }
      {
        assertion = mappingCollisions == [ ];
        message = "[mediNix/515-blocky] blocky.localRecords kollidiert mit generierten Split-DNS-Namen: ${lib.concatStringsSep ", " mappingCollisions}.";
      }
    ]
    ++ lib.optionals (cfg.blocky.allowlistFile != null) [
      {
        assertion =
          lib.hasPrefix "/" cfg.blocky.allowlistFile
          && !(lib.hasPrefix "/nix/store/" cfg.blocky.allowlistFile);
        message = ''
          [mediNix/515-blocky] medinix.blocky.allowlistFile muss ein absoluter
          Host-Pfad sein und darf nicht im /nix/store liegen (dort ist die Datei
          nach dem naechsten Rebuild unveraenderbar). Gegeben:
          "${toString cfg.blocky.allowlistFile}".
        '';
      }
    ]
    ++ lib.optionals managed [
      {
        assertion =
          cfg.blocky.upstreams != [ ]
          && lib.all (u: builtins.match "tcp-tls:[^:]+:853" u != null) cfg.blocky.upstreams;
        message = ''
          [mediNix/515-blocky] DNS-Policy: Blocky-Upstreams ausschliesslich DoT
          (tcp-tls:<host>:853), kein Klartext-DNS.
        '';
      }
      {
        assertion = lib.all (ns: ns == "127.0.0.1" || ns == "::1") (config.networking.nameservers or [ ]);
        message = "[mediNix/515-blocky] DNS-Policy: Host-Namensserver muessen lokaler Blocky (127.0.0.1/::1) sein.";
      }
    ];

    medinix.manifest.blocky = {
      packageVersion = config.services.blocky.package.version;
      enable = true;
      num = (import ../lib/programm-register.nix).numOf "blocky";
      unitName = "blocky";
      transport = "none";
      stateMode = "stateless";
      realization = "module";
      hardeningProfile = "network";
      accessGroup = "none";
      hasDaemon = true;
      role = "split-dns";
      capabilities = [ "CAP_NET_BIND_SERVICE" ];
      ui = {
        title = "Blocky";
        description = "Split-DNS für LAN";
        icon = "blocky";
        group = "Security";
        showOnLanding = false;
      };
      monitoring = {
        enable = false;
      };
      ops = {
        priority = "high";
        ramBudget = "128M";
        notes = "Split-DNS Proxy mit expliziten <dienst>.lan/<dienst>.<domain>-Records.";
      };
      sources = {
        upstream = "https://0xerr0r.github.io/blocky/";
        repo = "https://github.com/0xerr0r/blocky";
        nixos = "https://search.nixos.org/options?query=services.blocky";
      };
    };

    services.blocky = lib.mkMerge [
      (lib.mkIf managed {
        enable = true;
        # Blocky prueft die generierte Konfiguration beim Bauen (blocky
        # `config test`) — ein Tippfehler in den Settings bricht den Rebuild,
        # statt erst zur Laufzeit den Resolver zu toeten.
        enableConfigCheck = true;
        settings = {
          ports = {
            dns =
              if builtins.length cfg.blocky.listenAddresses == 1 then
                builtins.head cfg.blocky.listenAddresses
              else
                cfg.blocky.listenAddresses;
            http = "${meta.ip}:${toString meta.derivedPort}";
          };
          upstreams.groups.default = cfg.blocky.upstreams;
          bootstrapDns = {
            upstream = "tcp-tls:9.9.9.9:853";
            ips = [
              "9.9.9.9"
              "149.112.112.112"
            ];
          };
          blocking = {
            denylists = effectiveDenylists;
            # Allowlist als eigene Gruppe "ads"; die Zuordnung in
            # clientGroupsBlock ist Pflicht, sonst liest Blocky sie nie.
            allowlists =
              cfg.blocky.allowlists
              // lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
                ads = (cfg.blocky.allowlists.ads or [ ]) ++ [ cfg.blocky.allowlistFile ];
              };
            clientGroupsBlock.default = lib.unique (
              builtins.attrNames effectiveDenylists ++ lib.optional (cfg.blocky.allowlistFile != null) "ads"
            );
            blockType = "zeroIp";
            blockTTL = "1m";
            loading = {
              downloads.cachePath = "/var/lib/blocky/lists";
              refreshPeriod = "24h";
              strategy = "fast";
              concurrency = 4;
            };
          };
          caching = {
            inherit (cfg.blocky.caching)
              exclude
              maxTime
              minTime
              prefetching
              ;
          };
          log = {
            level = "info";
            format = "json";
            timestamp = true;
            privacy = false;
          };
        }
        // lib.optionalAttrs (customMapping != { }) {
          customDNS = customDnsSettings;
        };
      })

      # Chameleon-Anhang: Der Host besitzt den Listener. mediNix steuert nur
      # bei, was sich additiv mergen laesst - `customDNS` ist ein Attrset, also
      # Schluessel fuer Schluessel. Port, Upstreams und Blocklisten bleiben
      # unangetastet, weil sie Skalare bzw. konkurrierende Listen sind.
      (lib.mkIf external {
        settings = lib.optionalAttrs (customMapping != { }) {
          customDNS = customDnsSettings;
        };
      })
    ];

    systemd.services.blocky = lib.mkMerge [
      (lib.mkIf managed (
        (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
          name = "blocky";
          profile = "network";
          ownsAccount = false;
          hardeningOnly = true;
          extraConfig = {
            User = "blocky";
            Group = "blocky";
            StateDirectory = [ "blocky" ];
            # Upstream (nixpkgs blocky) setzt DynamicUser = true plain. mediNix
            # braucht die feste UID 5150 (ADR-0000 §4: UID = Port = Primär-GID,
            # UPG + Peer-Isolation), deshalb mkForce false. Siehe Todo 17.
            DynamicUser = lib.mkForce false;
            # S-07: DNS-Resolver lauscht auf Port 53 (UDP und TCP);
            # Metrik-/HTTP-Endpoint bindet an die abgeleitete Loopback-IP.
            SocketBindAllow = [
              "53"
              "ipv4:tcp:${toString meta.derivedPort}"
            ];
            # Kritische Infrastruktur: DNS darf unter Speicherdruck nie sterben
            Restart = lib.mkDefault "always";
            RestartSec = lib.mkDefault "5s";
            OOMScoreAdjust = lib.mkDefault (-900);
          }
          # ProtectHome = true steht im `network`-Profil. Eine Host-Allowlist
          # unter /home (oder /etc) muss die Unit deshalb ausdruecklich wieder
          # lesen duerfen — nur lesen, nie schreiben.
          // lib.optionalAttrs (cfg.blocky.allowlistFile != null) {
            ReadOnlyPaths = [ cfg.blocky.allowlistFile ];
          };
        }
      ))
      (lib.mkIf external {
        serviceConfig.SystemCallErrorNumber = lib.mkDefault "EPERM";
      })
    ];

    # Host-eigene Namensauflösung (oauth2-proxy, OIDC-Issuer, Healthchecks)
    # darf nicht von Blocky oder Hairpin-NAT abhängen: alle generierten Namen
    # landen zusaetzlich in /etc/hosts.
    networking.extraHosts = lib.mkIf (serviceHosts != [ ]) (
      lib.concatStringsSep " " ([ targetIp ] ++ serviceHosts)
    );

    # Split-DNS erfordert erreichbaren Port 53 für LAN-Clients bei geführter Firewall
    networking.firewall.allowedTCPPorts = lib.mkIf (
      cfg.hostIntegration.firewall == "managed" && managed
    ) [ 53 ];
    networking.firewall.allowedUDPPorts = lib.mkIf (
      cfg.hostIntegration.firewall == "managed" && managed
    ) [ 53 ];
  };
}
