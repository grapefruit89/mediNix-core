# ---
# id: "crowdsec"
# kind: module
# num: 516
# title: "CrowdSec — Edge-IPS (Engine + Firewall-Bouncer)"
# status: "active"
# anchors: ["defense-in-depth", "poka-yoke", "least-privilege", "site-reliability-engineering"]
# upstream: "github:crowdsecurity/crowdsec"
# changelog: "https://github.com/crowdsecurity/crowdsec/releases"
# version_source: "nixpkgs"
# provides: ["crowdsec"]
# requires: ["framework", "ingress-access", "service-factory", "caddy"]
# package: "crowdsec"
# ---
# 51-access/516-crowdsec.nix — CrowdSec Edge-IPS
# ADR-51: genau EIN Edge-Bouncer (ADR-0000 §3, _1 = Access).
#
# Was hier passiert:
#   Engine  (nativ: services.crowdsec) liest die Caddy-Access-Logs aus dem
#           journald (511 loggt JSON nach stdout → journald, kein Datei-Umbau)
#           und erzeugt Entscheidungen (Ban).
#   Bouncer (services.crowdsec-firewall-bouncer) setzt die Entscheidungen in
#           nftables um — NUR wenn der Host die Firewall verwaltet
#           (hostIntegration.nftables == "managed", Publish-Don't-Apply).
#
# Nicht hier: TLS/ACME (514), Caddyfile (511). 516 hat keinen Ingress-Port und
# keinen Caddy-vHost (caddyClass = "none"); die lokale CrowdSec-LAPI lauscht
# ausschliesslich auf dem Betriebsport 8080 (SocketBindAllow, kein Registry-Endpunkt).
#
# Vorher war der Rand OHNE Bouncer: 519 (RT-3) liess fail2ban bewusst
# ungeschoren, weil 516 nicht existierte. Mit diesem Modul greift RT-3.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  active = cfg.crowdsec.enable;
  managed = cfg.hostIntegration.nftables == "managed";
  ia = import ../lib/ingress-access.nix { inherit lib; };
  internal = cfg.security.internalCidrs;
  df = import ../lib/framework.nix { inherit lib; };
  # Statisches Bouncer-Konto statt DynamicUser (Soft-Constraint 2026-12-21).
  # Kein Manifest-Dienst: diese Datei traegt bereits das Engine-Manifest
  # (dendritic Artikel I) und 511-519 sind belegt; Slot 519 ist die
  # Identitaets-Nummer des Bouncers (UID/GID 5190). Der Frameband-Check in
  # flake.nix pinnt genau Name+UID+Systemkonto als Ausnahme (Issue #43).
  bouncerIdent = df.deriveIdentity "crowdsec-firewall-bouncer" 519;

  # Caddy schreibt den Access-Log (JSON, Header gestrippt) nach stdout →
  # journald. Die Acquisition liest genau diese Unit — kein zusaetzliches
  # Datei-Log, keine Rotation, keine zweite Quelle.
  # Die Unit haengt am Modus: global laeuft der Host-Caddy (`caddy.service`),
  # standalone die eigene `caddy-media.service`. Vorher stand hier hartkodiert
  # `caddy-media.service` — im Global-Modus las CrowdSec damit ins Leere, ohne
  # Assertion und ohne Warnung (stiller Blindflug, kein Ban mehr).
  # Ref: Review 2026-10-17, Finding 13.
  caddyUnit = ia.caddyUnitOf cfg.ingress.mode config.services.caddy.enable;
