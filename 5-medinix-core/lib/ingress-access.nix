# ---
# id: "ingress-access"
# kind: library
# title: "Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt)"
# status: active
# anchors: ["single-source-of-truth", "dry", "design-by-contract"]
# upstream: "intern"
# provides: ["ingress-access", "51-access/ingress-access"]
# requires: []
# ---
# SSOT fuer die effektive `accessGroup` eines vHosts: der Vhost-Override
# (`ingress.vhosts.<name>.accessGroup`) gewinnt, sonst das Manifest.
#
# 511 (Rendering), 513 (DNS) und 518 (Tiles) importieren DIESE Funktion.
# Vorher lasen 513 und 518 das Manifest direkt, waehrend 511 schon aufloeste —
# der Override divergierte dadurch still:
#   accessGroup = "none"   -> 511 rendert keinen vHost, aber 513 publizierte
#                             trotzdem einen Cloudflare-Record (attrNames vhosts
#                             war ungefiltert) und 518 zeigte kein Tile.
#   accessGroup = "public" -> 511 rendert WAN + forward_auth, aber 513 legte
#                             keinen Record an und 518 zeigte kein Tile.
# Der Import ist eine reine Funktion (kein NixOS-Modul), daher keine Kante
# zwischen den Modulen.
{ lib }:
rec {
  accessGroupOf =
    cfg: n: m:
    let
      # `accessGroup` hat einen Default (null) — ein Vhost-Eintrag OHNE
      # accessGroup (z. B. nur `landing = true`) ist deshalb kein
      # "accessed but has no value defined"-Fehler mehr. `or` faengt diesen
      # Modulsystem-Fehler NICHT: die Option ist deklariert, nur ohne Wert.
      override = cfg.ingress.vhosts.${n}.accessGroup or null;
    in
    if override != null then override else (m.accessGroup or "none");

  # WAN-sichtbare Gruppen (511 Rendering, 513 DNS).
  wanGroups = [
    "public"
    "stream"
    "idp"
  ];

  isWan = g: lib.elem g wanGroups;

  # Aktive, exponierte Manifest-Dienste — dieselbe Basis fuer 511 (Rendering)
  # und 515 (Blocky-Records), damit DNS und Caddy nicht auseinanderlaufen.
  enabledServicesOf =
    cfg: manifest: lib.filterAttrs (n: m: m.enable && accessGroupOf cfg n m != "none") manifest;

  # Dekade 55 ist der Kern (551-556/558); nur der Kern darf ins WAN.
  isCoreService =
    m:
    let
      num = m.num or 0;
    in
    num >= 550 && num <= 559;

  # WAN-Zulassung kommt aus dem Manifest-Feld `wanAllowed` (551-556 und 512
  # setzen es explizit). Diese Funktion erzwingt zusaetzlich die Leitplanke:
  # nur 55-core-Dienste und der IdP (authMode = "idp") duerfen WAN-exponiert sein.
  wanAllowedOf =
    cfg: n: m:
    isWan (accessGroupOf cfg n m)
    && (isCoreService m || (m.authMode or "unspecified") == "idp")
    && (m.wanAllowed or false);

  # Einheitlicher customConfig-Pfad: Manifest-Direktiven und der optionale
  # Host-Override am vhost werden additiv zusammengefuehrt (raw Caddy
  # escape hatch, bewusst in der Verantwortung des Operators).
  customConfigOf =
    cfg: n: m:
    lib.concatStringsSep "\n" (
      lib.filter (s: s != "") [
        (m.customConfig or "")
        (cfg.ingress.vhosts.${n}.customConfig or "")
      ]
    );

  # Explizite Labels (ohne Domain) fuer Caddy/Blocky: Name + optionaler Alias.
  labelsOf =
    cfg: n: lib.unique ([ n ] ++ lib.optionals (cfg.dns.hostnames ? ${n}) [ cfg.dns.hostnames.${n} ]);

  # Explizite Hostnamen fuer Split-DNS und Caddy:
  #   <name>.lan immer; <name>.<domain> + Alias nur wenn Host-Domain gesetzt.
  hostnamesOf =
    cfg: n:
    let
      domain = cfg.host.domain;
    in
    lib.unique (
      [ "${n}.lan" ]
      ++ lib.optionals (domain != null) (map (label: "${label}.${domain}") (labelsOf cfg n))
    );

  # Kanonische Route eines aktiven Dienstes — EINE Quelle fuer Caddy (511),
  # Cloudflare/DDNS (513), Blocky (515) und Landingpage (518).
  routeOf =
    cfg: n: m:
    let
      domain = cfg.host.domain;
      group = accessGroupOf cfg n m;
      aliases = lib.optional (cfg.dns.hostnames ? ${n}) cfg.dns.hostnames.${n};
      labels = lib.unique ([ n ] ++ aliases);
      domainHosts = lib.optionals (domain != null) (map (label: "${label}.${domain}") labels);
    in
    {
      name = n;
      meta = m;
      inherit group;
      accessGroup = group;
      wan = isWan group;
      wanAllowed = wanAllowedOf cfg n m;
      inherit aliases labels domainHosts;
      lanHost = "${n}.lan";
      hosts = lib.unique ([ "${n}.lan" ] ++ domainHosts);
    };

  routesOf = cfg: manifest: lib.mapAttrs (n: m: routeOf cfg n m) (enabledServicesOf cfg manifest);

  # Laeuft 511 in der Host-Caddy (`global`) oder als eigene `caddy-media`-Unit
  # (`standalone`)? `auto` entscheidet anhand von `services.caddy.enable`.
  #
  # Diese Frage brauchen mehrere Module: 511 (Rendering), 516 (aus welcher Unit
  # liest CrowdSec die Access-Logs?) und 519 (Guardrails). Vorher stand die Logik
  # nur in 511, und 516 hatte `caddy-media.service` hartkodiert — im
  # Global-Modus las CrowdSec damit ins Leere (stiller Blindflug, keine
  # Assertion). `caddyEnabled` bleibt Parameter, damit diese Datei eine reine
  # Funktion ohne NixOS-Kante bleibt.
  # Ref: Review 2026-10-17, Finding 13.
  useGlobalOf =
    mode: caddyEnabled:
    if mode == "global" then
      true
    else if mode == "standalone" then
      false
    else
      caddyEnabled;

  # Unit-Name der Caddy-Instanz, aus der 516 die Access-Logs liest.
  caddyUnitOf =
    mode: caddyEnabled:
    if useGlobalOf mode caddyEnabled then "caddy.service" else "caddy-media.service";

  # Ist TLS ueberhaupt aktiv? `acmeHost` holt Zertifikate, `custom` bringt eigene
  # Dateien mit, `internal` braucht den Secure Context (Passkeys, Clipboard).
  # Eine Quelle fuer 511 (Rendering) und 518 (Link-Schema) statt zweier Kopien.
  # Ref: Review 2026-10-17, Finding 26.
  tlsEnabledOf =
    ing: ing.tls.acmeHost != null || ing.tls.mode == "custom" || ing.tls.mode == "internal";

  # Semantische CIDR-Validierung (D-14-02):
  # Prueft, ob ein gegebener CIDR-String syntaktisch und semantisch in private
  # IP-Bereiche faellt (RFC 1918, RFC 6598 CGNAT, RFC 4193 ULA, Loopback, Link-Local)
  # und weder zu weite Prefixe noch fehlerhafte Adressen enthaelt. Die
  # Prefix-Untergrenze haengt am jeweiligen Bereich (z. B. /12 fuer das
  # mittlere RFC-1918-Reservat), damit ein zu weiter Prefix keine
  # oeffentlichen Netze mitfreigibt.
  isPrivateCidr =
    c:
    let
      parts = lib.splitString "/" c;
      hasSingleSlash = builtins.length parts == 2;
      addr = lib.head parts;
      prefixStr = lib.last parts;
      prefixValid = builtins.match "[1-9][0-9]{0,2}" prefixStr != null;
      prefix = if prefixValid then lib.toInt prefixStr else 0;

      v4 = builtins.match "([0-9]{1,3})\\.([0-9]{1,3})\\.([0-9]{1,3})\\.([0-9]{1,3})" addr;
      parseOctet = s: if builtins.match "(0|[1-9][0-9]{0,2})" s == null then null else lib.toInt s;
      v4Octets = if v4 == null then null else map parseOctet v4;
      v4Valid = v4Octets != null && lib.all (o: o != null && o <= 255) v4Octets;

      ula = builtins.match "[fF][cCdD][0-9A-Fa-f]{2}:.*" addr != null;
      linkLocal = builtins.match "[fF][eE][89aAbB][0-9A-Fa-f]:.*" addr != null;
      loopback = addr == "::1";
    in
    if !(hasSingleSlash && prefixValid) then
      false
    else if v4Octets != null then
      v4Valid
      && prefix <= 32
      && (
        let
          o = v4Octets;
          o1 = lib.elemAt o 0;
          o2 = lib.elemAt o 1;
        in
        (o1 == 10 && prefix >= 8)
        || (o1 == 172 && o2 >= 16 && o2 <= 31 && prefix >= 12)
        || (o1 == 192 && o2 == 168 && prefix >= 16)
        || (o1 == 127 && prefix >= 8)
        || (o1 == 169 && o2 == 254 && prefix >= 16)
        || (o1 == 100 && o2 >= 64 && o2 <= 127 && prefix >= 10)
      )
    else
      prefix <= 128
      && ((ula && prefix >= 7) || (linkLocal && prefix >= 10) || (loopback && prefix == 128));
}
