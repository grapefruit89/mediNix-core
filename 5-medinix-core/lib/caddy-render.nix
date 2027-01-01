# ---
# id: "caddy-render"
# kind: library
# title: "Pure Caddyfile renderer for ingress 511 (manifest-driven sites)"
# status: active
# anchors: ["single-source-of-truth", "dry", "design-by-contract"]
# upstream: "intern"
# provides: ["caddy-render", "51-access/caddy-render"]
# requires: ["ingress-access"]
# ---
# Pure renderer extracted from 511-caddy.nix: takes resolved ingress inputs and
# returns Caddyfile strings/sites, without reading NixOS config itself. This keeps
# module 511 sectionable and lets tests target the generator directly.
{ lib }:
let
  ia = import ./ingress-access.nix { inherit lib; };
in
{
  render =
    {
      cfg,
      useGlobal,
      domain,
      tlsEnabled,
      enabledServices,
      routeOf,
      accessGroupOf,
      allowUnauthenticatedOf,
      unauthenticatedPathsOf,
      trustedCidrs,
      lanGateway,
    }:
    let
      ing = cfg.ingress;
      trustedCidrsStr = builtins.concatStringsSep " " trustedCidrs;
      # Hairpin NAT can make a WAN request appear from the router/gateway address
      # as the LAN source. Loopback is never a LAN source. Both are therefore
      # blocked explicitly regardless of trustedCidrs.
      explicitLanDeny = [
        "127.0.0.0/8"
        "::1/128"
      ]
      ++ lib.optional (lanGateway != null) lanGateway;

      # TLS target values (#165, ADR-51): protocols and TLS 1.2 ciphers are
      # pinned to the Caddy default range / Mozilla intermediate AEAD set so
      # an upstream default change cannot silently weaken the edge; the
      # local gate tools/checks/caddy_headers.py enforces exactly this.
      # Curves stay unpinned on purpose: Caddy's default group list (incl.
      # the post-quantum hybrid) must keep evolving with upstream, and the
      # gate rejects any curves override outside the documented allowlist.
      tlsOptions = ''
        protocols tls1.2 tls1.3
        ciphers TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256 TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256 TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384 TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384 TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256 TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256
      '';

      # mTLS wall (#282): only 55-core + 511/512 are WAN for humans.
      # Every other service requires a client certificate on its domain
      # vhost. client_auth must NOT enter the shared tlsDirective, or
      # 55/Pocket ID humans would be locked out.
      clientAuth = lib.optionalString (ing.tls.clientCaFile != null) ''
        client_auth {
          mode require_and_verify
          trust_pool file ${ing.tls.clientCaFile}
        }
      '';
      tlsDirectiveWith =
        extra:
        if ing.tls.acmeHost != null then
          "tls /var/lib/acme/${ing.tls.acmeHost}/fullchain.pem /var/lib/acme/${ing.tls.acmeHost}/key.pem {\n${tlsOptions}${extra}}"
        else if ing.tls.mode == "custom" then
          "tls ${ing.tls.certFile} ${ing.tls.keyFile} {\n${tlsOptions}${extra}}"
        else if ing.tls.mode == "internal" then
          "tls internal {\n${tlsOptions}${extra}}"
        else
          "";
      tlsDirective = tlsDirectiveWith "";
      tlsDirectiveMtls = tlsDirectiveWith clientAuth;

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
      wanServices = lib.filterAttrs (n: m: ia.wanAllowedOf cfg n m) enabledServices;

      # 2b. Every non-WAN service also gets its <name>.<domain> name when a host
      # domain is set, but LAN-only via CIDR abort (lanAbort). Thus every service is
      # reachable under its domain without opening WAN surface outside 55-core
      # (plus pocket-id).
      lanOnlyServices = lib.filterAttrs (n: m: ia.mtlsRequiredOf cfg n m) enabledServices;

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
                    ${tlsDirectiveMtls}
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

      # 3. Domain apex redirect to Pocket ID ("My apps", #249)
      # Replaces the former unauthenticated static 518 landing page so no
      # service catalog is exposed on WAN. Uses an explicit target URL or
      # derives the exposed local 512 Pocket ID host from routeOf.
      pocketIdRoute =
        if (enabledServices ? "pocket-id") then routeOf "pocket-id" enabledServices."pocket-id" else null;
      derivedPocketIdUrl =
        if pocketIdRoute != null && pocketIdRoute.domainHosts != [ ] then
          "${if tlsEnabled then "https" else "http"}://${builtins.head pocketIdRoute.domainHosts}"
        else
          null;
      apexTargetUrl =
        if (ing.apexRedirect.target or null) != null then ing.apexRedirect.target else derivedPocketIdUrl;
      apexOn = (ing.apexRedirect.enable or true) && domain != null && apexTargetUrl != null;

      apexSites = lib.optionals apexOn (
        if tlsEnabled then
          [
            (mkSite "http://${domain}" "redir https://{host}{uri} permanent")
            (mkSite domain ''
              ${tlsDirective}
              ${securityHeaders}
              ${errorHandler}
              redir ${apexTargetUrl} 302
            '')
          ]
        else
          [
            (mkSite "http://${domain}" ''
              ${baselineHeaders}
              ${errorHandler}
              redir ${apexTargetUrl} 302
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

      allSites = lanSites ++ wanSites ++ lanOnlySites ++ apexSites ++ catchAllSites;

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
    in
    {
      inherit
        allSites
        apexOn
        caddyConfigStr
        duplicateSiteNames
        globalOptions
        ;
    };
}
