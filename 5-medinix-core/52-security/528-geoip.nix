# ---
# id: "528-geoip"
# title: "GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern"
# domain: 52
# folder: 52-security
# status: active
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-52
# requires: ["50-core/503-policies", "52-security/526-zonen"]
# anchors: ["defense-in-depth", "fail-closed", "least-privilege"]
# ---
# Rauschfilter, keine Sicherheitsgrenze. Der Filter sitzt im Kernel VOR der
# Zonen-Firewall (priority -10) und laesst nur Quellen aus der Allowlist an
# den oeffentlichen Port. Alles andere wird verworfen und (gebremst) geloggt.
#
# Warum nicht im Set, sondern als eigene Regel davor: LAN, Loopback und VPN
# stehen als explizite `accept`-Regel VOR dem Drop. Ein leeres Set kann so
# niemals den eigenen Zugang kappen — genau der Fehler, den ein Geo-Filter
# sonst produziert.
#
# Frische: die Quelle aendert sich taeglich; ein gepinnter Build-Hash wuerde
# beim naechsten Update brechen. Deshalb erzeugt ein Oneshot das Set zur
# Laufzeit. Es ist EIN Termin (OnCalendar), kein Polling und kein Watchdog —
# abschaltbar mit `refresh = null`.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.security.geoip;
  profiles = import ../50-core/503-policies.nix { inherit lib config; };

  generator = pkgs.callPackage ../packages/geoip-allow { };
in
{
  options.medinix.security.geoip = {
    enable = lib.mkEnableOption "GeoIP-Allowlist fuer den oeffentlichen Port (nftables)";

    countries = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "DE"
        "AT"
        "LT"
      ];
      description = ''
        Erlaubte Laender (ISO-3166-alpha2). Allowlist, nie Blocklist: alles,
        was nicht hier steht, wird verworfen. Rechenzentren und Hosting-ASNs
        fliegen zusaetzlich raus, auch wenn sie in einem erlaubten Land liegen.
      '';
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "Oeffentlicher Port, auf den der Filter wirkt.";
    };

    refresh = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        OnCalendar-Ausdruck fuer die Erneuerung des Sets. `null` schaltet den
        Termin ab; dann bleibt das beim letzten Lauf erzeugte Set stehen.
      '';
    };

    minCidrs = lib.mkOption {
      type = lib.types.int;
      default = 5000;
      description = ''
        Untergrenze fuer die Plausibilitaet. Liefert die Quelle weniger, wird
        nichts angewendet und das alte Set bleibt stehen (fail-open statt
        Aussperren).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.networking.nftables.enable;
        message = ''
          [mediNix/528] GeoIP braucht networking.nftables.enable = true.
          Entweder medinix.hostIntegration.nftables = "managed" oder die
          Tabelle selbst aktivieren.
        '';
      }
      {
        assertion = cfg.countries != [ ];
        message = "[mediNix/528] medinix.security.geoip.countries ist leer — das Set waere immer leer.";
      }
      {
        # Fail-closed ohne Aussperren: der Filter ist nur sinnvoll, wenn der
        # Port ueberhaupt exposed ist. Er darf aber nie 22 treffen.
        assertion = cfg.port != 22;
        message = "[mediNix/528] GeoIP auf Port 22 waere ein Aussperr-Werkzeug. Nur Exposition filtern.";
      }
    ];

    # Deklarativ: Tabelle, Set und Kette existieren immer, wenn das Modul an
    # ist. Das Set startet leer; der Oneshot fuellt es. Leer heisst: WAN-Port
    # dicht, LAN/VPN frei (Regel 1).
    networking.nftables.tables.medinix_geoip = {
      family = "inet";
      content = ''
        set allow4 {
          type ipv4_addr
          flags interval
          auto-merge
        }

        chain input {
          type filter hook input priority -10; policy accept;

          # 1) Eigene Netze: immer frei, auch bei leerem Set.
          ip saddr {
            127.0.0.0/8,
            10.0.0.0/8,
            172.16.0.0/12,
            192.168.0.0/16,
            169.254.0.0/16,
            100.64.0.0/10
          } counter accept

          # 2) Erlaubte Laender (nur Privatpersonen).
          tcp dport ${toString cfg.port} ip saddr @allow4 counter accept

          # 3) Gebremstes Log, damit man sieht was abprallt.
          tcp dport ${toString cfg.port} limit rate 6/minute \
            log prefix "geoip-drop " level info

          # 4) Alles andere auf diesem Port.
          tcp dport ${toString cfg.port} counter drop
        }
      '';
    };

    systemd.services.mediNix-geoip-allow = {
      description = "GeoIP-Allowlist erzeugen und als nftables-Set anwenden";
      wantedBy = [ "multi-user.target" ];
      after = [
        "network-online.target"
        "nftables.service"
      ];
      wants = [ "network-online.target" ];
      # Set muss existieren, bevor geschrieben wird.
      requires = [ "nftables.service" ];
      serviceConfig = profiles.base // {
        Type = "oneshot";
        ExecStart = lib.getExe generator;
        StateDirectory = "geoip-allow";
        Environment = [
          "MEDINIX_GEOIP_OUT=/var/lib/geoip-allow/allow.nft"
          "MEDINIX_GEOIP_COUNTRIES=${lib.concatStringsSep "," cfg.countries}"
          "MEDINIX_GEOIP_MIN_CIDRS=${toString cfg.minCidrs}"
        ];
        # nft braucht Netfilter-Zugriff; sonst nichts.
        CapabilityBoundingSet = [ "CAP_NET_ADMIN" ];
        AmbientCapabilities = [ "CAP_NET_ADMIN" ];
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
      };
    };

    systemd.timers.mediNix-geoip-allow = lib.mkIf (cfg.refresh != null) {
      description = "GeoIP-Allowlist erneuern (${cfg.refresh})";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.refresh;
        # Erster Lauf nach dem Boot: das Set ist bis dahin leer (WAN dicht).
        OnBootSec = "3min";
        Persistent = true;
        RandomizedDelaySec = "15min";
      };
    };
  };
}
