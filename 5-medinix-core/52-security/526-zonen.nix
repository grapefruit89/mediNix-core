# ---
# id: "zonen"
# kind: module
# num: 526
# title: "Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad"
# status: draft
# anchors: ["defense-in-depth", "least-privilege"]
# upstream: "intern"
# provides: ["zonen"]
# ---
#
# WARUM DIESE DATEI EXISTIERT
# ---------------------------
# Gemessen am 2026-11-30: networking.firewall.enable = false, keine
# INPUT-Kette, kein Default-Deny. Die einzigen nft-Tabellen sind der VPN-
# Killswitch (output) und der VPN-Mark (route/mangle). Die Zonenpruefung
# LAN/VPN/WAN findet heute ausschliesslich in Caddy statt (remote_ip) -- SSH
# und Jellyfin kennen sie nicht.
#
# BESONDERHEIT DES VPN-PFADS
# --------------------------
# Der WireGuard-Peer hat `allowedIPs = 0.0.0.0/0`. WireGuard prueft die
# Quell-IP eines Pakets gegen diese Liste -- bei 0.0.0.0/0 ist JEDE Quelle
# erlaubt, auch einzelne LAN-Hosts. rp_filter=2 laesst eine gefaelschte LAN-Quelle
# durch, weil sie ueber das LAN-Interface erreichbar waere. Ohne INPUT-Filter wuerde Caddy
# sie als @lan einstufen und ohne SSO durchlassen. Regel 8 schliesst das.
#
# VORAUSSETZUNG (per Assertion erzwungen)
# ---------------------------------------
# WireGuard lauscht ohne expliziten listenPort auf einem ZUFAELLIGEN Port
# (gemessen: 38417, per Kernel zugewiesen). Nach einem Reboot waere eine
# gepinnte Port-Regel tot. Deshalb setzt der Host:
#
#   medinix.vpn.listenPort = 38417;   # -> networking.wireguard.interfaces.*.listenPort
#
# Ist der Wert null und vpn.enable = true, bricht die Evaluation ab.
# Ohne diese Zeile wuerde der Tunnel weiterhin ueber Regel 3
# (established,related) funktionieren -- ein Peer-initiierter Handshake
# aber verworfen. Fail-closed heisst hier: Port pinnen.
#
# NICHT TEIL DIESER DATEI
# -----------------------
# - forward/nat: ip_forward = 0, es gibt nichts zu filtern. Bleibt so, bis
#   Container dazukommen.
# - output: der VPN-Killswitch (525-vpn.nix) deckt UID-scoped Ausgaenge ab.
# - ARP: eigene nft-Familie (`arp`), wird von `inet` nicht beruehrt.
{ config, lib, ... }:

let
  cfg = config.medinix.security.zones;

  vpn =
    config.medinix.vpn or {
      enable = false;
      interface = null;
    };

  # Kein `toString null`: die Assertion soll greifen, nicht eine
  # Typkoercion. Der Platzhalter macht den Fehler in der Ausgabe sichtbar.
  lanIf = if cfg.lanInterface == null then "MISSING_LAN_INTERFACE" else cfg.lanInterface;

  lanCidrSet = "{ ${lib.concatStringsSep ", " cfg.lanCidrs} }";
  tcpPortSet = "{ ${lib.concatMapStringsSep ", " toString cfg.tcpPorts} }";
  wgPortSet = "{ ${lib.concatMapStringsSep ", " toString cfg.wireguardUdpPorts} }";

  vpnDrops = lib.concatMapStringsSep "\n" (i: ''iifname "${i}" counter drop'') cfg.vpnInterfaces;

  # Quelladressen, die ueber einen Ausgangstunnel niemals legitim ankommen
  # koennen. Bewusst NICHT enthalten: 10/8, 172.16/12, 100.64/10 und
  # 198.18/15 -- dafuer gibt es keinen Beleg, dass der Provider sie nicht
  # intern verwendet (die Tunnel-DNS des Providers liegt in einem solchen Bereich).
  # Die eigene Tunnel-Adresse wird mitgesperrt: sie kann nie Quelle sein.
  wgForbiddenSet = "{ ${
    lib.concatStringsSep ", " (cfg.vpnForbiddenSources ++ (vpn.address or [ ]))
  } }";

  vpnBogonDrops = lib.concatMapStringsSep "\n" (
    i: ''iifname "${i}" ip saddr ${wgForbiddenSet} counter drop''
  ) cfg.vpnInterfaces;

  vpnDesc = if cfg.vpnInterfaces == [ ] then "keine" else lib.concatStringsSep ", " cfg.vpnInterfaces;
