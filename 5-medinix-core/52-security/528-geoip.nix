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
# Zwei bewusste Eigenschaften (Entscheidung Luigi 2026-12-27, #87/#88):
#
#  1) FAIL-CLOSED. Die Tabelle existiert deklarativ mit interner Freigabe und
#     einer Drop-Regel fuer die oeffentlichen Ports. Erst ein vollstaendiger
#     Lauf (IPinfo Lite + X4B-Listen) ersetzt die Kette durch Allowlist-Regeln.
#     Fehlt der Token, bricht ein Download oder ist die CIDR-Zahl zu klein,
#     bleibt die Kette ZU (LAN/Tailscale bleiben immer erlaubt).
#  2) INTERN ZUERST. LAN, Loopback, Link-Local, CGNAT und VPN stehen als
#     explizite accept-Regel vor jedem Drop — auch dann, wenn die Allowlist
#     gerade leer ist.
#
# Erst `mode = "log-only"` (Default, Uebergang): die Allowlist wird angewendet,
# wuerde-Block-Verkehr aber nur geloggt und angenommen. `enforce` droppt ihn
# erst, wenn eine Evidenzdatei das Scharfschalt-Kriterium belegt: mindestens
# `enforceAfterDays` Tage Beobachtung, 0 geblockte legitime DE/AT/LT-
# Privatanschluesse, nachweislich korrekt durchgelassene Zugriffe aus DE/AT/LT
# ueber Mobilfunk und Festnetz sowie dokumentierte Trefferquote. Ohne gueltige Evidenz
# bricht der Lauf ab (fail-closed). Signal-Sharing ist D1 und liegt in 516;
# GeoIP teilt selbst nichts.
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

    maxAgeHours = lib.mkOption {
      type = lib.types.int;
      default = 72;
      description = ''
        Maximales Alter des zuletzt angewendeten Allowlist-Sets
        (/var/lib/geoip-allow/allow.nft), bevor der Stale-Guard Alarm
        ausloest (#212). Ohne Refresh-Termin altert das Set sonst
        still; der Guard macht das laut, statt die Kette zu oeffnen.
      '';
    };

    minCidrs = lib.mkOption {
      type = lib.types.int;
      default = 5000;
      description = ''
        Untergrenze fuer die Plausibilitaet. Liefert die Quelle weniger, wird
        nichts angewendet und die Kette bleibt zu (fail-closed statt Aussperren).
      '';
    };

    mode = lib.mkOption {
      type = lib.types.enum [
        "log-only"
        "enforce"
      ];
      default = "log-only";
      description = ''
        `log-only` ist Uebergang: Allowlist wird geladen, wuerde-Blocks nur
        geloggt und angenommen. `enforce` droppt sie nur mit gueltiger
        Evidenzdatei (Scharfschalt-Kriterium: Beobachtungstage, 0 legitime
        DE/AT/LT-Privatanschluesse geblockt, nachweislich korrekt
        durchgelassene Zugriffe aus DE/AT/LT ueber Mobilfunk und Festnetz,
        dokumentierte Trefferquote).
      '';
    };

    enforceAfterDays = lib.mkOption {
      type = lib.types.int;
      default = 7;
      description = ''
        Mindest-Beobachtungsdauer in `log-only`, bevor `enforce` zulaessig ist.
        Kuerzere Evidenz bricht den Lauf fail-closed ab.
      '';
    };

    enforceEvidenceFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/geoip-allow/enforce-evidence.json";
      description = ''
        JSON-Evidenz aus der log-only-Phase mit `observation_days`,
        `legit_private_blocked`, `allowed_mobile_connections`,
        `allowed_landline_connections`, `would_block_hits`,
        `hit_rate_percent` und `documented_note`. Pflicht fuer `mode = "enforce"`.
      '';
    };

    ipinfoTokenCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Pfad zu einem versiegelten systemd-creds-Blob (*.encrypted/*.cred)
        mit dem IPinfo-Lite-Token, Credential-ID "ipinfo-token".
        Pflicht bei enable: ohne Token bricht der Oneshot ab und die
        deklarative Kette bleibt fail-closed zu. Klartext-Dateien werden
        per Assertion abgelehnt (P0 #292, sealed-only wie 521).
      '';
    };

    x4bDatacenterUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://raw.githubusercontent.com/X4BNet/lists_vpn/main/output/datacenter/ipv4.txt";
      description = "X4B-Datacenter-Liste (IPv4-CIDRs, Hosting blockieren).";
    };

    x4bVpnUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://raw.githubusercontent.com/X4BNet/lists_vpn/main/output/vpn/ipv4.txt";
      description = "X4B-VPN-Liste (IPv4-CIDRs, VPN/Proxy blockieren).";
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
      {
        assertion = cfg.maxAgeHours > 0;
        message = "[mediNix/528] GeoIP-Stale-Guard braucht ein positives maxAgeHours (> 0).";
      }
      {
        assertion = cfg.ipinfoTokenCredential != null && cfg.ipinfoTokenCredential != "";
        message = ''
          [mediNix/528] GeoIP ist aktiv, aber ipinfoTokenCredential fehlt.
          IPinfo Lite braucht ein Token (versiegelter Blob); ohne Token
          bleibt die Kette fail-closed zu.
        '';
      }
      {
        assertion =
          cfg.ipinfoTokenCredential == null
          || lib.hasSuffix ".encrypted" cfg.ipinfoTokenCredential
          || lib.hasSuffix ".cred" cfg.ipinfoTokenCredential
          || lib.hasInfix "/credstore.encrypted/" cfg.ipinfoTokenCredential;
        message = ''
          [mediNix/528] ipinfoTokenCredential ist kein versiegelter Blob:
          ${toString cfg.ipinfoTokenCredential}
          Sealed-only (P0 #292): systemd-creds encrypt --name=ipinfo-token
          --with-key=host+tpm2, Wert nur via stdin, nie Klartext-Datei.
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
          tcp dport { ${lib.concatStringsSep ", " (map toString cfg.ports)} } counter drop
          ${lib.optionalString (builtins.elem 443 cfg.ports) "udp dport 443 counter drop"}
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
        upstream = "https://ipinfo.io/products/free-ip-database";
        repo = "https://github.com/X4BNet/lists_vpn";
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
      unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      serviceConfig = (import ../50-foundation/503-policies.nix { inherit lib config; }).base // {
        Type = "oneshot";
        ExecStart = lib.getExe generator;
        StateDirectory = "geoip-allow";
        Environment = [
          "MEDINIX_GEOIP_OUT=/var/lib/geoip-allow/allow.nft"
          "MEDINIX_GEOIP_COUNTRIES=${lib.concatStringsSep "," cfg.countries}"
          "MEDINIX_GEOIP_PORTS=${lib.concatMapStringsSep "," toString cfg.ports}"
          "MEDINIX_GEOIP_MODE=${cfg.mode}"
          "MEDINIX_GEOIP_ENFORCE_AFTER_DAYS=${toString cfg.enforceAfterDays}"
          "MEDINIX_GEOIP_EVIDENCE_FILE=${cfg.enforceEvidenceFile}"
          "MEDINIX_GEOIP_MIN_CIDRS=${toString cfg.minCidrs}"
          "MEDINIX_GEOIP_EXCLUDE_ASNS=${if cfg.excludeHostingAsns then "1" else "0"}"
          "MEDINIX_GEOIP_IPINFO_TOKEN_FILE=%d/ipinfo-token"
          "MEDINIX_GEOIP_X4B_DATACENTER_URL=${cfg.x4bDatacenterUrl}"
          "MEDINIX_GEOIP_X4B_VPN_URL=${cfg.x4bVpnUrl}"
        ];
        LoadCredentialEncrypted = lib.optional (
          cfg.ipinfoTokenCredential != null
        ) "ipinfo-token:${toString cfg.ipinfoTokenCredential}";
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

    # #212: Stale-Guard wie der CrowdSec-Blocklist-Guard (516):
    # stuendlich pruefen, bei fehlendem/veraltetem Set fehlschlagen
    # und per OnFailure alarmieren. Die Kette bleibt dabei zu
    # (fail-closed), sie wird nur nicht mehr still alt.
    systemd.services.mediNix-geoip-stale-guard = lib.mkIf managed {
      description = "GeoIP-Allowlist Frische-Gate (Alarm statt still alt)";
      unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      serviceConfig = (import ../50-foundation/503-policies.nix { inherit lib config; }).base // {
        Type = "oneshot";
        ExecStart = pkgs.writeShellScript "mediNix-geoip-stale-guard" ''
          set -eu
          file=/var/lib/geoip-allow/allow.nft
          max_age=$(( ${toString cfg.maxAgeHours} * 3600 ))
          if [ ! -s "$file" ]; then
            echo "FAIL: GeoIP-Allowlist fehlt ($file); Kette bleibt fail-closed zu." >&2
            exit 1
          fi
          now="$(${pkgs.coreutils}/bin/date +%s)"
          mtime="$(${pkgs.coreutils}/bin/stat -c %Y "$file")"
          if [ $((now - mtime)) -gt "$max_age" ]; then
            echo "FAIL: GeoIP-Allowlist veraltet ($file aelter als ${toString cfg.maxAgeHours}h)." >&2
            exit 1
          fi
        '';
      };
    };
    systemd.timers.mediNix-geoip-stale-guard = lib.mkIf managed {
      description = "GeoIP-Allowlist Frische-Check";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "hourly";
        Persistent = true;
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
