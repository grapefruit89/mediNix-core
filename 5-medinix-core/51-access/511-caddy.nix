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
# 51-access/511-caddy.nix — manifest-driven Caddy ingress (ADR-51)
#
# Role: the single HTTP(S) face. Renders the Caddyfile from `medinix.manifest`
# and `medinix.ingress`, covering vhosts, forward_auth, header strip and access
# logs (journald for 516); attaches to host Caddy or runs standalone
# `caddy-media`.
#
# Contract:
#   512 is the OIDC IdP and never a forward_auth upstream; 517 provides the
#   forward-auth proxy on its Unix socket; 514 supplies TLS; 513 DNS;
#   515 split-DNS; 519 checks the ingress invariants.
#   Catch-all *.${domain} renders respond 404 (T-01). Wildcard check: Caddy
#   matches *.${domain} only one label deep — a.b.${domain} does not fall
#   under the catch-all and is rejected by Caddy with its default 404.
#   Verification: curl -H 'Host: a.b.${domain}' → 404.
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   IdP (512):        `5-medinix-core/51-access/512-pocket-id.nix#_1-access`
#   Auth proxy (517): `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`
#   Ingress contract: `5-medinix-core/51-access/510-ingress-SERVICE.md`
#   Access resolver:  `5-medinix-core/lib/ingress-access.nix`
#   Caddy renderer:   `5-medinix-core/lib/caddy-render.nix`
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
  mtlsServices = lib.filterAttrs (n: m: ia.mtlsRequiredOf cfg n m) enabledServices;
  wanWithoutTls = if tlsEnabled then [ ] else lib.attrNames wanEnabled;
  wanWithoutDomain = if domain != null then [ ] else lib.attrNames wanEnabled;

  inherit (ing) trustedCidrs;
  lanGateway = cfg.host.lanGateway or null;
  loopbackCidrs = lib.filter (
    c:
    let
      addr = lib.head (lib.splitString "/" c);
    in
    (builtins.match "^127\\..*" addr != null) || addr == "::1"
  ) trustedCidrs;

  # Defined in lib/ingress-access.nix (duplicate with 518 removed).
  tlsEnabled = ia.tlsEnabledOf ing;

  caddyRender = import ../lib/caddy-render.nix { inherit lib; };
  rendered = caddyRender.render {
    inherit
      cfg
      useGlobal
      domain
      tlsEnabled
      enabledServices
      routeOf
      accessGroupOf
      allowUnauthenticatedOf
      unauthenticatedPathsOf
      trustedCidrs
      lanGateway
      ;
  };
  inherit (rendered)
    allSites
    caddyConfigStr
    duplicateSiteNames
    globalOptions
    ;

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
      sectioned = true;
      # NO mediaGroup: ADR-0000 §4 is explicit — "Edge ingress (511) and
      # identity (512) never receive GID 5000". 511 does not serve media
      # storage; everything goes through reverse_proxy or apex redirect.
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
    # mkDefault. `RuntimeDirectory` stays hard: the renderer pins the admin
    # endpoint at `unix//run/caddy/admin.sock` (see
    # `5-medinix-core/lib/caddy-render.nix`) — if the host redirects it, the
    # socket misses. `auto_https off` in globalConfig is also
    # functional (TLS comes from 514/ACME), see `ingress.mode`.
    # No time gate for Caddy: it starts with an existing certificate
    # (/var/lib/acme/... or certFile) even in LAN emergency mode (#103).
    (lib.mkIf (ingressActive && useGlobal) {
      systemd.services.caddy.serviceConfig.Type = lib.mkDefault "notify";
      systemd.services.caddy.serviceConfig.LimitNOFILE = lib.mkDefault 1048576;
      systemd.services.caddy.serviceConfig.OOMScoreAdjust = lib.mkDefault (-900);
    })

    # Sectioned factory payload from lib/service-factory.nix (sectioned = true):
    # carrier in _1 access, security/users in _2 security, maintenance/tmpfiles
    # in _7 maintenance, assertions in _9 guardrails (#237).
    (lib.mkIf (ingressActive && !useGlobal) caddyStandalone.carrier)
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
    (lib.mkIf (ingressActive && !useGlobal) caddyStandalone.security)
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
    (lib.mkIf (ingressActive && !useGlobal) caddyStandalone.maintenance)
    (lib.mkIf (ingressActive && useGlobal) {
      systemd.services.caddy.serviceConfig.RuntimeDirectory = "caddy";
      systemd.services.caddy.serviceConfig.RuntimeDirectoryMode = lib.mkDefault "0700";
    })

    # _9 guardrails
    (lib.mkIf (ingressActive && !useGlobal) caddyStandalone.guardrails)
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
          # mTLS wall (#282): domain set + non-55 service => TLS + client CA
          # mandatory. Without it the service would be CIDR-only or plain
          # HTTP on its domain name. Fail-closed, no silent downgrade.
          assertion =
            mtlsServices == { }
            || cfg.host.domain == null
            || (tlsEnabled && ing.tls.clientCaFile != null);
          message = "[mediNix/511] mTLS gate: only 55-core plus 511/512 may be published to WAN; every other service needs mTLS on its domain vhost. Set ingress.tls.clientCaFile (and TLS) or remove the domain. Affected: ${lib.concatStringsSep ", " (lib.attrNames mtlsServices)}.";
        }
        {
          # Caddy < 2.11.1 fail-open on broken client CA (CVE-2026-27586).
          assertion = ing.tls.clientCaFile == null || lib.versionAtLeast caddyPackage.version "2.11.1";
          message = "[mediNix/511] mTLS requires Caddy >= 2.11.1, have ${caddyPackage.version}.";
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
          assertion = (enabledServices == { }) || trustedCidrs != [ ];
          message = "[mediNix] ingress.trustedCidrs is empty but vhosts are enabled. Set your real LAN CIDR(s) — no implicit trust of RFC1918/CGNAT.";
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
