# ---
# id: "vpn"
# kind: module
# num: 525
# title: "WireGuard Interface, Policy Routing & Killswitch (52-security)"
# status: active
# anchors: ["bulkhead", "poka-yoke", "defense-in-depth"]
# upstream: "intern"
# provides: ["vpn"]
# ---
# Kanonisches VPN-Modul (ADR-52, ADR-0011): WireGuard + Killswitch fuer
# Manifest-Dienste mit egress = "vpn". Der Dienst wird ueber Manifest +
# Programmregister gefunden (Schluessel = nixpkgs-Bezeichnung, package),
# nie ueber handverdrahtete UID/Port/Instanz-Option. Leiter: Kernel
# (WireGuard, nft skuid, RPDB uidrange, cgroup-BPF in 539) > systemd
# (networkd, LoadCredentialEncrypted) > nixpkgs (Ableitung) > Go (Doctor).
# Ein Selektor (uidrange) statt dreier Selektoren fuer dieselbe UID.
{
  config,
  lib,
  ...
}:
let
  cfg = config.medinix;
  inherit (cfg) vpn;
  ifName = vpn.interfaceName;
  credMount = "/run/credentials/wireguard-${ifName}.service/wg-private-key";
  pskCredMount = "/run/credentials/wireguard-${ifName}.service/wg-preshared-key";
  vpnIf =
    if vpn.interface != "" then
      vpn.interface
    else if vpn.enable && !vpn.useExistingInterface then
      ifName
    else
      "";
  dnsServers = if vpn.dns != [ ] then vpn.dns else vpn.dnsServers;
  ipv6 = config.networking.enableIPv6 or false;
  df = import ../lib/framework.nix { inherit lib; };
  register = import ../lib/programm-register.nix;
  manifest = config.medinix.manifest or { };
  services = df.deriveServicesWithRoot (config.medinix.host.stateRoot or "/var/lib") manifest;
  confined = lib.filterAttrs (
    _n: m: cfg.enable && cfg.usenet-confinement.enable && m.enable && (m.egress or "direct") == "vpn"
  ) manifest;
  confinedNames = lib.attrNames confined;
  confinedServices = lib.mapAttrs (n: _m: services.${n}) confined;
  # Routing-Tabelle aus eigener Modulnummer (525 -> 5250), kein mark=table.
  table = (df.deriveIdentity "vpn" 525).derivedPort;
  unitUserOf =
    svc: ((config.systemd.services.${svc.unitName} or { }).serviceConfig or { }).User or svc.unitName;
  identityBroken = lib.filter (
    n:
    let
      svc = confinedServices.${n};
    in
    !(lib.hasAttr svc.unitName config.systemd.services)
    || (config.users.users.${unitUserOf svc} or { }).uid or null != svc.uid
  ) confinedNames;
  registerBroken = lib.filter (n: (register.programs.${n}.package or null) != n) confinedNames;
  srcOf =
    v6:
    let
      hits = lib.filter (a: lib.hasInfix ":" a == v6) vpn.address;
    in
    if hits == [ ] then null else lib.head (lib.splitString "/" (lib.head hits));
  v4Dns = lib.filter (d: !(lib.hasInfix ":" d)) dnsServers;
  v6Dns = lib.filter (d: lib.hasInfix ":" d) dnsServers;
  # Runtime-Pfade aller anderen Manifest-Dienste, abgeleitet statt Handliste.
  otherRuntimePaths = map (n: "-/run/${services.${n}.unitName}") (
    lib.filter (n: !(lib.elem n confinedNames)) (lib.attrNames services)
  );
