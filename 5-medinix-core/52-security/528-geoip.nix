# ---
# id: "geoip"
# kind: module
# num: 528
# title: "GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern"
# status: active
# anchors: ["defense-in-depth", "least-privilege"]
# upstream: "intern"
# provides: ["geoip"]
# ---
# Rauschfilter, keine Sicherheitsgrenze. Der Filter sitzt im Kernel VOR der
# Zonen-Firewall (priority -10) und laesst nur Quellen aus der Allowlist an
# die oeffentlichen Ports.
#
# Zwei bewusste Eigenschaften:
#
#  1) FAIL-OPEN. Die Tabelle existiert deklarativ, aber ihre Kette enthaelt im
#     Auslieferungszustand NUR die interne Freigabe (Policy accept). Die
#     Drop-Regeln schreibt erst der Oneshot — und zwar erst NACH erfolgreichem
#     Download und plausibler CIDR-Zahl. Ein kaputter Lauf, ein leeres Set
#     oder ein fehlendes Land hinterlaesst deshalb eine offene Kette, statt
#     den Host von aussen zu verschliessen.
#  2) INTERN ZUERST. LAN, Loopback, Link-Local, CGNAT und VPN stehen als
#     explizite accept-Regel vor jedem Drop — auch dann, wenn die Allowlist
#     gerade leer ist.
#
# Herkunft: die Quelle aendert sich taeglich; ein gepinnter Build-Hash wuerde
# brechen. Deshalb erzeugt ein Oneshot das Set zur Laufzeit. `refresh = null`
# ist der Default (Lauf beim Boot und auf Zuruf), ein Termin ist ausdruecklich
# opt-in.
#
# Host-Integration: bei `hostIntegration.nftables != "managed"` legt dieses
# Modul KEINE Kernel-Tabelle an. Der Eintrag landet unter
# `medinix.recommended.nftables` und wird nur von einem Host uebernommen, der
# die Tabelle selbst appliziert.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.security.geoip;
  internal = config.medinix.security.internalCidrs;
  managed = config.medinix.hostIntegration.nftables == "managed";
  generator = pkgs.callPackage ../../packages/geoip-allow { };
  # D6: Capability wird im Manifest deklariert (Whitelist in 501), die Unit
  # liest sie von dort statt sie roh zu setzen.
  geoipCaps = config.medinix.manifest.geoip.capabilities;
