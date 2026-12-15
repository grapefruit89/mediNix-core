# ---
# id: "zonen"
# num: 526
# title: "Zonen-Firewall — Default-Deny im INPUT-Pfad"
# status: draft
# anchors: ["defense-in-depth", "least-privilege", "blast-radius"]
# upstream: "intern"
# provides: ["zonen"]
# requires: ["vpn"]
# ---
# Übersetzung von `52-security/526-zonen.nix` in das neue Format.
#
# Warum es diese Datei gibt: ohne INPUT-Kette gibt es kein Default-Deny. Die
# Zonenprüfung LAN/VPN/WAN lag bisher allein in Caddy (`client_ip`); SSH und
# Jellyfin kannten sie nicht.
#
# Der VPN-Pfad ist der Grund für Regel 4: der Peer hat `allowedIPs = 0.0.0.0/0`
# und darf damit jede Quelladresse behaupten. Ohne Bogon-Drop vor der
# established-Regel käme ein Paket mit behaupteter LAN-Quelle durch und Caddy
# würde es als @lan einstufen.
#
# Voraussetzung: ein gepinnter WireGuard-Port. Ohne ihn vergibt der Kernel bei
# jedem Start einen zufälligen Port und Regel 8 wäre nach dem Reboot tot.
# Deshalb `medinix.vpn.listenPort` (525) plus Assertion.
#
# Nicht Teil dieser Datei: forward/nat (kein `ip_forward`), output (macht der
# Killswitch in 525), ARP (eigene nft-Familie).
{ config, lib, ... }:

