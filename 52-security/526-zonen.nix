# ---
# id: "526-zonen"
# title: "Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad"
# domain: 52
# folder: 52-security
# status: draft
# complexity: 3
# last_reviewed: 2026-11-30
# provides: ["zonen-input-filter"]
# requires: ["50-core/registry", "52-security/525-vpn"]
# ports: []
# upstream_docs: []
# forum_links: []
# upstream_github: ""
# nixpkgs_attr: ""
# state_dir: ""
# uds_socket: false
# systemd_hardened: false
# links:
#   adr: ADR-526
# anchors: ["defense-in-depth", "least-privilege", "fail-closed"]
# ---
#
# WARUM DIESE DATEI EXISTIERT
# ---------------------------
# Gemessen am 2026-11-30 auf q958: networking.firewall.enable = false, keine
# INPUT-Kette, kein Default-Deny. Die einzigen nft-Tabellen sind der VPN-
# Killswitch (output) und der VPN-Mark (route/mangle). Die Zonenpruefung
# LAN/VPN/WAN findet heute ausschliesslich in Caddy statt (remote_ip) -- SSH
# und Jellyfin kennen sie nicht.
#
# BESONDERHEIT DES VPN-PFADS
# --------------------------
# Der WireGuard-Peer hat `allowedIPs = 0.0.0.0/0`. WireGuard prueft die
# Quell-IP eines Pakets gegen diese Liste -- bei 0.0.0.0/0 ist JEDE Quelle
# erlaubt, auch 192.168.2.5. rp_filter=2 laesst eine gefaelschte LAN-Quelle
# durch, weil sie ueber eno1 erreichbar waere. Ohne INPUT-Filter wuerde Caddy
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

  vpnDesc = if cfg.vpnInterfaces == [ ] then "keine" else lib.concatStringsSep ", " cfg.vpnInterfaces;
in
{
  options.medinix.security.zones = {
    enable = lib.mkEnableOption "interface-gebundene Zonen-Firewall (Default-Deny im INPUT-Pfad)";

    lanInterface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "eno1";
      description = ''
        Interface, an dem die LAN-Zone haengt. Bewusst kein Default: eine
        falsch geratene Schnittstelle wuerde entweder alles sperren oder
        nichts schuetzen. Ist `enable = true` und der Wert null, bricht die
        Evaluation mit einer Assertion ab (fail-closed).
      '';
    };

    lanCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "192.168.2.0/24" ];
      example = [ "192.168.2.0/24" ];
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
  };

  config = lib.mkIf cfg.enable {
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
          Fix: medinix.vpn.listenPort = <gemessener Port>; (auf q958: 38417).
        '';
      }
    ];

    networking.nftables.tables.medinix_zonen = {
      family = "inet";
      content = ''
        chain input {
          type filter hook input priority filter; policy drop;

          # 1) Unmoegliche Zustaende (kaputte Handshakes, out-of-window)
          ct state invalid counter drop

          # 2) Loopback: blocky:53, exportarr:8532, Sonarr:5320, Helper:5410
          iifname "lo" counter accept

          # 3) Rueckverkehr. Deckt AUCH den VPN-Ausgang ab: die Antworten
          #    auf Sabnzbd-Verbindungen sind established und passieren hier,
          #    bevor Regel 5 den Tunnel dichtmacht.
          ct state established,related counter accept

          # 4) IPv6 ist deaktiviert (networking.enableIPv6 = false). Trotzdem
          #    explizit dicht, damit ein spaeteres Aktivieren nicht still
          #    die Zonen umgeht.
          meta nfproto ipv6 counter drop

          # 5) Tunnel sind Ausgaenge, keine Client-Zonen: ${vpnDesc}
          #    Nur Rueckverkehr (Regel 3) kommt durch.
        ${lib.optionalString (cfg.vpnInterfaces != [ ]) vpnDrops}

          # 6) ICMP-Fehler fuer Path-MTU-Discovery. Kein Ping -- nur die
          #    Meldungen, ohne die grosse Pakete (VPN, TLS) haengen bleiben.
          ip protocol icmp icmp type { destination-unreachable, time-exceeded, parameter-problem } counter accept

          # 7) WireGuard-Transport zum lokalen Listener.
          #    Die Endpoint-IP ist ABSICHTLICH nicht gepinnt: ob
          #    91.148.245.125 dauerhaft stabil ist, ist nicht belegbar (kein
          #    DNS-Name, keine Historie). Ein IP-Pin wuerde den Tunnel nach
          #    einem Endpoint-Wechsel stillschweigend toeten. Die
          #    Peer-Authentifizierung macht WireGuard kryptografisch, nicht
          #    die Firewall.
          iifname "${lanIf}" udp dport ${wgPortSet} counter accept

          # 8) Spoofing-Schutz: auf dem LAN-Interface darf nur das LAN als
          #    Quelle auftreten. Schliesst den Tunnel-Peer aus, der wegen
          #    allowedIPs = 0.0.0.0/0 jede Adresse behaupten darf.
          iifname "${lanIf}" ip saddr != ${lanCidrSet} counter drop

          # 9) LAN-Dienste
          iifname "${lanIf}" tcp dport ${tcpPortSet} counter accept
        ${lib.optionalString cfg.allowMdns ''iifname "${lanIf}" udp dport 5353 counter accept''}

          # 10) Diagnose: Ping aus dem LAN, gebremst. Steht NACH Regel 8,
          #     damit nur echte LAN-Quellen pingen koennen.
          iifname "${lanIf}" icmp type echo-request limit rate ${cfg.icmpEchoRate} burst 10 packets counter accept

          # 11) Alles Uebrige: verwerfen und zaehlen.
          counter drop
        }
      '';
    };
  };
}
