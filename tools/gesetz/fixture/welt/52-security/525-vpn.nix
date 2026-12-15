# ---
# id: "vpn"
# num: 525
# title: "VPN — WireGuard, Policy-Routing, Killswitch"
# status: active
# anchors: ["bulkhead", "poka-yoke", "defense-in-depth"]
# upstream: "https://www.wireguard.com/"
# changelog: "https://github.com/WireGuard/wireguard-linux/releases"
# version_source: "other"
# links: ["https://www.wireguard.com/quickstart/"]
# provides: ["vpn"]
# requires: []
# ---
# Übersetzung von `525-vpn.nix` in das neue Format. Erhalten: WireGuard-Interface,
# skuid-Policy-Routing (IPv4 und IPv6), nftables-Killswitch, Identitätskette.
# Gegliedert: Optionen `_0`, Wirkung `_2`, Behauptungen `_9`. Die UID kommt aus
# `500-ableitung.nix`, nicht aus der rohen Nummer.
#
# Zwei Invarianten, die nicht aufgeweicht werden dürfen:
#   1. Der Killswitch ist Bulkhead, keine absolute Isolation: Loopback-Verkehr
#      bleibt über die established-Regel und `localAllow` erlaubt.
#   2. Allow-Regeln werden nie ins WAN erweitert. Wer eine Ausnahme braucht,
#      trägt sie als LAN-CIDR ein, nicht als offenes Ziel.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  vpn = cfg.vpn;
  ifName = vpn.interfaceName;
  credMount = "/run/credentials/wireguard-${ifName}.service/wg-private-key";

  ksCfg = config.services.vpnKillSwitch;
  activeInstances = lib.filterAttrs (_n: v: v.enable) ksCfg.instances;

  mark = toString ksCfg.routingTable;
  table = toString ksCfg.routingTable;
  vpnIf = ksCfg.vpnInterface;

  # R15: nftables trifft `meta skuid <instance.uid>`. Registry-UID, Instanz-UID
  # und die UID des Unit-Benutzers müssen dieselbe Zahl sein.
  identitaeten = (import ../50-foundation/501-registry.nix { }).medinix.identitaeten;
  ableitung = (import ../50-foundation/500-ableitung.nix { }).medinix.foundation;
  regUidOf = n:
    let e = identitaeten.${n} or null; in
    if e == null then null else (ableitung.ableitung n e.num).uid;
  instUidOf = n: activeInstances.${n}.uid;
  unitUserOf = n: ((config.systemd.services.${n} or { }).serviceConfig or { }).User or n;
  sysUidOf = n: (config.users.users.${unitUserOf n} or { }).uid or null;
  identitaetsKette = lib.filter
    (n: !(regUidOf n == instUidOf n && sysUidOf n == instUidOf n))
    (lib.attrNames activeInstances);
  # Die mapAttrs unten erzeugen die Unit selbst — `hasAttr` waere deshalb immer wahr.
  # Geprueft wird stattdessen eine Eigenschaft, die dieses Modul NICHT setzt:
  # ein Startbefehl. Eine erzeugte Huelle ohne ExecStart kann nicht starten.
  ohneStart = lib.filter
    (n: let u = config.systemd.services.${n} or { };
        in (u.script or "") == ""
           && ((u.serviceConfig or { }).ExecStart or null) == null)
    (lib.attrNames activeInstances);

  interfaceAktiv = vpn.enable && !vpn.useExistingInterface;
  killswitchAktiv = activeInstances != { };

  v4Dns = lib.filter (d: !(lib.hasInfix ":" d)) ksCfg.dnsServers;
  v6Dns = lib.filter (d: lib.hasInfix ":" d) ksCfg.dnsServers;

  routendienst = lib.recursiveUpdate
    {
      "medinix-vpn-route" = {
        description = "medinix VPN Policy Routing";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        requires = [ "wireguard-${vpnIf}.service" "nftables.service" ];
        after = [ "network-online.target" "wireguard-${vpnIf}.service" "nftables.service" ];
        before = map (n: "${n}.service") (lib.attrNames activeInstances);
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "medinix-vpn-route-start" ''
            set -euo pipefail
            ip=${pkgs.iproute2}/bin/ip
            hexmark="$(printf '0x%x' ${mark})"
            $ip rule show | grep -Eq "fwmark (${mark}|$hexmark) lookup ${table}" \
              || $ip rule add fwmark ${mark} table ${table} priority 1000
            ${lib.concatMapStringsSep "\n" (name: ''
              uidStr="${toString activeInstances.${name}.uid}"
              $ip rule show | grep -Eq "uidrange $uidStr-$uidStr lookup ${table}" \
                || $ip rule add uidrange "$uidStr-$uidStr" table ${table} priority 900
            '') (lib.attrNames activeInstances)}
            $ip route replace unreachable default table ${table} metric 100
            src_ip=$($ip -4 addr show dev ${vpnIf} 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -n 1 || true)
            if [ -n "$src_ip" ]; then
              $ip route replace default dev ${vpnIf} table ${table} src $src_ip metric 10
            else
              $ip route replace default dev ${vpnIf} table ${table} metric 10
            fi
            $ip rule show | grep -Eq "fwmark (${mark}|$hexmark) lookup ${table}" \
              || { echo "FATAL: IPv4 policy rule missing" >&2; exit 1; }
            ${lib.optionalString ksCfg.ipv6 ''
              ${lib.concatMapStringsSep "\n" (name: let u = toString activeInstances.${name}.uid; in ''
                $ip -6 rule show | grep -Eq "uidrange ${u}-${u} lookup ${table}" \
                  || $ip -6 rule add uidrange "${u}-${u}" table ${table} priority 900
              '') (lib.attrNames activeInstances)}
              $ip -6 rule show | grep -Eq "fwmark (${mark}|$hexmark) lookup ${table}" \
                || $ip -6 rule add fwmark ${mark} table ${table} priority 1000
              $ip -6 route replace unreachable default table ${table} metric 100
              if $ip -6 addr show dev ${vpnIf} 2>/dev/null | grep -q inet6; then
                $ip -6 route replace default dev ${vpnIf} table ${table} metric 10
              fi
              $ip -6 rule show | grep -Eq "fwmark (${mark}|$hexmark) lookup ${table}" \
                || { echo "FATAL: IPv6 policy rule missing" >&2; exit 1; }
            ''}
          '';
        };
      };
    }
    (lib.mapAttrs (_name: _v: {
      requires = [ "medinix-vpn-route.service" ];
      after = [ "medinix-vpn-route.service" ];
      serviceConfig = {
        BindReadOnlyPaths = [
          "/etc/medinix-killswitch-resolv.conf:/etc/resolv.conf"
          "/etc/medinix-killswitch-nsswitch.conf:/etc/nsswitch.conf"
        ];
        InaccessiblePaths = [
          "-/run/nscd"
          "-/run/systemd/resolve"
          "-/run/dbus/system_bus_socket"
          "-/run/avahi-daemon"
          "-/run/caddy"
          "-/run/caddy-media"
          "-/run/pocket-id"
          "-/run/oauth2-proxy"
          "-/run/ntfy"
        ];
      };
    }) activeInstances);