in
{
  options.medinix.security.geoip = {
    enable = lib.mkEnableOption "GeoIP-Allowlist fuer oeffentliche Ports (nftables)";

    countries = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "DE"
        "AT"
      ];
      description = ''
        Erlaubte Laender (ISO-3166-alpha2). Allowlist, nie Blocklist: alles,
        was nicht hier steht, wird verworfen. Leer heisst: der Oneshot bricht
        ab und die Kette bleibt offen (fail-open); es gibt keinen
        Laender-Default im Flake.
      '';
    };

    excludeHostingAsns = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Rechenzentren, Hosting- und Cloud-ASNs verwerfen, auch wenn sie in
        einem erlaubten Land liegen. Das ist der Unterschied zwischen
        "Wohnanschluss" und "gemieteter Server".
      '';
    };

    ports = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [
        80
        443
      ];
      description = ''
        Oeffentliche Ports, auf die der Filter wirkt. Port 22 ist verboten:
        SSH wird ausschliesslich von 527 ueber die internen Netze geregelt.
      '';
    };

    refresh = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        OnCalendar-Ausdruck fuer die Erneuerung des Sets. `null` schaltet den
        Termin ab; das zuletzt erzeugte Set bleibt dann stehen.
      '';
    };

    minCidrs = lib.mkOption {
      type = lib.types.int;
      default = 5000;
      description = ''
        Untergrenze fuer die Plausibilitaet. Liefert die Quelle weniger, wird
        nichts angewendet und die Kette bleibt offen (fail-open statt
        Aussperren).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !(builtins.elem 22 cfg.ports);
        message = ''
          [mediNix/528] medinix.security.geoip.ports enthaelt 22. SSH ist
          nicht Teil dieses Filters; 527 regelt Port 22 ausschliesslich ueber
          die internen Netze.
        '';
      }
    ];

    warnings = lib.optional (!managed) ''
      [mediNix/528] medinix.security.geoip ist aktiv, aber
      hostIntegration.nftables ist "${config.medinix.hostIntegration.nftables}".
      Die Tabelle liegt deshalb nur unter medinix.recommended.nftables und
      wird vom Host nicht angewendet. Entweder hostIntegration.nftables =
      "managed" setzen oder die Tabelle im Host uebernehmen.
    '';

    # Deklarativ: Tabelle, Set und Kette existieren, sobald das Modul an ist.
    # Die Kette startet offen (nur interne Netze akzeptiert); der Oneshot
    # ergaenzt die Drop-Regeln erst nach erfolgreichem Lauf.
    medinix.recommended.nftables.medinix_geoip = {
      family = "inet";
      content = ''
        set medinix_internal_v4 {
          type ipv4_addr
          flags interval
          elements = { ${lib.concatStringsSep ", " internal.v4} }
        }

        set medinix_internal_v6 {
          type ipv6_addr
          flags interval
          elements = { ${lib.concatStringsSep ", " internal.v6} }
        }

        set allow4 {
          type ipv4_addr
          flags interval
          auto-merge
        }

        chain input {
          type filter hook input priority -10; policy accept;

          ip saddr @medinix_internal_v4 counter accept
          ip6 saddr @medinix_internal_v6 counter accept
        }
      '';
    };

    medinix.manifest.geoip = {
      inherit (cfg) enable;
      num = 528;
      unitName = "mediNix-geoip-allow";
      transport = "none";
      stateMode = "stateless";
      realization = "module";
      hardeningProfile = "base";
      accessGroup = "internal";
      hasDaemon = false; # Oneshot als root, kein Dienstkonto (UPG)
      capabilities = [ "CAP_NET_ADMIN" ];
      monitoring = {
        enable = false;
        type = "none";
      };
      sources = {
        upstream = "https://iptoasn.com/";
        repo = "https://github.com/brianhama/bad-asn-list";
      };
    };

    systemd.services.mediNix-geoip-allow = lib.mkIf managed {
      description = "GeoIP-Allowlist erzeugen und als nftables-Set anwenden";
      wantedBy = [ "multi-user.target" ];
      after = [
        "network-online.target"
        "nftables.service"
      ];
      wants = [ "network-online.target" ];
      # Tabelle und Set muessen existieren, bevor geschrieben wird.
      requires = [ "nftables.service" ];
      serviceConfig = (import ../50-foundation/503-policies.nix { inherit lib config; }).base // {
        Type = "oneshot";
        ExecStart = lib.getExe generator;
        StateDirectory = "geoip-allow";
        Environment = [
          "MEDINIX_GEOIP_OUT=/var/lib/geoip-allow/allow.nft"
          "MEDINIX_GEOIP_COUNTRIES=${lib.concatStringsSep "," cfg.countries}"
          "MEDINIX_GEOIP_PORTS=${lib.concatMapStringsSep "," toString cfg.ports}"
          "MEDINIX_GEOIP_EXCLUDE_ASNS=${if cfg.excludeHostingAsns then "1" else "0"}"
          "MEDINIX_GEOIP_MIN_CIDRS=${toString cfg.minCidrs}"
        ];
        # nft -f allow.nft schreibt in die Host-nftables-Tabelle (initialer Netz-Namespace).
        # Daher: keine PrivateUsers/Namespace-Kapselung, sondern CAP_NET_ADMIN im Host-Netns.
        PrivateUsers = false;
        RestrictNamespaces = false;
        CapabilityBoundingSet = geoipCaps;
        AmbientCapabilities = geoipCaps;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
          "AF_NETLINK"
        ];
      };
    };

    systemd.timers.mediNix-geoip-allow = lib.mkIf (managed && cfg.refresh != null) {
      description = "GeoIP-Allowlist erneuern (${cfg.refresh})";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = cfg.refresh;
        OnBootSec = "3min";
        Persistent = true;
        RandomizedDelaySec = "15min";
      };
    };
  };
}