let
  cfg = config.medinix.security.zones;
  vpn = config.medinix.vpn;

  # Kein `toString null`: die Assertion soll greifen, nicht eine Typkoercion.
  lanIf = if cfg.lanInterface == null then "MISSING_LAN_INTERFACE" else cfg.lanInterface;

  lanCidrSet = "{ ${lib.concatStringsSep ", " cfg.lanCidrs} }";
  tcpPortSet = "{ ${lib.concatMapStringsSep ", " toString cfg.tcpPorts} }";
  wgPortSet = "{ ${lib.concatMapStringsSep ", " toString cfg.wireguardUdpPorts} }";

  vpnDrops = lib.concatMapStringsSep "\n" (i: ''iifname "${i}" counter drop'') cfg.vpnInterfaces;

  # Quellen, die über einen Ausgangstunnel nie legitim ankommen können.
  # Bewusst NICHT enthalten: 10/8, 172.16/12, 100.64/10, 198.18/15 — für sie
  # gibt es keinen Beleg, dass der Anbieter sie nicht intern nutzt (die
  # Tunnel-DNS läuft auf 198.18.0.1/2). Die eigene Tunnel-Adresse ist immer
  # gesperrt: sie kann nie Quelle sein.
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
  options.medinix.security.zones = {
    enable = lib.mkEnableOption "interface-gebundene Zonen-Firewall (Default-Deny im INPUT-Pfad)";

    lanInterface = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "eno1";
      description = ''
        Interface der LAN-Zone. Bewusst kein Default: eine geratene
        Schnittstelle sperrt entweder alles oder schützt nichts.
      '';
    };

    lanCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "192.168.2.0/24" ];
      description = ''
        Zulässige Quellnetze auf dem LAN-Interface. Eine RFC1918-Adresse ist
        kein Vertrauensnachweis — nur ihre Erreichbarkeit über dieses Interface.
      '';
    };

    tcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [
        22 # OpenSSH
        80 # Ingress
        5510 # Jellyfin direkt (Entscheid 2026-11-30: vorerst erlaubt)
      ];
      description = "Dienste, die aus der LAN-Zone erreichbar sein dürfen.";
    };

    allowMdns = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Avahi/mDNS (UDP 5353) im LAN erlauben.";
    };

    vpnInterfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = lib.optional (vpn.enable && !vpn.useExistingInterface) vpn.interfaceName;
      defaultText = lib.literalExpression "optional (vpn.enable && !vpn.useExistingInterface) vpn.interfaceName";
      description = ''
        Tunnel-Interfaces. Sie sind Ausgänge, keine Client-Zonen: eingehend
        bleibt nur Rückverkehr (established,related) erlaubt.
      '';
    };

    wireguardUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = lib.optional (vpn.listenPort != null) vpn.listenPort;
      defaultText = lib.literalExpression "optional (vpn.listenPort != null) vpn.listenPort";
      description = ''
        UDP-Ports des WireGuard-Listeners, abgeleitet aus
        `medinix.vpn.listenPort` — bewusst nicht doppelt gepflegt, damit
        Firewall und Interface nicht auseinanderdriften können.
      '';
    };

    icmpEchoRate = lib.mkOption {
      type = lib.types.str;
      default = "5/second";
      description = "Rate-Limit für ICMP echo-request aus dem LAN.";
    };

    vpnForbiddenSources = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "0.0.0.0/8" # "this network" — nie eine gültige Quelle
        "127.0.0.0/8" # Loopback
        "169.254.0.0/16" # Link-Local
        "192.168.0.0/16" # unser LAN
        "224.0.0.0/4" # Multicast
      ];
      description = ''
        Quelladressen, die auf einem Tunnel-Interface vor der
        established-Regel verworfen werden. Die eigene Tunnel-Adresse wird
        automatisch ergänzt.
      '';
    };
  };

  # _2 security
  config.networking.nftables.tables.medinix_zonen = lib.mkIf cfg.enable {
    family = "inet";
    content = ''
      chain input {
        type filter hook input priority filter; policy drop;

        # 1) Unmögliche Zustände (kaputte Handshakes, out-of-window)
        ct state invalid counter drop

        # 2) IPv6 ist deaktiviert und wird vollständig gesperrt — vor
        #    Loopback und vor Rückverkehr. Nach `established` wären ::1 und
        #    etablierte v6-Verbindungen weiterhin erlaubt; die Policy wäre
        #    dann nur halb durchgesetzt.
        meta nfproto ipv6 counter drop

        # 3) Loopback: blocky:53, exportarr:8532, API:5320
        iifname "lo" counter accept

        # 4) Tunnel-Quellen, die es nicht geben kann. MUSS vor der
        #    established-Regel stehen: sonst passiert eine behauptete
        #    LAN-Quelle den Tunnel, sobald ein Conntrack-Eintrag existiert
        #    (allowedIPs = 0.0.0.0/0).
      ${lib.optionalString (cfg.vpnInterfaces != [ ]) vpnBogonDrops}

        # 5) Rückverkehr — deckt auch den VPN-Ausgang ab (Antworten auf
        #    Verbindungen sind established und passieren hier, bevor
        #    Regel 6 den Tunnel dichtmacht).
        ct state established,related counter accept

        # 6) Tunnel sind Ausgänge, keine Client-Zonen: ${vpnDesc}
      ${lib.optionalString (cfg.vpnInterfaces != [ ]) vpnDrops}

        # 7) ICMP-Fehler für Path-MTU-Discovery. Kein Ping — nur die
        #    Meldungen, ohne die große Pakete hängen bleiben.
        ip protocol icmp icmp type { destination-unreachable, time-exceeded, parameter-problem } counter accept

        # 8) WireGuard-Transport zum lokalen Listener. Die Endpoint-IP ist
        #    absichtlich nicht gepinnt: ein IP-Pin würde den Tunnel nach einem
        #    Endpoint-Wechsel stillschweigend töten. Authentifiziert wird
        #    kryptografisch, nicht durch die Firewall.
        iifname "${lanIf}" udp dport ${wgPortSet} counter accept

        # 9) Spoofing-Schutz: auf dem LAN-Interface darf nur das LAN Quelle sein.
        iifname "${lanIf}" ip saddr != ${lanCidrSet} counter drop

        # 10) LAN-Dienste
        iifname "${lanIf}" tcp dport ${tcpPortSet} counter accept
      ${lib.optionalString cfg.allowMdns ''iifname "${lanIf}" udp dport 5353 counter accept''}

        # 11) Diagnose: Ping aus dem LAN, gebremst — nach Regel 9, damit nur
        #     echte LAN-Quellen pingen können.
        iifname "${lanIf}" icmp type echo-request limit rate ${cfg.icmpEchoRate} burst 10 packets counter accept

        # 12) Alles Übrige: verwerfen und zählen.
        counter drop
      }
    '';
  };

  # _9 guardrails
  config.assertions = lib.mkIf cfg.enable [
    {
      assertion = cfg.lanInterface != null;
      message = ''
        [medinix/zones] enable ohne lanInterface. Ohne bekannte Schnittstelle
        gibt es keine Zone — fail-closed statt raten.
      '';
    }
    {
      assertion = config.networking.nftables.enable;
      message = ''
        [medinix/zones] Braucht networking.nftables.enable = true, sonst wird
        die Tabelle deklariert, aber nie geladen.
      '';
    }
    {
      assertion = !config.networking.firewall.enable;
      message = ''
        [medinix/zones] networking.firewall.enable ist gesetzt: dann gibt es
        zwei input-Ketten mit eigener Policy und die ACCEPTs dieser Tabelle
        werden wieder verworfen. Entweder das NixOS-Modul ODER diese Tabelle.
      '';
    }
    {
      # Fail-closed: ohne festen Port wäre Regel 8 nach dem nächsten Reboot
      # wirkungslos, weil der Kernel einen zufälligen Port vergibt. Nur wenn
      # der Host das Interface vorgibt, ist der Port nicht unsere Sache.
      assertion = !vpn.enable || vpn.useExistingInterface || vpn.listenPort != null;
      message = ''
        [medinix/zones] vpn.enable = true, aber vpn.listenPort ist null.
        Der Kernel vergibt dann bei jedem Start einen zufälligen UDP-Port;
        Regel 8 wäre nach dem nächsten Reboot wirkungslos.
        Fix: medinix.vpn.listenPort = <gemessener Port>;
      '';
    }
  ];
}