in
{
  # _0 foundation
  options.medinix.vpn = {
    enable = lib.mkEnableOption "WireGuard-Interface durch den Flake";
    useExistingInterface = lib.mkEnableOption "bestehendes Interface weiterverwenden";
    interfaceName = lib.mkOption {
      type = lib.types.str;
      default = "wg0";
      description = "Name des WireGuard-Interfaces.";
    };
    privateKeyCredentialPath = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Pfad auf den versiegelten WireGuard-Schlüssel (systemd-creds).";
    };
    address = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Adressen des Interfaces (CIDR).";
    };
    listenPort = lib.mkOption {
      type = lib.types.nullOr lib.types.port;
      default = null;
      description = ''
        Fester UDP-Port des WireGuard-Listeners. null lässt den Kernel einen
        zufälligen Port vergeben — dann ist eine gepinnte Firewall-Regel nach
        dem nächsten Reboot tot (526 prüft das per Assertion).
      '';
    };
    dns = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "DNS-Server im Tunnel. Leer ist bei aktivem VPN ein Fehler.";
    };
    peer = {
      publicKey = lib.mkOption { type = lib.types.str; default = ""; };
      endpoint = lib.mkOption { type = lib.types.str; default = ""; };
      allowedIPs = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ "0.0.0.0/0" ]; };
      persistentKeepalive = lib.mkOption { type = lib.types.int; default = 25; };
    };
  };

  options.services.vpnKillSwitch = {
    vpnInterface = lib.mkOption { type = lib.types.str; default = ""; };
    routingTable = lib.mkOption { type = lib.types.int; default = 51820; };
    ipv6 = lib.mkEnableOption "IPv6 durch den Tunnel (sonst verworfen)";
    dnsServers = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; };
    instances = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          enable = lib.mkEnableOption "VPN-Einschluss dieses Dienstes";
          uid = lib.mkOption { type = lib.types.int; };
          allowedLanCidrs = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Ausdrücklich erlaubte LAN-Ziele.";
          };
          localAllow = lib.mkOption {
            type = lib.types.listOf lib.types.port;
            default = [ ];
            description = "Erlaubte ausgehende TCP-Ports auf 127.0.0.1. Leer = Zero-Trust.";
          };
        };
      });
      default = { };
    };
  };

  # _2 security
  config.services.vpnKillSwitch.vpnInterface = lib.mkIf interfaceAktiv (lib.mkDefault ifName);
  config.services.vpnKillSwitch.dnsServers = lib.mkIf interfaceAktiv (lib.mkDefault vpn.dns);

  config.networking.wireguard.interfaces.${ifName} = lib.mkIf interfaceAktiv {
    ips = vpn.address;
    privateKeyFile = credMount;
    listenPort = vpn.listenPort;
    allowedIPsAsRoutes = false;
    peers = lib.optional (vpn.peer.publicKey != "") {
      publicKey = vpn.peer.publicKey;
      endpoint = vpn.peer.endpoint;
      allowedIPs = vpn.peer.allowedIPs;
      persistentKeepalive = vpn.peer.persistentKeepalive;
    };
  };

  config.systemd.services = lib.mkMerge [
    (lib.mkIf interfaceAktiv {
      "wireguard-${ifName}" = {
        serviceConfig = {
          LoadCredentialEncrypted = [ "wg-private-key:${vpn.privateKeyCredentialPath}" ];
          Restart = "on-failure";
          RestartSec = "5s";
        };
      };
    })
    (lib.mkIf killswitchAktiv routendienst)
  ];

  config.networking.firewall.checkReversePath = lib.mkIf killswitchAktiv (lib.mkDefault "loose");
  config.networking.firewall.logReversePathDrops = lib.mkIf killswitchAktiv (lib.mkDefault true);

  config.networking.nftables.tables.medinix_vpn_mark =
    lib.mkIf (killswitchAktiv && config.networking.nftables.enable) {
      family = "inet";
      content = ''
        chain vpn_mark {
          type route hook output priority mangle;
          ${lib.concatMapStringsSep "\n" (name: ''
            meta skuid ${toString activeInstances.${name}.uid} jump mark_${name}
          '') (lib.attrNames activeInstances)}
        }
        ${lib.concatMapStringsSep "\n" (name: ''
          chain mark_${name} {
            ip daddr 127.0.0.0/8 counter return
            ip6 daddr ::1/128 counter return
            ${lib.optionalString (activeInstances.${name}.allowedLanCidrs != [ ]) ''
              ip daddr { ${lib.concatStringsSep ", " activeInstances.${name}.allowedLanCidrs} } accept
            ''}
            meta mark set ${mark}
          }
        '') (lib.attrNames activeInstances)}
      '';
    };

  config.networking.nftables.tables.medinix_vpn_filter =
    lib.mkIf (killswitchAktiv && config.networking.nftables.enable) {
      family = "inet";
      content = ''
        chain killswitch {
          type filter hook output priority 0; policy accept;
          ${lib.concatMapStringsSep "\n" (name: ''
            meta skuid ${toString activeInstances.${name}.uid} jump kill_${name}
          '') (lib.attrNames activeInstances)}
        }
        ${lib.concatMapStringsSep "\n" (name: ''
          chain kill_${name} {
            oifname "lo" ct state established,related ct direction reply counter accept
            ${lib.optionalString (activeInstances.${name}.localAllow != [ ]) ''
              oifname "lo" ip daddr 127.0.0.1 tcp dport { ${
                lib.concatMapStringsSep ", " toString activeInstances.${name}.localAllow
              } } counter accept
            ''}
            oifname "lo" counter drop
            ip daddr 127.0.0.0/8 counter drop
            ip6 daddr ::1/128 counter drop
            ${lib.optionalString (activeInstances.${name}.allowedLanCidrs != [ ]) ''
              ip daddr { ${lib.concatStringsSep ", " activeInstances.${name}.allowedLanCidrs} } accept
            ''}
            ${lib.optionalString (v4Dns != [ ]) ''
              ip daddr { ${lib.concatStringsSep ", " v4Dns} } udp dport 53 meta mark ${mark} oifname "${vpnIf}" accept
              ip daddr { ${lib.concatStringsSep ", " v4Dns} } tcp dport 53 meta mark ${mark} oifname "${vpnIf}" accept
            ''}
            ${lib.optionalString (ksCfg.ipv6 && v6Dns != [ ]) ''
              ip6 daddr { ${lib.concatStringsSep ", " v6Dns} } udp dport 53 meta mark ${mark} oifname "${vpnIf}" accept
              ip6 daddr { ${lib.concatStringsSep ", " v6Dns} } tcp dport 53 meta mark ${mark} oifname "${vpnIf}" accept
            ''}
            udp dport { 53, 853, 5353 } counter drop
            tcp dport { 53, 853 } counter drop
            ${lib.optionalString (!ksCfg.ipv6) ''
              meta nfproto ipv6 counter drop
            ''}
            meta mark ${mark} oifname "${vpnIf}" accept
            counter drop
          }
        '') (lib.attrNames activeInstances)}
      '';
    };

  config.environment.etc."medinix-killswitch-resolv.conf".text =
    lib.mkIf killswitchAktiv
      (lib.concatMapStrings (dns: "nameserver ${dns}\n") ksCfg.dnsServers
       + "options timeout:2 attempts:2 single-request\n");

  config.environment.etc."medinix-killswitch-nsswitch.conf".text = lib.mkIf killswitchAktiv ''
    passwd: files
    group:  files
    shadow: files
    hosts:  files dns
  '';

  # _9 guardrails
  config.assertions = lib.mkMerge [
    (lib.mkIf interfaceAktiv [
      {
        assertion = vpn.privateKeyCredentialPath != null;
        message = ''
          [medinix] vpn.enable ohne useExistingInterface braucht einen versiegelten
          Schlüssel in vpn.privateKeyCredentialPath.
        '';
      }
      {
        assertion = vpn.dns != [ ];
        message = "[medinix] vpn.dns darf bei aktivem VPN nicht leer sein (DNS-Leak).";
      }
      {
        assertion = vpn.peer.publicKey != "";
        message = "[medinix] Ein peerloses WireGuard-Interface trägt keinen Verkehr.";
      }
      {
        assertion = vpn.peer.endpoint != "";
        message = "[medinix] Ein Peer ohne Endpoint scheitert erst zur Laufzeit.";
      }
    ])
    (lib.mkIf killswitchAktiv [
      {
        assertion = ksCfg.dnsServers != [ ];
        message = "[vpnKillSwitch] dnsServers darf nicht leer sein (DNS-Leak über 127.0.0.1).";
      }
      {
        assertion = ksCfg.vpnInterface != "";
        message = "[vpnKillSwitch] vpnInterface muss gesetzt sein, wenn Instanzen aktiv sind.";
      }
      {
        assertion = ohneStart == [ ];
        message = ''
          [vpnKillSwitch] Instanz ohne eigenen Dienst: ${lib.concatStringsSep ", " ohneStart}.
          Die Killswitch-Erweiterung erzeugt nur eine Hülle; jede Instanz braucht eine
          gleichnamige Unit mit Startbefehl (`script` oder `serviceConfig.ExecStart`).
        '';
      }
      {
        assertion = identitaetsKette == [ ];
        message = ''
          [vpnKillSwitch] Identitätskette gebrochen: registry.num == instance.uid ==
          users.<unit-user>.uid. Betroffen: ${lib.concatStringsSep ", " identitaetsKette}
        '';
      }
      {
        assertion = ksCfg.ipv6 || !(config.networking.enableIPv6 or false);
        message = "[vpnKillSwitch] IPv6 ist an, aber der Tunnel nicht: fail-open. ipv6 = true setzen.";
      }
      {
        assertion = !(lib.elem "medinix-vpn-route" (lib.attrNames activeInstances));
        message = "[vpnKillSwitch] Instanzname 'medinix-vpn-route' kollidiert mit dem Routendienst.";
      }
      {
        assertion = config.networking.firewall.checkReversePath != true;
        message = "[mediNix/vpn] checkReversePath = true verwirft asymmetrische Pakete im Tunnel.";
      }
      {
        assertion = config.networking.nftables.enable;
        message = "[vpnKillSwitch] Aktive Instanzen brauchen networking.nftables.enable = true.";
      }
    ])
  ];
}
