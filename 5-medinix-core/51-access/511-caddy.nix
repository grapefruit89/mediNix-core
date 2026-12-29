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
# Catch-all *.${domain} renders respond 404 (T-01). Wildcard check: Caddy matches
# *.${domain} only one label deep — a.b.${domain} does not fall under the
# catch-all and is rejected by Caddy with its default 404.
# Verification: curl -H 'Host: a.b.${domain}' → 404.
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   IdP (512):        `5-medinix-core/51-access/512-pocket-id.nix`
#   Auth proxy (517): `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`
#   Ingress contract: `5-medinix-core/51-access/510-ingress-SERVICE.md`
#   Access resolver:  `5-medinix-core/lib/ingress-access.nix`
#   Service factory:  `5-medinix-core/lib/service-factory.nix`
#   Policies:         `5-medinix-core/50-foundation/503-policies.nix`
#   Security matrix:  `docs/ingress-security-matrix.md`
#   Pin tests:        `tools/tests/test_ingress_hardening.py`
#   Hardening check:  `tools/checks/ingress_hardening.py`
#   Semantic anchors: declared in the Nixmeta header (`anchors:`), vocabulary
#                     `tools/gesetz/anchors.json`, definitions `docs/anchors/`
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

  # Global (host Caddy) or standalone (caddy-media)? The decision lives in
  # lib/ingress-access.nix because 516 derives its journal unit from it.
  useGlobal = ia.useGlobalOf ing.mode config.services.caddy.enable;
  caddyPackage = if useGlobal then config.services.caddy.package else pkgs.caddy;

  # Single producer for exposure — shared for real: the resolution lives in
  # lib/ingress-access.nix and is imported by 511 (rendering), 513 (DNS), and
  # 518 (tiles). It used to live only here while 513/518 read the manifest
  # directly, so the override silently diverged (F2: a LAN client spoofed the
  # Host header and got in without login; 513 even published a record for
  # accessGroup = "none").
  accessGroupOf = ia.accessGroupOf cfg;

  # Acknowledgement for a deliberately unauthenticated public vhost. Resolution
  # follows `accessGroup` and `landing`: the vhost override WINS, `null` lets
  # the manifest decide.
  # Previously it was an OR of manifest and vhost. That was monotonic in the
  # wrong direction: a manifest ack could not be revoked by the host
  # (`vhosts.<n>.allowUnauthenticated = false` was a no-op), so an inherited
  # ack silently opened access. Now a lost ack fails the build (fail-closed),
  # and an explicit `false` revokes the manifest ack.
  # Historical audit note: 2026-10-17 review.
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

  # WAN is allowed only for core services (55x) plus pocket-id (login).
  wanNotAllowed = lib.filterAttrs (
    n: m: ia.isWan (accessGroupOf n m) && !(ia.wanAllowedOf cfg n m)
  ) enabledServices;

  wanEnabled = lib.filterAttrs (n: m: ia.isWan (accessGroupOf n m)) enabledServices;
  wanWithoutTls = if tlsEnabled then [ ] else lib.attrNames wanEnabled;
  wanWithoutDomain = if domain != null then [ ] else lib.attrNames wanEnabled;

  inherit (ing) trustedCidrs;
  trustedCidrsStr = builtins.concatStringsSep " " trustedCidrs;
  lanGateway = cfg.host.lanGateway or null;

  # Hairpin NAT can make a WAN request appear from the router/gateway address
  # as the LAN source. Loopback is never a LAN source. Both are therefore
  # blocked explicitly regardless of trustedCidrs.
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

  # Defined in lib/ingress-access.nix (duplicate with 518 removed).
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

  # Baseline without HSTS for .lan/catch-all (#30): HSTS belongs on HTTPS only;
  # the remaining headers apply on every route.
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

  # Uniform error response (#30): no upstream banners, fail-closed.
  errorHandler = ''
    handle_errors {
      header -Server
      respond "Error {err.status_code}" {err.status_code}
    }
  '';

  # request_header: strip client-supplied identity headers on EVERY route.
  # R19: the list MUST be a superset of copy_headers — otherwise Caddy passes
  # all remaining client headers through to the upstream, and a service that
  # trusts e.g. X-Forwarded-User or X-WEBAUTH-USER could be spoofed from WAN.
  # The check mediNix-ingress-header-strip-superset keeps both lists equal.
  #
  # Scope: the strip has been at the START of every `route` block since the
  # 2026-10-17 review (right after the optional lanAbort), not only in
  # `authBlock`. Previously stream/idp/.lan and public+allowUnauthenticated got
  # NO strip — a service trusting an identity header there (exactly the threat
  # model below) was spoofable from WAN. The order
  # request_header < forward_auth is preserved (the check
  # mediNix-ingress-header-strip verifies it by line number).
  # SSoT for identity headers: `strip` applies to every route, `copy = true`
  # is the subset oauth2-proxy may forward to the upstream via forward_auth.
  # The strip list must be a superset of copy_headers (R19); additional static
  # denies live in extraStripHeaders.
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

  # TLS internal needs Caddy's internal certificate authority. A blanket
  # `auto_https off` would disable that PKI automation; `disable_redirects`
  # suppresses automatic redirects (HTTP hosts are declared explicitly) while
  # allowing `tls internal`. ACME/custom certificates continue to load as
  # ready-made files and need no automation.
  globalOptions = ''
    ${adminEndpoint}
    persist_config off
    ${if ing.tls.mode == "internal" then "auto_https disable_redirects" else "auto_https off"}
    servers {
      timeouts {
        read_header 5s
        # #223/Claude: read_body_idle 30s instead of a hard read_body limit
        # (P2 rejected; no default limit, large uploads must not abort globally).
        # Full-duplex HTTP/2 streams with long send pauses remain a hypothesis (P3).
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

  # Uniform handler generator for all service types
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
      # Auth separation (ADR-51): needsAuth applies EXCLUSIVELY to
      # accessGroup == "public" (without allowUnauthenticated). `stream`
      # (Jellyfin, Audiobookshelf, ReadMeABook, DroppedNeedle — native app
      # auth/OIDC) is NEVER wrapped with forward_auth; Navidrome is public +
      # ExtAuth header behind Caddy forward_auth. Seerr (554) is the accepted
      # public+allowUnauthenticated exception (no OIDC).
      # .lan is not a trust boundary but is only gated per CIDR (lanAbort).
      # No localBypass switch anymore (it was never wired, see
      # docs/ingress-security-matrix.md R3).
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
      # ADR-51: the auth proxy's login/callback endpoint must be reachable
      # BEFORE every `forward_auth`, otherwise the browser can never log in
      # (deadlock: no login without /oauth2/*, no /oauth2/* without login).
      # Caddy sorts `handle` before `route`; the path is NOT stripped —
      # oauth2-proxy expects its own `proxyPrefix` (/oauth2).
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
      # K-02 (#225, upstream hardening): Pocket-ID admin API (/api/admin/*) on
      # the WAN IdP vhost is reachable from private networks only; browser login
      # and OIDC flow do not need it. Only !isLocal + idp so .lan/internal stay
      # unchanged. private_ranges is Caddy's built-in macro (RFC1918 + loopback +
      # ULA), not a host-provided value.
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

  # 1. Local vhosts: EVERY active service gets plain http://${name}.lan
  lanSites = lib.mapAttrsToList (
    name: meta: mkSite "http://${name}.lan" (mkServiceBlock name meta { isLocal = true; })
  ) enabledServices;

  # 2. External WAN vhosts: public, stream, and idp.
  wanServices = lib.filterAttrs (n: m: ia.isWan (accessGroupOf n m)) enabledServices;

  # 2b. Every non-WAN service also gets its <name>.<domain> name when a host
  # domain is set, but LAN-only via CIDR abort (lanAbort). Thus every service is
  # reachable under its domain without opening WAN surface outside 55-core
  # (plus pocket-id).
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

  # 3. Landing page and dashboard (split-horizon)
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
    # WAN apex landing only on explicit request (historical review finding 10):
    # it is unauthenticated and has no CIDR abort and lists every stream/public
    # service with hostnames. `dashboard.lan` above (LAN, lanAbort) stays
    # independent of this.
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

  # 4. Catch-all abort for unknown WAN subdomains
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

  # UDS ratchet helper (assertion below): a service with uds_socket = true may
  # be routed in the rendered Caddyfile only via its Unix socket, never
  # additionally/fallback via TCP (checks the render result rather than a copy
  # of the render condition).
  udsRouteOk =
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
    );

  # idp/stream guard helpers (historical review finding 20, 2026-10-17):
  # `idp` and `stream` are WAN-exposed WITHOUT ingress auth. `idp` belongs to
  # the IdP itself; `stream` only to services whose manifest entry declares
  # stream — any deviation needs the explicit ack `ingress.streamAck`. The
  # check uses the EFFECTIVE access group (vhost override wins) across
  # manifest AND vhosts.
  idpStreamAssertions =
    let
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
    ];

  # Caddy user (global = caddy, standalone = caddy-media) and active UDS
  # services, used by the security section to join all UDS service groups.
  caddyUser = if useGlobal then "caddy" else "caddy-media";
  udsServices = lib.filterAttrs (
    _: m: (m.enable or false) && (m.upstreamType or "tcp") == "uds"
  ) manifest;

  caddyStandalone =
    let
      caddyIdent = df.deriveIdentity "caddy-media" ((import ../lib/programm-register.nix).numOf "caddy"); # UID 5110, StateDir /var/lib/caddy-media
    in
    (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
      name = "caddy-media";
      inherit (caddyIdent) uid;
      # NO mediaGroup: ADR-0000 §4 is explicit — "Edge ingress (511) and
      # identity (512) never receive GID 5000". 511 does not serve media
      # storage: the landing root comes from 518 (pkgs.runCommand -> Nix store
      # path, world-readable); everything else goes through reverse_proxy to
      # the service. This previously set mediaGroup = true with a comment citing
      # §4 as justification even though §4 forbids exactly that (historical
      # review finding 6, 2026-10-17).
      execStart = "${pkgs.caddy}/bin/caddy run --config /etc/caddy-media/Caddyfile";
      stateDir = caddyIdent.baseStateDir;
      profile = "network";
      # CPU/IO/memory live in 5-medinix-core/50-foundation/503-policies.nix
      # (SSoT). Here only what does NOT belong to the memory/resource policy.
      extraConfig = {
        Type = lib.mkDefault "notify";
        # No WatchdogSec: Caddy 2.11 sends READY=1/RELOADING=1/STOPPING=1 via
        # NOTIFY_SOCKET but no WATCHDOG=1 keepalives (WatchdogSec would cause
        # periodic SIGABRT restarts).
        # Plain instead of mkDefault so profiles.network (mkDefault
        # "on-failure"/"5s") is overridden cleanly without priority-1000 collision.
        Restart = "always";
        RestartSec = "2s";
        LimitNOFILE = lib.mkDefault 1048576;
        RuntimeDirectoryMode = "0700";
        ExecReload = "${pkgs.caddy}/bin/caddy reload --config /etc/caddy-media/Caddyfile --adapter caddyfile --address unix//run/caddy-media/admin.sock --force";
      };
    };