in
{
  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && vpn.enable && !vpn.useExistingInterface) {
      assertions = [
        {
          assertion = vpn.privateKeyCredentialPath != null;
          message = "[mediNix/525] vpn.enable ohne privateKeyCredentialPath: TPM-sealed .cred setzen oder useExistingInterface = true (ADR-52).";
        }
        {
          assertion = vpn.address != [ ];
          message = "[mediNix/525] medinix.vpn.address darf bei aktivem WireGuard-Interface nicht leer sein.";
        }
        {
          assertion = vpn.peer.endpoint != "";
          message = "[mediNix/525] medinix.vpn.peer.endpoint ist leer — Tunnel baut keinen Handshake auf.";
        }
        {
          assertion = vpn.peer.allowedIPs != [ ];
          message = "[mediNix/525] medinix.vpn.peer.allowedIPs ist leer — Cryptokey-Routing verwirft alle Pakete.";
        }
        {
          assertion = vpn.privateKeyCredentialPath != vpn.peer.presharedKeyCredentialPath;
          message = "[mediNix/525] privateKeyCredentialPath und presharedKeyCredentialPath sind identisch (Copy-Paste-Fehler).";
        }
        {
          assertion = vpn.peer.publicKey != "";
          message = "[mediNix/525] vpn.peer.publicKey ist leer — peerloses Interface traegt keinen Verkehr (ADR-52).";
        }
      ];
      medinix.vpn.interface = lib.mkDefault ifName;
      medinix.vpn.dnsServers = lib.mkDefault vpn.dns;
      networking.wireguard.interfaces.${ifName} = {
        ips = vpn.address;
        privateKeyFile = credMount;
        allowedIPsAsRoutes = false;
        listenPort = if vpn.listenPort != null then vpn.listenPort else 0;
        peers = lib.optional (vpn.peer.publicKey != "") (
          {
            publicKey = vpn.peer.publicKey;
            endpoint = vpn.peer.endpoint;
            allowedIPs = vpn.peer.allowedIPs;
            persistentKeepalive = vpn.peer.persistentKeepalive;
          }
          // lib.optionalAttrs (vpn.peer.presharedKeyCredentialPath != null) {
            presharedKeyFile = pskCredMount;
          }
        );
      };
      systemd.services."wireguard-${ifName}".serviceConfig = {
        LoadCredentialEncrypted = [ "wg-private-key:${vpn.privateKeyCredentialPath}" ]
        ++ lib.optional (
          vpn.peer.presharedKeyCredentialPath != null
        ) "wg-preshared-key:${vpn.peer.presharedKeyCredentialPath}";
        Restart = "on-failure";
        RestartSec = "5s";
      };
    })

    # PSK-Pflicht fuer ALLE aktiven Peers (einzige Stelle).
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = lib.all (
            ifaceName:
            lib.all (
              peer:
              let
                managedOverride =
                  cfg.vpn.enable
                  && !cfg.vpn.useExistingInterface
                  && ifaceName == ifName
                  && (peer.publicKey or "") == cfg.vpn.peer.publicKey
                  && cfg.vpn.peer.allowMissingPresharedKey;
              in
              managedOverride || (peer.presharedKeyFile or null) != null
            ) ((config.networking.wireguard.interfaces.${ifaceName} or { }).peers or [ ])
          ) (builtins.attrNames (config.networking.wireguard.interfaces or { }));
          message = "[mediNix/525] Jeder aktive WireGuard-Peer braucht presharedKeyFile != null (HNDL-Schutz, PP-26-4956) oder hostseitig allowMissingPresharedKey.";
        }
      ];
    })

    (lib.mkIf (confined != { }) {
      assertions = [
        {
          assertion = dnsServers != [ ];
          message = "[mediNix/525] medinix.vpn.dns darf bei aktivem Confinement nicht leer sein (DNS-Leak ueber 127.0.0.1).";
        }
        {
          assertion = vpnIf != "";
          message = "[mediNix/525] Kein VPN-Interface: medinix.vpn.interface setzen oder vpn.enable = true.";
        }
        {
          assertion = !ipv6 || v6Dns != [ ];
          message = "[mediNix/525] IPv6 ist aktiv, aber kein IPv6-DNS in medinix.vpn.dns (R16 fail-open). IPv6-DNS setzen oder networking.enableIPv6 = false.";
        }
        {
          assertion =
            !ipv6 || vpn.useExistingInterface || lib.any (cidr: lib.hasInfix ":" cidr) vpn.peer.allowedIPs;
          message = "[mediNix/525] IPv6 aktiv, aber kein IPv6-CIDR in vpn.peer.allowedIPs.";
        }
        {
          assertion = identityBroken == [ ];
          message = "[mediNix/525] R15 identity chain broken: Unit-User-UID != abgeleitete Manifest-UID fuer: ${lib.concatStringsSep ", " identityBroken}";
        }
        {
          assertion = registerBroken == [ ];
          message = "[mediNix/525] Confined Dienst ohne nixpkgs-Bezeichnung im Programmregister (Manifest-Schluessel != package): ${lib.concatStringsSep ", " registerBroken}";
        }
        {
          assertion = config.networking.firewall.checkReversePath != true;
          message = "[mediNix/525] checkReversePath = true (strict) verwirft asymmetrische WireGuard-Pakete; 'loose' oder false noetig.";
        }
        {
          assertion = config.networking.nftables.enable;
          message = "[mediNix/525] Confinement braucht networking.nftables.enable = true, sonst wird die Killswitch-Tabelle nie geladen (ADR-52).";
        }
      ];
      networking.firewall.checkReversePath = lib.mkDefault "loose";
      networking.firewall.logReversePathDrops = lib.mkDefault true;

      networking.nftables.tables.medinix_vpn_filter = lib.mkIf config.networking.nftables.enable {
        family = "inet";
        content = ''
          chain killswitch {
            type filter hook output priority 0; policy accept;
            ${lib.concatMapStringsSep "\n" (
              n: "meta skuid ${toString confinedServices.${n}.uid} jump kill_${n}"
            ) confinedNames}
          }
          ${lib.concatMapStringsSep "\n" (
            n:
            let
              svc = confinedServices.${n};
            in
            ''
              chain kill_${n} {
                oifname "lo" ct state established,related ct direction reply counter accept
                ${lib.optionalString (svc.port != null) ''
                  oifname "lo" ip daddr ${svc.ip} tcp dport ${toString svc.port} counter accept
                ''}
                oifname "lo" counter drop
                ip daddr 127.0.0.0/8 counter drop
                ip6 daddr ::1/128 counter drop
                ${lib.optionalString (v4Dns != [ ]) ''
                  ip daddr { ${lib.concatStringsSep ", " v4Dns} } udp dport 53 oifname "${vpnIf}" accept
                  ip daddr { ${lib.concatStringsSep ", " v4Dns} } tcp dport 53 oifname "${vpnIf}" accept
                ''}
                ${lib.optionalString (ipv6 && v6Dns != [ ]) ''
                  ip6 daddr { ${lib.concatStringsSep ", " v6Dns} } udp dport 53 oifname "${vpnIf}" accept
                  ip6 daddr { ${lib.concatStringsSep ", " v6Dns} } tcp dport 53 oifname "${vpnIf}" accept
                ''}
                udp dport { 53, 853, 5353 } counter drop
                tcp dport { 53, 853 } counter drop
                ${lib.optionalString (!ipv6) "meta nfproto ipv6 counter drop"}
                oifname "${vpnIf}" accept
                counter drop
              }
            ''
          ) confinedNames}
        '';
      };

      # Kernel-RPDB per systemd-networkd statt Shell-Service. unreachable ist
      # Pflicht (sonst Durchfall in main-Tabelle = Leak). Verschwindet das
      # wg-Interface, nimmt networkd Regeln zurueck; fail-closed tragen dann
      # RestrictNetworkInterfaces (539) + nft-Drop. VM-Test wg-down = Tor.
      systemd.network.enable = lib.mkDefault true;
      systemd.network.networks."30-vpn" = {
        matchConfig.Name = vpnIf;
        networkConfig = {
          DHCP = "no";
          IPv6AcceptRA = false;
          LinkLocalAddressing = "no";
        };
        routes = [
          (
            {
              Destination = "0.0.0.0/0";
              Table = table;
              Metric = 10;
            }
            // lib.optionalAttrs (srcOf false != null) { PreferredSource = srcOf false; }
          )
          {
            Destination = "0.0.0.0/0";
            Type = "unreachable";
            Table = table;
            Metric = 100;
          }
        ]
        ++ lib.optionals ipv6 [
          (
            {
              Destination = "::/0";
              Table = table;
              Metric = 10;
            }
            // lib.optionalAttrs (srcOf true != null) { PreferredSource = srcOf true; }
          )
          {
            Destination = "::/0";
            Type = "unreachable";
            Table = table;
            Metric = 100;
          }
        ];
        routingPolicyRules = lib.concatMap (
          n:
          let
            uid = toString confinedServices.${n}.uid;
          in
          [
            {
              User = uid;
              Table = table;
              Priority = 900;
              Family = "ipv4";
            }
          ]
          ++ lib.optional ipv6 {
            User = uid;
            Table = table;
            Priority = 900;
            Family = "ipv6";
          }
        ) confinedNames;
      };

      systemd.services = lib.mapAttrs' (
        _n: svc:
        lib.nameValuePair svc.unitName {
          bindsTo = [ "wireguard-${vpnIf}.service" ];
          after = [
            "systemd-networkd.service"
            "wireguard-${vpnIf}.service"
            "nftables.service"
          ];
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
            ]
            ++ otherRuntimePaths;
          };
        }
      ) confinedServices;

      environment.etc."medinix-killswitch-resolv.conf".text =
        lib.concatMapStrings (dns: "nameserver ${dns}\n") dnsServers
        + "options timeout:2 attempts:2 single-request\n";
      environment.etc."medinix-killswitch-nsswitch.conf".text = ''
        passwd: files
        group:  files
        shadow: files
        hosts:  files dns
      '';
    })
  ];
}