in
{
  options.medinix.crowdsec = {
    enable = lib.mkEnableOption "CrowdSec Edge-IPS (Engine + optionaler Firewall-Bouncer)";

    bouncer = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Firewall-Bouncer aktivieren (setzt Entscheidungen in nftables um).
        Verlangt `medinix.hostIntegration.nftables = "managed"` — sonst bricht
        die Assertion ab (fail-closed), statt still nichts zu tun.
      '';
    };
  };

  config = lib.mkMerge [
    {
      # Dienst-Steckbrief: die Engine besitzt den Account (UID = GID = 5160,
      # UPG nach ADR-0000 §4). extraGroups systemd-journal: die Engine muss die
      # Journal-Eintraege von caddy-media lesen duerfen.
      medinix.manifest.crowdsec = {
        enable = active;
        num = 516;
        unitName = "crowdsec";
        transport = "none";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        hasDaemon = true;
        extraGroups = [ "systemd-journal" ];
        ui = {
          title = "CrowdSec";
          description = "Edge-IPS (Caddy-Access-Logs)";
          icon = "crowdsec";
          group = "Security";
          showOnLanding = false;
        };
        monitoring = {
          enable = false; # keine HTTP-Schnittstelle nach aussen
        };
        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "Liest caddy-media aus dem Journal; Ban-Entscheidungen gehen an den Firewall-Bouncer.";
        };
        sources = {
          upstream = "https://docs.crowdsec.net/docs/data_sources/intro";
          repo = "https://github.com/crowdsecurity/crowdsec";
          nixos = "https://search.nixos.org/options?query=services.crowdsec";
        };
      };
    }

    (lib.mkIf active {
      assertions = [
        {
          assertion = lib.versionAtLeast config.services.crowdsec.package.version "1.7";
          message = "[mediNix/516-crowdsec] CrowdSec >= 1.7 (Kompatibilitaets-Gate, major.minor) required; found ${config.services.crowdsec.package.version}. CVE-Pruefung: #60/#119.";
        }
        {
          # Ohne ingress.enable existiert keine Caddy-Unit — die Engine liefe
          # ohne Datenquelle und bannte nichts (fail-open durch Stille).
          # Ref: Review 2026-10-17, Finding 13.
          assertion = cfg.ingress.enable;
          message = ''
            [mediNix/516] CrowdSec ist aktiv, aber medinix.ingress ist aus.
            Die Engine liest ihre Daten ausschliesslich aus den Caddy-Access-Logs
            (Unit ${caddyUnit}) — ohne Ingress gibt es keine Quelle und keine Bans.
            Entweder medinix.ingress.enable = true setzen oder
            medinix.crowdsec.enable = false.
          '';
        }
        {
          assertion = !(cfg.crowdsec.bouncer && !managed);
          message = ''
            [mediNix/516] CrowdSec Firewall-Bouncer ist aktiv (medinix.crowdsec.bouncer = true),
            aber der Host verwaltet die Firewall nicht (medinix.hostIntegration.nftables =
            "${cfg.hostIntegration.nftables}", erwartet "managed").

            Der Bouncer schreibt in nftables - das ist Host-Hoheit (Publish-Don't-Apply,
            ADR-0000). Zwei Wege:
              a) Host uebernimmt die Firewall:  medinix.hostIntegration.nftables = "managed";
              b) nur die Engine betreiben:       medinix.crowdsec.bouncer = false;
                 (die Host-Pflicht steht dann in docs/ADMIN-HANDOFF.md)
          '';
        }
      ];

      # ── Engine (nativ) ────────────────────────────────────────────────
      services.crowdsec = {
        enable = true;
        # Collection = Caddy-Parser + base-http-scenarios (Hub: crowdsecurity/caddy,
        # zieht crowdsecurity/base-http-scenarios inkl. http-probing nach).
        hub.collections = [
          "crowdsecurity/caddy"
        ];
        settings = {
          acquisitions = [
            {
              source = "journalctl";
              journalctl_filter = [ "_SYSTEMD_UNIT=${caddyUnit}" ];
              labels.type = "caddy";
            }
          ];
          # Interne Netze werden nie gebannt (Nutzer-Vorgabe 2026-12-11,
          # Vorbild Unraid: Parser-Whitelist in s02-enrich). Der Treffer
          # verwirft die Logzeile, BEVOR ein Szenario sie sieht — es entsteht
          # weder Alert noch Decision. Abgedeckt: Loopback, RFC1918,
          # Link-Local, IPv6-ULA und CGNAT (dort liegt das WireGuard-Netz
          # 100.64.0.0/10, siehe medinix.vpn.address).
          parsers.s02Enrich = [
            {
              name = "mediNix/whitelist-internal";
              description = "RFC1918, Loopback, Link-Local, ULA und VPN: den Betreiber nie aussperren";
              whitelist = {
                reason = "mediNix internal networks (LAN, VPN, host)";
                ip = [ "::1" ];
                cidr = [
                  "127.0.0.0/8"
                  "10.0.0.0/8"
                  "172.16.0.0/12"
                  "192.168.0.0/16"
                  "169.254.0.0/16"
                  "100.64.0.0/10"
                  "fc00::/7"
                  "fe80::/10"
                ]
                ++ cfg.vpn.address;
              };
            }
          ];

          # Ohne Profil reagiert CrowdSec auf KEINE Entscheidung (Modulwarnung).
          profiles = [
            {
              name = "default.yaml";
              filters = [ "Alert.Remediation == true && Alert.GetScope() == \"Ip\"" ];
              decisions = [
                {
                  type = "ban";
                  duration = "168h";
                }
              ];
              on_success = "break";
            }
          ];
        };
      };

      # CrowdSec-Upstream setzt DynamicUser=true, obwohl der Dienst einen
      # statischen Account (crowdsec, UID/GID 5160) besitzt. Mit DynamicUser
      # zeigen State-Dirs auf /var/lib/private/crowdsec (0700 root) und
      # Schwester-Units ohne eigenen State-Dir-Mount (Setup, Bouncer-Register)
      # scheitern an cscli ("mkdir /var/lib/crowdsec: file exists").
      # Alle drei Units laufen daher mit dem statischen Account.
      systemd.services.crowdsec-setup.serviceConfig = {
        DynamicUser = lib.mkForce false;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        RestrictSUIDSGID = true;
        # Setup braucht keine Capabilities (cscli als crowdsec-Konto; das
        # ExecStartPre=+chown laeuft per "+"-Praefix ohnehin mit vollen
        # Rechten). Ohne diese Zeilen lag die Unit ueber der
        # systemd_security-Baseline (Issue #43).
        CapabilityBoundingSet = [ ];
        MemoryDenyWriteExecute = true;
        RemoveIPC = true;
        ProcSubset = "pid";
      };
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig = {
        DynamicUser = lib.mkForce false;
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        RestrictSUIDSGID = true;
      };
      # State-Dirs vor den Units anlegen (statischer Account). Bewusst
      # tmpfiles statt StateDirectory an den Upstream-Units, weil die Units
      # dadurch reproduzierbar vorbereitet sind; die Hardening-Optionen oben
      # halten den systemd-analyze-Score trotz statischem Account unter dem
      # DynamicUser-Baseline.
      systemd.tmpfiles.rules = [
        "d /var/lib/crowdsec 0750 crowdsec crowdsec -"
        "d /var/lib/crowdsec/data 0750 crowdsec crowdsec -"
        "d /var/lib/crowdsec/data/hub 0750 crowdsec crowdsec -"
      ];

      # Hardening-Injektion (kein Account: den besitzt die Engine, s. Manifest).
      # Kein RestrictNetworkInterfaces: die Engine laedt Hub-Szenarien und
      # Konsens-Daten aus dem Internet.
      systemd.services.crowdsec = (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
        name = "crowdsec";
        profile = "network";
        stateDir = "/var/lib/crowdsec";
        ownsAccount = false;
        hardeningOnly = true;
        extraConfig = {
          DynamicUser = lib.mkForce false;
          ReadWritePaths = [ "/var/lib/crowdsec" ];
          ProtectControlGroups = "strict";
          ProtectHostname = "true:${config.services.crowdsec.name}";
          ProtectKernelLogs = false;
          # S-07: CrowdSec LAPI lauscht auf Port 8080
          SocketBindAllow = [ "ipv4:tcp:8080" ];
        };
      };

      # ── Firewall-Bouncer (nur mit Host-Verwaltung) ────────────────────
      services.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        enable = true;
        # Statischer Account statt Upstream-DynamicUser.
        createRulesets = false;
        settings.mode = "nftables";
        settings.nftables = {
          ipv4 = {
            table = "crowdsec";
            chain = "crowdsec-chain";
            set-only = true;
          };
          ipv6 = {
            table = "crowdsec6";
            chain = "crowdsec6-chain";
            set-only = true;
          };
        };
        registerBouncer.bouncerName = "mediNix-firewall-bouncer";
      };

      users.groups.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        gid = bouncerIdent.uid;
      };
      users.users.crowdsec-firewall-bouncer = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        inherit (bouncerIdent) uid;
        group = "crowdsec-firewall-bouncer";
        isSystemUser = true;
      };
      systemd.services.crowdsec-firewall-bouncer.serviceConfig =
        lib.mkIf (cfg.crowdsec.bouncer && managed)
          {
            User = lib.mkDefault "crowdsec-firewall-bouncer";
            Group = lib.mkDefault "crowdsec-firewall-bouncer";
            DynamicUser = lib.mkForce false;
            # Die Upstream-Unit laeuft an der Factory vorbei und brachte
            # diese Haertung nicht mit (systemd_security-Ratsche, Issue #43:
            # Exposure 2.3 gegen Baseline 1.6). Werte wie im Factory-Profil
            # (503-policies); CAP_NET_ADMIN bleibt als AmbientCapability des
            # Upstreams, weil der Bouncer nftables-Sets schreiben muss.
            # ProtectSystem=strict laesst RuntimeDirectory schreibbar.
            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectSystem = "strict";
            RestrictSUIDSGID = true;
            MemoryDenyWriteExecute = true;
            RemoveIPC = true;
          };

      # ── Kernel-nahe Ausnahme: interne Quellen werden nie verworfen ────
      # Warum nicht im Zonen-Table (526): `accept` in einer Base-Chain ist
      # nicht final — ein `drop` in einer anderen Base-Chain gewinnt immer.
      # Und ein Set laesst sich in nftables nicht table-uebergreifend
      # referenzieren. Deshalb steht die Ban-Regel in DERSELBEN Tabelle wie
      # das Set, ergaenzt um `ip saddr != @medinix_internal`.
      #
      # Wirkung: selbst wenn CrowdSec eine Entscheidung fuer einen LAN-Client
      # erzeugt (Parser-Luecke, manueller Ban, neues Szenario), verwirft der
      # Kernel das Paket nicht. Die Engine-Whitelist (s02-enrich) bleibt die
      # erste Schicht; das hier ist die letzte.
      networking.nftables.tables.crowdsec = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        family = "ip";
        content = ''
          set crowdsec-blacklists {
            type ipv4_addr
            flags timeout
          }

          set medinix_internal_v4 {
            type ipv4_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v4} }
          }

          chain crowdsec-chain {
            type filter hook input priority filter; policy accept;
            ip saddr @crowdsec-blacklists ip saddr != @medinix_internal_v4 drop
          }
        '';
      };

      networking.nftables.tables.crowdsec6 = lib.mkIf (cfg.crowdsec.bouncer && managed) {
        family = "ip6";
        content = ''
          set crowdsec6-blacklists {
            type ipv6_addr
            flags timeout
          }

          set medinix_internal_v6 {
            type ipv6_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v6} }
          }

          chain crowdsec6-chain {
            type filter hook input priority filter; policy accept;
            ip6 saddr @crowdsec6-blacklists ip6 saddr != @medinix_internal_v6 drop
          }
        '';
      };
    })
  ];
}

# Gold-Standard (ADR-51):
# - Genau EIN Edge-Bouncer; fail2ban ist damit Legacy (519 RT-3 greift)
# - Engine liest journald (511 loggt JSON nach stdout) — keine zweite Logquelle
# - Profile sind Pflicht: ohne sie reagiert CrowdSec nicht
# - Der Bouncer schreibt nur bei hostIntegration.nftables == "managed" in
#   nftables; sonst ist die Host-Pflicht in ADMIN-HANDOFF.md dokumentiert
# - UPG: Primaergruppe = crowdsec (UID/GID 5160); systemd-journal nur als
#   supplementary group im Manifest (extraGroups)