in
{
  # _0 foundation
  options.medinix.security.internalCidrs = {
    v4 = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "127.0.0.0/8"
        "10.0.0.0/8"
        "172.16.0.0/12"
        "192.168.0.0/16"
        "169.254.0.0/16"
        "100.64.0.0/10"
      ];
      description = ''
        Nicht-oeffentliche Quellnetze — die EINZIGE Quelle fuer „intern".
        Genutzt von 516 (CrowdSec-Ausnahme), 527 (Port 22) und 528 (GeoIP).
        Loopback, RFC 1918, Link-Local und CGNAT (Tailscale/Headscale,
        Router-WireGuard). Ein leeres oder verkuerztes Set ist ein
        Aussperr-Risiko; 527 prueft die Kernnetze als Build-Bedingung.
      '';
    };

    v6 = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "::1/128"
        "fc00::/7"
        "fe80::/10"
      ];
      description = ''
        IPv6-Pendant. `fc00::/7` umfasst ULA (`fd00::/8`) und damit auch
        Tailscale (`fd7a:115c:a1e0::/48`); `fe80::/10` ist Link-Local.
      '';
    };
  };

  options.medinix.security.zones = {
    enable = lib.mkEnableOption "interface-gebundene Zonen-Firewall (Default-Deny im INPUT-Pfad)";

    lanInterface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "lan0";
      description = ''
        Interface, an dem die LAN-Zone haengt. Bewusst kein Default: eine
        falsch geratene Schnittstelle wuerde entweder alles sperren oder
        nichts schuetzen. Ist `enable = true` und der Wert null, bricht die
        Evaluation mit einer Assertion ab (fail-closed).
      '';
    };

    lanCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "192.0.2.0/24" ];
      description = ''
        Zulaessige Quellnetze auf dem LAN-Interface. Bewusst eng: eine
        RFC1918-Adresse ist kein Vertrauensnachweis, sondern nur dann,
        wenn sie auch ueber dieses Interface erreichbar ist.
      '';
    };

    tcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [
        22 # OpenSSH
        80 # caddy-media (Ingress)
        5510 # Jellyfin direkt (Entscheid 2026-11-30: vorerst erlaubt)
      ];
      description = "Dienste, die aus der LAN-Zone erreichbar sein duerfen.";
    };

    allowMdns = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Avahi/mDNS (UDP 5353) im LAN erlauben. Default-Deny macht auch
        bisher implizit erreichbare Dienste zu einer bewussten Entscheidung.
        Auf false setzen, wenn .local-Aufladung nicht gebraucht wird.
      '';
    };

    vpnInterfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = lib.optional ((vpn.enable or false) && ((vpn.interface or null) != null)) (
        vpn.interface or null
      );
      defaultText = lib.literalExpression "optional config.medinix.vpn.enable config.medinix.vpn.interface";
      description = ''
        Tunnel-Interfaces. Sie sind AUSGAENGE, keine Client-Zonen: eingehend
        bleibt nur Rueckverkehr (established,related) erlaubt. Neue
        Verbindungen aus dem Tunnel zum Host werden verworfen.
      '';
    };

    wireguardUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = lib.optional ((vpn.listenPort or null) != null) (vpn.listenPort or null);
      defaultText = lib.literalExpression ''
        optional (config.medinix.vpn.listenPort != null) config.medinix.vpn.listenPort
      '';
      description = ''
        UDP-Ports des WireGuard-Listeners. Wird aus
        `medinix.vpn.listenPort` abgeleitet -- bewusst nicht doppelt gepflegt,
        damit Firewall und Interface nicht auseinanderdriften koennen.

        Ist der Wert leer, hat der Tunnel keinen festen Port. Dann greift nur
        noch Regel 3 (established,related): der Ausgang funktioniert, ein
        Peer-initiierter Handshake wuerde aber verworfen. Die Assertion unten
        verhindert genau diesen Zustand.
      '';
    };

    icmpEchoRate = lib.mkOption {
      type = lib.types.str;
      default = "5/second";
      description = "Rate-Limit fuer ICMP echo-request aus dem LAN.";
    };

    extraLanInputRules = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Zusaetzliche eng gefasste LAN-nftables-Regeln (z. B. CIDR-gepinnter Ingest/Scrape) in chain input.";
    };

    vpnForbiddenSources = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "0.0.0.0/8" # "this network" -- nie eine gueltige Quelle
        "127.0.0.0/8" # Loopback
        "169.254.0.0/16" # Link-Local
        "192.168.0.0/16" # unser LAN
        "224.0.0.0/4" # Multicast
      ];
      description = ''
        Quelladressen, die auf einem Tunnel-Interface vor der
        `established,related`-Regel verworfen werden.

        Hintergrund: der WireGuard-Peer hat `allowedIPs = 0.0.0.0/0` und darf
        damit jede Quelladresse behaupten. Ohne diese Regel wuerde ein Paket
        mit behaupteter LAN-Quelle die Established-Pruefung passieren, wenn
        ein passender Conntrack-Eintrag existiert.

        Bewusst NICHT in der Liste: 10.0.0.0/8, 172.16.0.0/12, 100.64.0.0/10
        und weitere vom Provider intern genutzte Bereiche. Fuer diese gibt
        es keinen Beleg, dass der VPN-Anbieter sie nicht intern nutzt -- die
        Tunnel-DNS liegt ebenfalls dort. Ein pauschales RFC1918-Drop wuerde
        den DNS-Verkehr durch den Tunnel toeten.

        Die eigene Tunnel-Adresse (medinix.vpn.address) wird automatisch
        ergaenzt.
      '';
    };
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      networking.nftables.tables.medinix_zonen = {
        family = "inet";
        content = ''
          chain input {
            type filter hook input priority filter; policy drop;

            # 1) Unmoegliche Zustaende (kaputte Handshakes, out-of-window)
            ct state invalid counter drop

            # 1b) DHCP-Client-Antworten vor jedem IP-Subnetz-Filter: ein
            #     Broadcast-DHCPOFFER nach Carrier-Loss hat keine quellnahe
            #     Unicast-Adresse fuer den spaeteren LAN-CIDR-Abgleich.
            iifname "${lanIf}" udp sport 67 udp dport 68 counter accept
            iifname "${lanIf}" udp sport 547 udp dport 546 counter accept

            # 2) Loopback zuerst: lokale Prozesse loesen localhost ggf. auf ::1
            #    auf und duerfen nicht vom IPv6-Drop darunter getroffen werden.
            iifname "lo" counter accept

            # 3) IPv6 ist deaktiviert (networking.enableIPv6 = false) und wird
            #    nach Loopback VOLLSTAENDIG gesperrt -- vor Rueckverkehr.
            #    Nach `established` waeren etablierte IPv6-Verbindungen und ::1
            #    weiterhin erlaubt; die dokumentierte Policy waere dann nur
            #    teilweise durchgesetzt.
            meta nfproto ipv6 counter drop

            # 4) Tunnel-Quellen, die es nicht geben kann (LAN, Loopback,
            #    Link-Local, Multicast, eigene Tunnel-Adresse).
            #    MUSS vor der Established-Regel stehen: sonst passiert eine
            #    behauptete LAN-Quelle den Tunnel, sobald ein passender
            #    Conntrack-Eintrag existiert (allowedIPs = 0.0.0.0/0).
          ${lib.optionalString (cfg.vpnInterfaces != [ ]) vpnBogonDrops}

            # 5) Rueckverkehr. Deckt AUCH den VPN-Ausgang ab: die Antworten
            #    auf Sabnzbd-Verbindungen sind established und passieren hier,
            #    bevor Regel 6 den Tunnel dichtmacht.
            ct state established,related counter accept

            # 6) Tunnel sind Ausgaenge, keine Client-Zonen: ${vpnDesc}
            #    Nur Rueckverkehr (Regel 5) kommt durch.
          ${lib.optionalString (cfg.vpnInterfaces != [ ]) vpnDrops}

            # 7) ICMP-Fehler fuer Path-MTU-Discovery. Kein Ping -- nur die
            #    Meldungen, ohne die grosse Pakete (VPN, TLS) haengen bleiben.
            ip protocol icmp icmp type { destination-unreachable, time-exceeded, parameter-problem } counter accept

            # 8) WireGuard-Transport zum lokalen Listener.
            #    Die Endpoint-IP ist ABSICHTLICH nicht gepinnt: ob eine
            #    Endpoint-IP dauerhaft stabil ist, ist nicht belegbar (kein
            #    DNS-Name, keine Historie). Ein IP-Pin wuerde den Tunnel nach
            #    einem Endpoint-Wechsel stillschweigend toeten. Die
            #    Peer-Authentifizierung macht WireGuard kryptografisch, nicht
            #    die Firewall.
            ${lib.optionalString (cfg.wireguardUdpPorts != [ ]) ''
              iifname "${lanIf}" udp dport ${wgPortSet} counter accept
            ''}

            # 9) Spoofing-Schutz: auf dem LAN-Interface darf nur das LAN als
            #    Quelle auftreten.
            iifname "${lanIf}" ip saddr != ${lanCidrSet} counter drop

            # 10) LAN-Dienste
            ${lib.optionalString (cfg.tcpPorts != [ ]) ''
              iifname "${lanIf}" tcp dport ${tcpPortSet} counter accept
            ''}
          ${lib.optionalString cfg.allowMdns ''iifname "${lanIf}" udp dport 5353 counter accept''}
          ${lib.concatMapStringsSep "\n" (r: ''iifname "${lanIf}" ${r}'') cfg.extraLanInputRules}

            # 11) Diagnose: Ping aus dem LAN, gebremst. Steht NACH Regel 9,
            #     damit nur echte LAN-Quellen pingen koennen.
            iifname "${lanIf}" icmp type echo-request limit rate ${cfg.icmpEchoRate} burst 10 packets counter accept

            # 12) Alles Uebrige: verwerfen und zaehlen.
            counter drop
          }
        '';
      };
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = cfg.lanInterface != null;
          message = ''
            [mediNix/zones] security.zones.enable = true ohne lanInterface.
            Ohne bekannte Schnittstelle gibt es keine Zone -- fail-closed
            statt raten.
          '';
        }
        {
          assertion = config.networking.nftables.enable;
          message = ''
            [mediNix/zones] Braucht networking.nftables.enable = true,
            sonst wird die Tabelle deklariert, aber nie geladen.
          '';
        }
        {
          assertion = !config.networking.firewall.enable;
          message = ''
            [mediNix/zones] networking.firewall.enable ist gesetzt. Dann
            existieren ZWEI input-Ketten mit eigener Policy; die ACCEPTs
            dieser Tabelle wuerden von der zweiten Kette wieder verworfen.
            Entweder das NixOS-Firewall-Modul ODER diese Zonen-Tabelle.
          '';
        }
        {
          assertion = cfg.lanCidrs != [ ];
          message = ''
            [mediNix/zones] security.zones.enable = true ohne lanCidrs.
            Ohne LAN-Quellnetze wuerde Regel 9 ein leeres Set rendern und
            nft -c brechen -- fail-closed statt ungueltiger Syntax.
          '';
        }
        {
          # Fail-closed: ohne festen ListenPort waere die Transport-Regel nach
          # dem naechsten Reboot wirkungslos, weil der Kernel einen zufaelligen
          # Port vergibt. Nur der Host selbst kann das Interface vorgeben
          # (useExistingInterface = true) -- dann ist der Port nicht unsere
          # Zustaendigkeit.
          assertion =
            !(vpn.enable or false) || (vpn.useExistingInterface or false) || ((vpn.listenPort or null) != null);
          message = ''
            [mediNix/zones] medinix.vpn.enable = true, aber
            medinix.vpn.listenPort ist null. Der Kernel vergibt dann bei jedem
            Start einen zufaelligen UDP-Port; die Transport-Regel dieser
            Firewall waere nach dem naechsten Reboot wirkungslos.
            Fix: medinix.vpn.listenPort = <gemessener Port>; (Beispielwert: 38417).
          '';
        }
      ];
    })
  ];
}
