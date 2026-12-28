# ---
# id: "caddy"
# kind: module
# num: 511
# title: "Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon)"
# status: active
# anchors: ["design-by-contract", "separation-of-concerns", "poka-yoke"]
# upstream: "github:caddyserver/caddy"
# changelog: "https://github.com/caddyserver/caddy/releases"
# version_source: "nixpkgs"
# provides: ["caddy"]
# requires: ["framework", "ingress-access", "service-factory"]
# package: "caddy"
# ---
# Catch-All *.${domain} rendert respond 404 (T-01). Wildcard-Check: Caddy matcht
# *.${domain} nur eine Label-Ebene tief — a.b.${domain} fällt nicht unter den
# Catch-All und wird von Caddy mit Default-404 abgewiesen.
# Verifikation: curl -H 'Host: a.b.${domain}' → 404.
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ing = cfg.ingress;
  ingressActive = cfg.enable && ing.enable;
  domain = cfg.host.domain;
  df = import ../lib/framework.nix { inherit lib; };
  ia = import ../lib/ingress-access.nix { inherit lib; };

  # Global (Host-Caddy) oder standalone (caddy-media)? Die Logik lebt in
  # lib/ingress-access.nix, weil 516 daraus die Journal-Unit ableitet.
  useGlobal = ia.useGlobalOf ing.mode config.services.caddy.enable;
  caddyPackage = if useGlobal then config.services.caddy.package else pkgs.caddy;

  # EIN Produzent für die Exposure — jetzt wirklich geteilt: die Aufloesung lebt
  # in lib/ingress-access.nix und wird von 511 (Rendering), 513 (DNS) und 518
  # (Tiles) importiert. Vorher stand sie nur hier, waehrend 513/518 das Manifest
  # direkt lasen — der Override divergierte still (F2: LAN-Client spooft
  # Host-Header und kommt ohne Login rein; 513 publizierte sogar fuer
  # accessGroup = "none" einen Record).
  accessGroupOf = ia.accessGroupOf cfg;

  # Ack fuer einen bewusst unauthentifizierten public-vHost. Aufloesung wie
  # `accessGroup` und `landing`: der Vhost-Override GEWINNT, `null` = das
  # Manifest entscheidet.
  # Vorher war es ein ODER aus Manifest und Vhost. Das war monoton in die
  # falsche Richtung: eine Manifest-Ack liess sich vom Host nicht widerrufen
  # (`vhosts.<n>.allowUnauthenticated = false` war ein No-op), eine geerbte Ack
  # oeffnete also still. Jetzt gilt: eine verlorene Ack bricht den Build
  # (fail-closed), ein explizites `false` widerruft das Manifest. Ref: Review 2026-10-17.
  allowUnauthenticatedOf =
    n: m:
    let
      override = cfg.ingress.vhosts.${n}.allowUnauthenticated or null;
    in
    if override != null then override else (m.allowUnauthenticated or false);

  manifest = config.medinix.manifest or { };
  routeOf = n: m: ia.routeOf cfg n m;
  enabledServices = ia.enabledServicesOf cfg manifest;

  # Enabled public vhosts that would be WAN-reachable without forward_auth and
  # without an explicit acknowledgement (see assertion below).
  publicWithoutAuth = lib.filterAttrs (
    n: m: accessGroupOf n m == "public" && !allowUnauthenticatedOf n m
  ) enabledServices;

  vhostBypassPathsOf =
    n: m: lib.unique ((m.unauthenticatedPaths or [ ]) ++ (ing.vhosts.${n}.unauthenticatedPaths or [ ]));

  unauthenticatedPathsOf =
    n: m: lib.unique ((ing.auth.unauthenticatedPaths or [ ]) ++ (vhostBypassPathsOf n m));

  # Enabled public vhosts that carry an auth-bypass path list.
  publicBypassPaths = lib.filterAttrs (
    n: m:
    accessGroupOf n m == "public"
    && (unauthenticatedPathsOf n m) != [ ]
    && !allowUnauthenticatedOf n m
    && !(ing.vhosts.${n}.acknowledgePathBypass or false)
  ) enabledServices;

  # Declared-but-unresolvable vhosts in ingress.vhosts (RT-5/F7 loud instead of silently dead)
  unresolvedVhosts = lib.filter (n: !(enabledServices ? ${n})) (
    lib.attrNames (
      lib.filterAttrs (n: _: accessGroupOf n (config.medinix.manifest.${n} or { }) != "none") (
        cfg.ingress.vhosts or { }
      )
    )
  );

  # WAN ist ausschliesslich fuer den Kern (55x) plus pocket-id (Login) erlaubt.
  wanNotAllowed = lib.filterAttrs (
    n: m: ia.isWan (accessGroupOf n m) && !(ia.wanAllowedOf cfg n m)
  ) enabledServices;

  wanEnabled = lib.filterAttrs (n: m: ia.isWan (accessGroupOf n m)) enabledServices;
  wanWithoutTls = if tlsEnabled then [ ] else lib.attrNames wanEnabled;
  wanWithoutDomain = if domain != null then [ ] else lib.attrNames wanEnabled;

  inherit (ing) trustedCidrs;
  trustedCidrsStr = builtins.concatStringsSep " " trustedCidrs;
  lanGateway = cfg.host.lanGateway or null;

  # Hairpin-NAT kann eine WAN-Anfrage mit der Router-/Gateway-Adresse als
  # LAN-Quelle erscheinen lassen. Loopback ist nie eine LAN-Quelle. Beide
  # werden deshalb unabhaengig von trustedCidrs explizit abgeblockt.
  explicitLanDeny = [
    "127.0.0.0/8"
    "::1/128"
  ]
  ++ lib.optional (lanGateway != null) lanGateway;
  loopbackCidrs = lib.filter (
    c:
    let
      addr = lib.head (lib.splitString "/" c);
    in
    (builtins.match "^127\\..*" addr != null) || addr == "::1"
  ) trustedCidrs;

  # Definition in lib/ingress-access.nix (Duplikat mit 518 aufgeloest).
  tlsEnabled = ia.tlsEnabledOf ing;

  tlsDirective =
    if ing.tls.acmeHost != null then
      "tls /var/lib/acme/${ing.tls.acmeHost}/fullchain.pem /var/lib/acme/${ing.tls.acmeHost}/key.pem"
    else if ing.tls.mode == "custom" then
      "tls ${ing.tls.certFile} ${ing.tls.keyFile}"
    else if ing.tls.mode == "internal" then
      "tls internal"
    else
      "";

  securityHeaders = ''
    header {
      Strict-Transport-Security "max-age=63072000; includeSubDomains"
      X-Content-Type-Options "nosniff"
      X-Frame-Options "SAMEORIGIN"
      Referrer-Policy "strict-origin-when-cross-origin"
      Permissions-Policy "geolocation=(), microphone=(), camera=()"
      -Server
      -X-Powered-By
    }
  '';

  # Baseline ohne HSTS fuer .lan/Catch-All (#30): HSTS gehoert nur auf HTTPS,
  # die uebrigen Header gelten auf jeder Route.
  baselineHeaders = ''
    header {
      X-Content-Type-Options "nosniff"
      X-Frame-Options "SAMEORIGIN"
      Referrer-Policy "strict-origin-when-cross-origin"
      Permissions-Policy "geolocation=(), microphone=(), camera=()"
      -Server
      -X-Powered-By
    }
  '';

  # Einheitliche Fehlerantwort (#30): keine Upstream-Banner, fail-closed.
  errorHandler = ''
    handle_errors {
      header -Server
      respond "Error {err.status_code}" {err.status_code}
    }
  '';

  # request_header: Strip client-supplied identity headers on EVERY route.
  # R19: die Liste MUSS ein Superset von copy_headers sein — Caddy reicht sonst
  # ALLE uebrigen Client-Header an den Upstream durch, und ein Dienst, der z. B.
  # X-Forwarded-User oder X-WEBAUTH-USER vertraut, waere aus dem WAN spoofbar.
  # Der Check mediNix-ingress-header-strip-superset haelt beide Listen gleich.
  #
  # Scope: der Strip steht seit Review 2026-10-17 am ANFANG jedes `route`-Blocks
  # (direkt nach dem optionalen lanAbort), nicht mehr nur im `authBlock`. Vorher
  # bekamen stream/idp/.lan und public+allowUnauthenticated KEINEN Strip — ein
  # Dienst, der dort einem Identitaets-Header vertraut (genau das
  # Bedrohungsmodell unten), war aus dem WAN spoofbar. Die Reihenfolge
  # request_header < forward_auth bleibt erhalten (Check
  # mediNix-ingress-header-strip prueft sie per Zeilennummer).
  # SSoT fuer Identitaets-Header: `strip` gilt fuer jede Route, `copy = true`
  # ist die Teilmenge, die oauth2-proxy per forward_auth an den Upstream
  # weitergeben darf. Die Strip-Liste muss ein Superset von copy_headers sein
  # (R19); zusaetzliche statische Denies stehen in extraStripHeaders.
  identityHeaders = [
    {
      name = "Remote-User";
      copy = true;
    }
    {
      name = "Remote-Email";
      copy = true;
    }
    {
      name = "Remote-Groups";
      copy = true;
    }
    {
      name = "X-Auth-Request-User";
      copy = true;
    }
    {
      name = "X-Auth-Request-Email";
      copy = true;
    }
    {
      name = "X-Auth-Request-Groups";
      copy = false;
    }
    {
      name = "X-Auth-Request-Preferred-Username";
      copy = false;
    }
    {
      name = "X-Auth-Request-Access-Token";
      copy = false;
    }
    {
      name = "X-Forwarded-User";
      copy = false;
    }
    {
      name = "X-Forwarded-Email";
      copy = false;
    }
    {
      name = "X-Forwarded-Groups";
      copy = false;
    }
    {
      name = "X-Forwarded-Preferred-Username";
      copy = false;
    }
    {
      name = "X-Forwarded-Access-Token";
      copy = false;
    }
    {
      name = "X-Remote-User";
      copy = false;
    }
    {
      name = "X-WEBAUTH-USER";
      copy = false;
    }
  ];
  extraStripHeaders = [ "Proxy-Authorization" ];
  copyHeaders = map (h: h.name) (lib.filter (h: h.copy) identityHeaders);
  stripAuthHeaders = lib.concatMapStrings (h: "request_header -${h}\n") (
    map (h: h.name) identityHeaders ++ extraStripHeaders
  );

  lanAbort = lib.optionalString (trustedCidrs != [ ]) ''
    @explicit_blocked remote_ip ${lib.concatStringsSep " " explicitLanDeny}
    abort @explicit_blocked
    @blocked not remote_ip ${trustedCidrsStr}
    abort @blocked
  '';

  adminEndpoint =
    if useGlobal then "admin unix//run/caddy/admin.sock" else "admin unix//run/caddy-media/admin.sock";

  # TLS internal braucht Caddys interne Zertifikatsausstellung. Ein pauschales
  # `auto_https off` wuerde die PKI-Automatik abschalten; `disable_redirects`
  # haelt die automatischen Redirects aus (die HTTP-Hosts sind explizit
  # deklariert), erlaubt aber `tls internal`. ACME-/Custom-Zertifikate werden
  # weiterhin als fertige Dateien geladen und brauchen keine Automatik.
  globalOptions = ''
    ${adminEndpoint}
    persist_config off
    ${if ing.tls.mode == "internal" then "auto_https disable_redirects" else "auto_https off"}
    servers {
      timeouts {
        read_header 5s
        # #223/Claude: read_body_idle 30s statt hartem read_body (P2 verworfen;
        # kein Default-Limit, grosse Uploads duerfen nicht pauschal abbrechen).
        # Full-Duplex-HTTP/2-Streams mit langen Sendepausen bleiben Hypothese (P3).
        read_body_idle 30s
        idle 2m
      }
      max_header_size 16KB
    }
  '';

  accessLogBlock = ''
    log {
      output stdout
      format filter {
        wrap json
        fields {
          request>uri regexp "\?.*" "?"
          request>headers>Authorization delete
          request>headers>Cookie delete
          request>headers>Referer delete
          request>headers>X-Api-Key delete
          request>headers>X-Auth-Request-Access-Token delete
          request>headers>X-Emby-Token delete
          request>headers>X-Emby-Authorization delete
          request>headers>X-MediaBrowser-Token delete
          request>headers>X-ND-Authorization delete
        }
      }
    }
  '';

  # Einheitlicher Handler-Generator für alle Service-Typen
  mkServiceBlock =
    name: m:
    {
      isLocal ? false,
    }:
    let
      isStream =
        let
          explicit = m.transportClass or null;
        in
        if explicit != null then explicit == "stream" else accessGroupOf name m == "stream";
      # Auth-Entflechtung (ADR-51): needsAuth greift AUSSCHLIESSLICH bei
      # accessGroup == "public" (ohne allowUnauthenticated). `stream` (Jellyfin,
      # Audiobookshelf, ReadMeABook, DroppedNeedle — native App-Auth/OIDC) wird
      # NIEMALS mit forward_auth gewrappt; Navidrome ist public + ExtAuth-Header
      # hinter Caddy-forward_auth. Seerr (554) ist die akzeptierte
      # public+allowUnauthenticated-Ausnahme (kein OIDC).
      # .lan ist kein Trust-Boundary, wird aber nur per CIDR (lanAbort) gegated.
      # kein localBypass-Schalter mehr (war nie verdrahtet, siehe docs/ingress-security-matrix.md R3).
      needsAuth =
        !isLocal
        && (ing.auth.mode == "forward-auth")
        && (accessGroupOf name m == "public")
        && !allowUnauthenticatedOf name m;
      skipPaths = unauthenticatedPathsOf name m;
      skipMatcher = lib.optionalString (needsAuth && skipPaths != [ ]) ''
        @needAuth not path ${lib.concatStringsSep " " skipPaths}
      '';
      authBlock = lib.optionalString needsAuth ''
        ${skipMatcher}
        # forward_auth upstream: unix//run/oauth2-proxy/oauth2-proxy.sock (UDS) or http://...
        forward_auth ${lib.optionalString (skipPaths != [ ]) "@needAuth "}${ing.auth.forwardAuthUpstream} {
          uri ${ing.auth.forwardAuthUri}
          copy_headers ${lib.concatStringsSep " " copyHeaders}
          @unauth status 401
          handle_response @unauth {
            redir * /oauth2/sign_in?rd={scheme}://{host}{uri} 302
          }
        }
      '';
      # ADR-51: der Login-/Callback-Endpunkt des Auth-Proxy muss VOR jedem
      # `forward_auth` erreichbar sein, sonst kann der Browser nie einloggen
      # (Deadlock: ohne Login kein /oauth2/*, ohne /oauth2/* kein Login).
      # Caddy sortiert `handle` vor `route` ein; der Pfad wird NICHT gestrippt -
      # oauth2-proxy erwartet seinen eigenen `proxyPrefix` (/oauth2).
      oauth2Block = lib.optionalString (needsAuth && ing.auth.forwardAuthUpstream != "") ''
        handle /oauth2/* {
          route {
            ${stripAuthHeaders}
            reverse_proxy ${ing.auth.forwardAuthUpstream} {
              header_up X-Real-IP {client_ip}
              header_up X-Forwarded-Uri {uri}
            }
          }
        }
      '';
      transportOpts =
        if isStream then
          ''
            flush_interval -1
            stream_close_delay 5m
            transport http {
              dial_timeout 5s
              response_header_timeout 30s
              read_timeout 300s
              write_timeout 300s
            }
          ''
        else
          ''
            transport http {
              dial_timeout 5s
              response_header_timeout 60s
            }
          '';
      # K-02 (#225, Upstream-Hardening): Pocket-ID-Admin-API (/api/admin/*)
      # ist auf dem WAN-IdP-vhost nur aus privaten Netzen erreichbar; der
      # Browser-Login/OIDC-Flow braucht sie nicht. Nur !isLocal + idp, damit
      # .lan/internal unveraendert bleiben. private_ranges ist Caddys
      # eingebautes Makro (RFC1918 + Loopback + ULA), kein Host-Wert.
      adminBlock = lib.optionalString (!isLocal && accessGroupOf name m == "idp") ''
        @admin-outside {
          path /api/admin/*
          not remote_ip private_ranges
        }
        respond @admin-outside 403
      '';
      customConfig = ia.customConfigOf cfg name m;
      upstream =
        if (m.upstreamType or "tcp") == "uds" then
          "unix/${m.socketPath}"
        else
          "http://${m.ip}:${toString m.port}";
    in
    ''
      ${errorHandler}
      ${lib.optionalString isLocal baselineHeaders}
      ${lib.optionalString (!isStream) "encode zstd gzip"}
      ${oauth2Block}
      handle {
        route {
          ${lib.optionalString isLocal lanAbort}
          ${stripAuthHeaders}
          ${adminBlock}
          ${authBlock}
          ${customConfig}
          reverse_proxy ${upstream} {
            header_up X-Real-IP {client_ip}
            ${transportOpts}
          }
        }
      }
    '';

  mkSite = name: body: {
    inherit name;
    body = body + "\n" + accessLogBlock;
  };

  # 1. Lokale VHosts: JEDER aktive Dienst bekommt unverschlüsseltes http://${name}.lan
  lanSites = lib.mapAttrsToList (
    name: meta: mkSite "http://${name}.lan" (mkServiceBlock name meta { isLocal = true; })
  ) enabledServices;

  # 2. Externe WAN-VHosts: public, stream und idp.
  wanServices = lib.filterAttrs (n: m: ia.isWan (accessGroupOf n m)) enabledServices;

  # 2b. Alle Nicht-WAN-Dienste bekommen bei gesetzter Host-Domain ebenfalls
  # ihren <name>.<domain>-Namen, aber nur LAN-only per CIDR-Abort (lanAbort).
  # Damit ist jeder Dienst unter seiner Domain erreichbar, ohne WAN-Flaeche
  # ausserhalb von 55-core (plus pocket-id) aufzumachen.
  lanOnlyServices = lib.filterAttrs (n: m: !(ia.isWan (accessGroupOf n m))) enabledServices;

  lanOnlySites = lib.optionals (domain != null) (
    lib.concatLists (
      lib.mapAttrsToList (
        n: m:
        lib.concatMap (
          hostName:
          if tlsEnabled then
            [
              (mkSite "http://${hostName}.${domain}" "redir https://{host}{uri} permanent")
              (mkSite "${hostName}.${domain}" ''
                ${tlsDirective}
                ${securityHeaders}
                ${mkServiceBlock n m { isLocal = true; }}
              '')
            ]
          else
            [
              (mkSite "http://${hostName}.${domain}" (mkServiceBlock n m { isLocal = true; }))
            ]
        ) (routeOf n m).labels
      ) lanOnlyServices
    )
  );

  wanSites = lib.optionals (domain != null) (
    lib.concatLists (
      lib.mapAttrsToList (
        n: m:
        lib.concatMap (
          hostName:
          if tlsEnabled then
            [
              (mkSite "http://${hostName}.${domain}" "redir https://{host}{uri} permanent")
              (mkSite "${hostName}.${domain}" ''
                ${tlsDirective}
                ${securityHeaders}
                ${mkServiceBlock n m { isLocal = false; }}
              '')
            ]
          else
            [
              (mkSite "http://${hostName}.${domain}" (mkServiceBlock n m { isLocal = false; }))
            ]
        ) (routeOf n m).labels
      ) wanServices
    )
  );

  # 3. Landingpage & Dashboard (Split-Horizon)
  landingOn = ing.landing.enable && ing.landing.root != null;
  landingLanRoot = if ing.landing.lanRoot != null then ing.landing.lanRoot else ing.landing.root;

  landingCacheHeaders = ''
    @landingIndex path / /index.html
    header @landingIndex Cache-Control "no-cache"
    @landingIcons path /icons.svg
    header @landingIcons Cache-Control "public, max-age=86400"
  '';

  landingLanHeaders = ''
    ${baselineHeaders}
    ${landingCacheHeaders}
  '';

  landingFiles = lib.optionalString landingOn ''
    root * ${toString ing.landing.root}
    file_server {
      etag_file_extensions .etag
      hide *.etag
    }
  '';

  landingLanFiles = lib.optionalString landingOn ''
    root * ${toString landingLanRoot}
    file_server {
      etag_file_extensions .etag
      hide *.etag
    }
  '';

  landingSites = lib.optionals landingOn (
    [ (mkSite "http://dashboard.lan" "${lanAbort}\n${landingLanHeaders}\n${landingLanFiles}") ]
    # WAN-Apex-Landing nur auf ausdruecklichen Wunsch (Review Finding 10): sie ist
    # unauthentifiziert und ohne CIDR-Abort und listet jeden stream-/public-Dienst
    # mit Hostnamen. `dashboard.lan` oben (LAN, lanAbort) bleibt unabhaengig davon.
    ++ lib.optionals (ing.landing.wanPublic && domain != null && tlsEnabled) [
      (mkSite "http://${domain}" "redir https://{host}{uri} permanent")
      (mkSite domain ''
        ${tlsDirective}
        ${securityHeaders}
        ${landingCacheHeaders}
        ${landingFiles}
      '')
    ]
    ++ lib.optionals (ing.landing.wanPublic && domain != null && !tlsEnabled) [
      (mkSite "http://${domain}" ''
        ${landingLanHeaders}
        ${landingFiles}
      '')
    ]
  );

  # 4. Catch-All Abort für unbekannte WAN-Subdomains
  catchAllSites = lib.optionals (domain != null) (
    [ (mkSite "http://*.${domain}" "${baselineHeaders}\nrespond \"Get off my lawn\" 404") ]
    ++ lib.optionals tlsEnabled [
      (mkSite "*.${domain}" ''
        ${tlsDirective}
        ${baselineHeaders}
        respond "Get off my lawn" 404
      '')
    ]
  );

  allSites = lanSites ++ wanSites ++ lanOnlySites ++ landingSites ++ catchAllSites;

  siteNameCounts = lib.foldl' (acc: e: acc // { ${e.name} = (acc.${e.name} or 0) + 1; }) { } allSites;
  duplicateSiteNames = lib.sort builtins.lessThan (
    lib.attrNames (lib.filterAttrs (_: c: c > 1) siteNameCounts)
  );

  caddyConfigStr = ''
    {
      ${globalOptions}
    }

  ''
  + lib.concatMapStrings (e: ''
    ${e.name} {
      ${e.body}
    }
  '') allSites;

  caddyStandalone =
    let
      caddyIdent = df.deriveIdentity "caddy-media" ((import ../lib/programm-register.nix).numOf "caddy"); # UID 5110, StateDir /var/lib/caddy-media
    in
    (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
      name = "caddy-media";
      inherit (caddyIdent) uid;
      # KEIN mediaGroup: ADR-0000 §4 ist explizit — "Edge ingress (511) and
      # identity (512) never receive GID 5000". 511 serviert keine Medienablage:
      # der Landing-Root kommt aus 518 (pkgs.runCommand -> Nix-Store-Pfad, fuer
      # alle lesbar), alles andere geht per reverse_proxy an den Dienst. Vorher
      # stand hier mediaGroup = true mit einem Kommentar, der §4 als Begruendung
      # zitierte, obwohl §4 genau das verbietet (Review 2026-10-17, Finding 6).
      execStart = "${pkgs.caddy}/bin/caddy run --config /etc/caddy-media/Caddyfile";
      stateDir = caddyIdent.baseStateDir;
      profile = "network";
      # CPU/IO/Memory stehen in 50-foundation/503-policies.nix (SSoT). Hier nur, was NICHT
      # zur Memory-/Ressourcen-Policy gehoert.
      extraConfig = {
        Type = lib.mkDefault "notify";
        # Kein WatchdogSec: Caddy 2.11 sendet READY=1/RELOADING=1/STOPPING=1 über
        # NOTIFY_SOCKET, aber keine WATCHDOG=1-Keepalives (WatchdogSec würde zu
        # periodischen SIGABRT-Restarts führen).
        # Plain statt mkDefault, damit profiles.network (mkDefault "on-failure"/"5s")
        # sauber überschrieben wird ohne Priority-1000-Kollision.
        Restart = "always";
        RestartSec = "2s";
        LimitNOFILE = lib.mkDefault 1048576;
        RuntimeDirectoryMode = "0700";
        ExecReload = "${pkgs.caddy}/bin/caddy reload --config /etc/caddy-media/Caddyfile --adapter caddyfile --address unix//run/caddy-media/admin.sock --force";
      };
    };
in
{
  options.medinix.ports.caddy = lib.mkOption {
    type = lib.types.port;
    default =
      (df.deriveIdentity "caddy" ((import ../lib/programm-register.nix).numOf "caddy")).derivedPort;
    description = "Port für caddy (Num × 10, ADR-50).";
  };

  config = lib.mkMerge [
    # Katalog-Eintrag des Ingress-Kerns selbst. hasDaemon = false: Caddy bleibt
    # ausserhalb der Engine-Konten/Systemd-Defaults (Host-Caddy bzw. caddy-media
    # via service-factory), aber Backup/Guardrails/Watchdog sehen den Dienst.
    {
      medinix.manifest.caddy = {
        packageVersion = caddyPackage.version;
        enable = true;
        num = (import ../lib/programm-register.nix).numOf "caddy";
        unitName = "caddy";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        # Edge-Ausnahme nach #121 (51-access/wan-policy.json): Caddy ist der
        # zentrale Ingress und darf als einziger Nicht-55-Dienst neben Pocket ID
        # (512) WAN sein; wanAllowed macht die Freigabe explizit.
        hasDaemon = false;
        role = "reverse-proxy";
        ui = {
          title = "Caddy";
          description = "Zentraler Ingress-/Reverse-Proxy";
          icon = "caddy";
          group = "Security";
          showOnLanding = false;
        };
        monitoring = {
          enable = false;
        };
        ops = {
          priority = "high";
          ramBudget = "768M";
          notes = "Rendert ausschliesslich das medinix.manifest (manifest-only); keine Dienstnamen im Renderer.";
        };
        sources = {
          upstream = "https://caddyserver.com/docs/";
          repo = "https://github.com/caddyserver/caddy";
          nixos = "https://search.nixos.org/options?query=services.caddy";
        };
      };
    }
    (lib.mkIf ingressActive {
      assertions = [
        {
          assertion = !(cfg.ingress.tls.acmeHost != null && cfg.ingress.tls.certFile != null);
          message = "[mediNix] Do not set both acmeHost and certFile.";
        }
        {
          assertion =
            cfg.ingress.tls.mode != "custom"
            || (cfg.ingress.tls.certFile != null && cfg.ingress.tls.keyFile != null);
          message = "[mediNix] Custom TLS needs certFile and keyFile.";
        }
        {
          assertion =
            cfg.ingress.auth.mode != "forward-auth"
            || (cfg.authProxyPresent && cfg.ingress.auth.forwardAuthUpstream != "");
          message = ''
            [mediNix] auth.mode = "forward-auth" needs an explicit forward-auth
            upstream (oauth2-proxy, ADR-51) via
            authProxyPresent = true + ingress.auth.forwardAuthUpstream.
            Pocket-ID is an OIDC provider and has NO forward-auth endpoint, so it
            is NOT a valid upstream.
          '';
        }
        {
          assertion = ing.mode != "global" || config.services.caddy.enable;
          message = "[mediNix] ingress.mode = global requires services.caddy.enable.";
        }
        {
          assertion = ing.mode != "standalone" || !config.services.caddy.enable;
          message = "[mediNix/511] ingress.mode = standalone widerspricht services.caddy.enable = true (Portkonflikt 80/443, #223 F11); nutze mode = \"global\"/\"auto\" oder deaktiviere Host-Caddy.";
        }
        {
          assertion = duplicateSiteNames == [ ];
          message = "[mediNix] Duplicate Caddy site hostnames: ${lib.concatStringsSep ", " duplicateSiteNames}";
        }
        {
          assertion = unresolvedVhosts == [ ];
          message = ''
            [mediNix] ingress.vhosts declares hostnames whose service enable
            flag cannot be resolved: ${lib.concatStringsSep ", " unresolvedVhosts}.
          '';
        }
        {
          # Den Zeichensatz + `/0` + fuehrende Nullen erzwingt bereits der Optionstyp
          # (default.nix). Hier bleibt die SEMANTIK: privates Netz UND sinnvolle
          # Prefix-Grenzen. Vorher pruefte nur ein Praefix-Match (`10\.` …) plus
          # `hasSuffix "/0"` — ein zu weites /1 kam damit durch, und `lanAbort`
          # (`not remote_ip …`) haette halb IPv4 in Richtung WAN geoeffnet.
          # Ref: Review 2026-10-17, Finding 4; ausgelagert nach lib/ingress-access.nix (D-14-02).
          assertion = lib.all ia.isPrivateCidr trustedCidrs;
          message = "[mediNix/511] trustedCidrs enthält Nicht-Private-Netze oder einen zu weiten Prefix (z. B. /1) — Gefahr der WAN-Freischaltung.";
        }
        {
          assertion = loopbackCidrs == [ ];
          message = "[mediNix/511] trustedCidrs enthält Loopback-Netze (${lib.concatStringsSep ", " loopbackCidrs}) — Loopback ist kein LAN-Trust-Boundary und wird von lanAbort explizit blockiert.";
        }
        {
          assertion = cfg.ingress.auth.mode == "forward-auth" || publicWithoutAuth == { };
          message = "[mediNix] public vhost(s) without authentication: ${lib.concatStringsSep ", " (lib.attrNames publicWithoutAuth)}. Set ingress.auth.mode = \"forward-auth\", or acknowledge each with allowUnauthenticated = true.";
        }
        {
          assertion = publicBypassPaths == { };
          message = "[mediNix] public vhost(s) with unauthenticatedPaths (auth bypass): ${lib.concatStringsSep ", " (lib.attrNames publicBypassPaths)}. Remove the paths, switch to accessGroup = \"stream\", set allowUnauthenticated = true, or acknowledge with ingress.vhosts.<name>.acknowledgePathBypass = true.";
        }
        {
          assertion = wanNotAllowed == { };
          message = "[mediNix/511] WAN-Gate: WAN-Exposition nur fuer 55-core-Dienste mit expliziter Manifest-Freigabe (wanAllowed = true + WAN-Klasse) und die zentral deklarierten Edge-/IdP-Ausnahmen 511 Caddy / 512 Pocket ID; betroffen: ${lib.concatStringsSep ", " (lib.attrNames wanNotAllowed)}.";
        }
        {
          assertion = (wanEnabled == { }) || tlsEnabled;
          message = "[mediNix/511] WAN-Dienste (public/stream/idp) ohne aktives TLS: ${lib.concatStringsSep ", " wanWithoutTls}. Set ingress.tls.acmeHost/mode oder stufe den Dienst auf internal zurueck.";
        }
        {
          assertion = (wanEnabled == { }) || cfg.host.domain != null;
          message = "[mediNix/511] WAN-Dienste (public/stream/idp) ohne medinix.host.domain: ${lib.concatStringsSep ", " wanWithoutDomain}. Ohne Domain gibt es keine WAN-VHosts; setze domain oder accessGroup = internal.";
        }
        {
          assertion = (enabledServices == { } && !landingOn) || trustedCidrs != [ ];
          message = "[mediNix] ingress.trustedCidrs is empty but vhosts/landing are enabled. Set your real LAN CIDR(s) — no implicit trust of RFC1918/CGNAT.";
        }
        {
          # UDS-Ratsche: Ein Dienst mit uds_socket = true darf im tatsaechlich
          # gerenderten Caddyfile nur ueber seinen Unix-Socket geroutet werden,
          # niemals zusaetzlich/ersatzweise ueber TCP (prueft das Render-Ergebnis
          # statt einer Kopie der Render-Bedingung).
          assertion = lib.all (
            n:
            let
              m = enabledServices.${n};
            in
            (m.upstreamType or "tcp") != "uds"
            || (
              let
                udsPath = m.socketPath or null;
                ip = m.ip or null;
                port = m.port or null;
              in
              udsPath != null
              && lib.hasInfix "reverse_proxy unix/${udsPath}" caddyConfigStr
              && !(
                ip != null
                && port != null
                && lib.hasInfix "reverse_proxy http://${ip}:${toString port}" caddyConfigStr
              )
            )
          ) (lib.attrNames enabledServices);
          message = "[mediNix/511] UDS-Ratsche verletzt: Ein Dienst mit upstreamType = \"uds\" wird im Caddyfile nicht ausschliesslich ueber unix/ geroutet oder socketPath fehlt!";
        }
      ]
      ++ (
        let
          # Finding 20 (Review 2026-10-17): `idp` und `stream` sind WAN-offen OHNE
          # Ingress-Auth. `idp` gehoert dem IdP selbst; `stream` nur Diensten, deren
          # Manifest-Eintrag stream deklariert - jede Abweichung braucht die
          # ausdrueckliche Ack `ingress.streamAck`. Geprueft wird die WIRKSAME
          # Zugriffsgruppe (Vhost-Override gewinnt), ueber Manifest UND vhosts.
          names = lib.unique (
            lib.attrNames (config.medinix.manifest or { }) ++ lib.attrNames (cfg.ingress.vhosts or { })
          );
          groupOf = n: accessGroupOf n (config.medinix.manifest.${n} or { });
          declaredOf = n: config.medinix.manifest.${n}.accessGroup or "none";
          idpNames = lib.filter (n: groupOf n == "idp") names;
          idpBad = lib.filter (n: (config.medinix.manifest.${n}.authMode or "unspecified") != "idp") idpNames;
          unackedStream = lib.filter (
            n: groupOf n == "stream" && declaredOf n != "stream" && !(lib.elem n ing.streamAck)
          ) names;
        in
        [
          {
            assertion = idpBad == [ ];
            message = "[mediNix] accessGroup = \"idp\" is reserved for the IdP itself (manifest authMode = \"idp\"); offending: ${lib.concatStringsSep ", " idpBad}. Use \"stream\" (app login) or \"public\" + forward_auth.";
          }
          {
            assertion = unackedStream == [ ];
            message = "[mediNix] accessGroup = \"stream\" deviates from the manifest declaration for: ${lib.concatStringsSep ", " unackedStream}. stream is WAN-visible without ingress auth - acknowledge with medinix.ingress.streamAck = [ \"<service>\" ].";
          }
        ]
      );

      services.caddy.globalConfig = lib.mkIf useGlobal globalOptions;

      services.caddy.virtualHosts = lib.mkIf useGlobal (
        lib.listToAttrs (
          map (e: {
            inherit (e) name;
            value = {
              extraConfig = e.body;
            };
          }) allSites
        )
      );

      # Finding 7 (Review 2026-10-17): im Global-Modus haengen wir uns an die
      # HOST-Caddy. Was der Host ueberschreiben koennen muss, steht auf mkDefault.
      # `RuntimeDirectory` bleibt hart: unser Admin-Endpoint zeigt auf
      # `unix//run/caddy/admin.sock` (siehe `adminEndpoint` oben) - biegt der Host
      # das um, laeuft der Socket ins Leere. `auto_https off` in der globalConfig
      # ist ebenfalls funktional (TLS kommt aus 514/ACME), siehe `ingress.mode`.
      systemd.services.caddy = lib.mkIf useGlobal {
        # Kein Zeit-Gate fuer Caddy: startet mit vorhandenem Zertifikat
        # (/var/lib/acme/... oder certFile) auch im LAN-Notbetrieb (#103).
        serviceConfig = {
          Type = lib.mkDefault "notify";
          LimitNOFILE = lib.mkDefault 1048576;
          OOMScoreAdjust = lib.mkDefault (-900);
          RuntimeDirectory = "caddy";
          RuntimeDirectoryMode = lib.mkDefault "0700";
        };
      };

      environment.etc."caddy-media/Caddyfile" = lib.mkIf (!useGlobal) {
        text = caddyConfigStr;
      };

      networking.firewall.allowedTCPPorts = lib.mkIf (cfg.hostIntegration.firewall == "managed") (
        if tlsEnabled then
          [
            80
            443
          ]
        else
          [ 80 ]
      );
      networking.firewall.allowedUDPPorts = lib.mkIf (
        cfg.hostIntegration.firewall == "managed" && tlsEnabled
      ) [ 443 ];
    })

    (lib.mkIf (ingressActive && !useGlobal) caddyStandalone)
    (lib.mkIf (ingressActive && !useGlobal) {
      systemd.services.caddy-media.reloadTriggers = [
        config.environment.etc."caddy-media/Caddyfile".source
      ];
      # Caddy-media startet unabhaengig vom Zeit-Gate mit vorhandenem Zertifikat (#103).
    })

    (lib.mkIf (ingressActive && ing.tls.acmeHost != null) {
      users.groups.caddy = { };
      security.acme.certs.${ing.tls.acmeHost}.reloadServices =
        if useGlobal then [ "caddy.service" ] else [ "caddy-media.service" ];
    })

    (lib.mkIf (ingressActive && !useGlobal && ing.tls.acmeHost != null) {
      users.users.caddy-media.extraGroups = [ "caddy" ];
    })

    # Caddy-User (global = caddy, standalone = caddy-media) in alle UDS-Service-Gruppen
    (lib.mkIf ingressActive (
      let
        caddyUser = if useGlobal then "caddy" else "caddy-media";
        udsServices = lib.filterAttrs (
          _: m: (m.enable or false) && (m.upstreamType or "tcp") == "uds"
        ) manifest;
      in
      {
        users.users.${caddyUser}.extraGroups = lib.mkAfter (lib.attrNames udsServices);
      }
    ))
  ];
}