in
{
  # _0 foundation
  options.medinix.ports.caddy = lib.mkOption {
    type = lib.types.port;
    default =
      (df.deriveIdentity "caddy" ((import ../lib/programm-register.nix).numOf "caddy")).derivedPort;
    description = "Port for caddy (Num × 10, ADR-50).";
  };

  # _1 access
  config = lib.mkMerge [
    # Catalog entry for the ingress core itself. hasDaemon = false: Caddy stays
    # outside the engine accounts/systemd defaults (host Caddy or caddy-media
    # via service-factory), but backup/guardrails/watchdog still see the service.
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
        # Edge exception per #121 (51-access/wan-policy.json): Caddy is the
        # central ingress and the only non-55 service besides Pocket ID (512)
        # allowed on WAN; wanAllowed makes the exception explicit.
        hasDaemon = false;
        role = "reverse-proxy";
        ui = {
          title = "Caddy";
          description = "Central ingress/reverse proxy";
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
          notes = "Renders only medinix.manifest (manifest-only); no service names in the renderer.";
        };
        sources = {
          upstream = "https://caddyserver.com/docs/";
          repo = "https://github.com/caddyserver/caddy";
          nixos = "https://search.nixos.org/options?query=services.caddy";
        };
      };
    }

    (lib.mkIf (ingressActive && useGlobal) {
      services.caddy.globalConfig = globalOptions;
      services.caddy.virtualHosts = lib.listToAttrs (
        map (e: {
          inherit (e) name;
          value = {
            extraConfig = e.body;
          };
        }) allSites
      );
    })

    # Host Caddy integration (historical review finding 7, 2026-10-17): in global
    # mode we attach to the host Caddy. Whatever the host may override stays on
    # mkDefault. `RuntimeDirectory` stays hard: our admin endpoint points at
    # `unix//run/caddy/admin.sock` (see `adminEndpoint` above) — if the host
    # redirects it, the socket misses. `auto_https off` in globalConfig is also
    # functional (TLS comes from 514/ACME), see `ingress.mode`.
    # No time gate for Caddy: it starts with an existing certificate
    # (/var/lib/acme/... or certFile) even in LAN emergency mode (#103).
    (lib.mkIf (ingressActive && useGlobal) {
      systemd.services.caddy.serviceConfig.Type = lib.mkDefault "notify";
      systemd.services.caddy.serviceConfig.LimitNOFILE = lib.mkDefault 1048576;
      systemd.services.caddy.serviceConfig.OOMScoreAdjust = lib.mkDefault (-900);
    })

    # caddyStandalone is an opaque factory payload from lib/service-factory.nix
    # (mixed carrier/security/maintenance roles); it stays a documented mixed
    # block under the carrier anchor _1.
    (lib.mkIf (ingressActive && !useGlobal) caddyStandalone)
    (lib.mkIf (ingressActive && !useGlobal) {
      systemd.services.caddy-media.reloadTriggers = [
        config.environment.etc."caddy-media/Caddyfile".source
      ];
      # Caddy-media starts independently of the time gate with an existing
      # certificate (#103).
    })

    (lib.mkIf (ingressActive && ing.tls.acmeHost != null) {
      security.acme.certs.${ing.tls.acmeHost}.reloadServices =
        if useGlobal then [ "caddy.service" ] else [ "caddy-media.service" ];
    })

    # _2 security
    # Caddyfile config for the standalone caddy-media unit.
    (lib.mkIf (ingressActive && !useGlobal) {
      environment.etc."caddy-media/Caddyfile" = {
        text = caddyConfigStr;
      };
    })

    (lib.mkIf ingressActive {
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

    (lib.mkIf (ingressActive && ing.tls.acmeHost != null) {
      users.groups.caddy = { };
    })

    (lib.mkIf (ingressActive && !useGlobal && ing.tls.acmeHost != null) {
      users.users.caddy-media.extraGroups = [ "caddy" ];
    })

    # Caddy user (global = caddy, standalone = caddy-media) in all UDS service groups.
    (lib.mkIf ingressActive {
      users.users.${caddyUser}.extraGroups = lib.mkAfter (lib.attrNames udsServices);
    })

    # _7 maintenance
    (lib.mkIf (ingressActive && useGlobal) {
      systemd.services.caddy.serviceConfig.RuntimeDirectory = "caddy";
      systemd.services.caddy.serviceConfig.RuntimeDirectoryMode = lib.mkDefault "0700";
    })

    # _9 guardrails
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
          message = "[mediNix/511] ingress.mode = standalone contradicts services.caddy.enable = true (port conflict 80/443, #223 F11); use mode = \"global\"/\"auto\" or disable host Caddy.";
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
          # The option type (default.nix) already enforces the character set,
          # `/0`, and leading zeros. The SEMANTICS stay here: private network AND
          # sensible prefix bounds. Previously only a prefix match (`10\.` ...) plus
          # `hasSuffix "/0"` was checked — an overly broad /1 passed, and `lanAbort`
          # (`not remote_ip ...`) would have opened half of IPv4 towards WAN.
          # Helper moved to `5-medinix-core/lib/ingress-access.nix` (D-14-02).
          assertion = lib.all ia.isPrivateCidr trustedCidrs;
          message = "[mediNix/511] trustedCidrs contains non-private networks or an overly broad prefix (e.g. /1) — risk of WAN exposure.";
        }
        {
          assertion = loopbackCidrs == [ ];
          message = "[mediNix/511] trustedCidrs contains loopback networks (${lib.concatStringsSep ", " loopbackCidrs}) — loopback is not a LAN trust boundary and is explicitly blocked by lanAbort.";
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
          message = "[mediNix/511] WAN gate: WAN exposure is allowed only for 55-core services with explicit manifest approval (wanAllowed = true + WAN class) and the centrally declared edge/IdP exceptions 511 Caddy / 512 Pocket ID; affected: ${lib.concatStringsSep ", " (lib.attrNames wanNotAllowed)}.";
        }
        {
          assertion = (wanEnabled == { }) || tlsEnabled;
          message = "[mediNix/511] WAN services (public/stream/idp) without active TLS: ${lib.concatStringsSep ", " wanWithoutTls}. Set ingress.tls.acmeHost/mode or downgrade the service to internal.";
        }
        {
          assertion = (wanEnabled == { }) || cfg.host.domain != null;
          message = "[mediNix/511] WAN services (public/stream/idp) without medinix.host.domain: ${lib.concatStringsSep ", " wanWithoutDomain}. Without a domain there are no WAN vhosts; set domain or accessGroup = internal.";
        }
        {
          assertion = (enabledServices == { } && !landingOn) || trustedCidrs != [ ];
          message = "[mediNix] ingress.trustedCidrs is empty but vhosts/landing are enabled. Set your real LAN CIDR(s) — no implicit trust of RFC1918/CGNAT.";
        }
        {
          # UDS ratchet: a service with uds_socket = true may be routed in the
          # actually rendered Caddyfile only via its Unix socket, never
          # additionally/fallback via TCP (checks the render result rather than a
          # copy of the render condition).
          assertion = lib.all udsRouteOk (lib.attrNames enabledServices);
          message = "[mediNix/511] UDS ratchet violated: a service with upstreamType = \"uds\" is not routed exclusively via unix/ in the Caddyfile or socketPath is missing!";
        }
      ]
      ++ idpStreamAssertions;
    })
  ];
}
