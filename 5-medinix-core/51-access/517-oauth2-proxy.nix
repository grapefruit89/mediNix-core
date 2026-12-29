# ---
# id: "oauth2-proxy"
# kind: module
# num: 517
# title: "oauth2-proxy — forward-auth bridge to the IdP (ADR-51)"
# status: "active"
# anchors: ["defense-in-depth", "least-privilege", "separation-of-concerns", "deep-modules"]
# upstream: "github:oauth2-proxy/oauth2-proxy"
# changelog: "https://github.com/oauth2-proxy/oauth2-proxy/releases"
# version_source: "nixpkgs"
# provides: ["oauth2-proxy"]
# requires: ["framework"]
# package: "oauth2-proxy"
# ---
# 51-access/517-oauth2-proxy.nix — forward-auth bridge (ADR-51)
#
# Role: Caddy (`5-medinix-core/51-access/511-caddy.nix`) asks this proxy for
# `forward_auth`; the proxy asks the IdP
# (`5-medinix-core/51-access/512-pocket-id.nix`) via OIDC. No dedicated vhost:
# 511 forwards `/oauth2/*` from every protected vhost to this module.
#
# Contract with 511:
#   517 provides: process on Unix socket `unix:///run/oauth2-proxy/oauth2-proxy.sock`,
#     `authProxyPresent = true`, and the default upstream
#     `unix//run/oauth2-proxy/oauth2-proxy.sock`.
#   517 does NOT provide: TCP listener, TLS, vhosts, DNS, Caddyfiles — that stays in 511.
#   (Port 5170 is only the derived identity/UID value, not a listener.)
#
# Secrets are sealed (ADR-521 in `docs/adr/ADR-52-security.md`): plaintext lives
# only in the unit's credential directory (`%d`); the Nix store only sees paths.
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md#adr-517`
#   ADR-52 security:  `docs/adr/ADR-52-security.md#adr-521`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   UPG derivation:   `5-medinix-core/50-foundation/501-decimal-engine.nix`
#   Caddy contract:   `5-medinix-core/51-access/511-caddy.nix#_1-access`
#   IdP:              `5-medinix-core/51-access/512-pocket-id.nix#_1-access`
#   Hardening:        `5-medinix-core/50-foundation/503-policies.nix`
#                     (`network` profile, single source; applied via factory)
#   Service factory:  `5-medinix-core/lib/service-factory.nix`
#   Pin tests:        `tools/tests/test_ingress_hardening.py`
#                     (`TestRest212Pins.test_oauth_pins`)
#   Semantic anchors: declared in the Nixmeta header (`anchors:`), vocabulary
#                     `tools/gesetz/anchors.json`, definitions `docs/anchors/`
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  oa = cfg.oauth2Proxy;
  sockPath = "/run/oauth2-proxy/oauth2-proxy.sock";
  meta = config.medinix.manifest.oauth2-proxy;

  # Hardening single source (#234): the `network` profile in
  # `5-medinix-core/50-foundation/503-policies.nix`, applied through the
  # service factory like 512 (upstream module, `hardeningOnly`) and split
  # by section like 511 (`sectioned`), so `_1`/`_2`/`_7` keep their A9
  # decades. No hand-mirrored subset in this module anymore: profile
  # changes in 503 reach this unit automatically. The manifest declares
  # the same profile (`hardeningProfile = "network"` in `_1 access`).
  # Deviations below are deliberate tightenings over the profile, which
  # is written for services binding a privileged TCP port; this unit
  # only serves a Unix socket and binds nothing:
  #   - no capabilities at all (bounding set and ambient both empty),
  #   - UMask 0007 so the socket stays group-accessible for Caddy (511),
  #   - no user-namespace remapping, which would remap the socket's
  #     group away from the real oauth2-proxy group Caddy joins.
  # The factory also derives the UDS bind ban from the manifest
  # (`transport = "uds"`); the profile carries the filesystem sandbox.
  hardening =
    (import ../lib/service-factory.nix { inherit lib config pkgs; })
      {
        name = "oauth2-proxy";
        ownsAccount = false; # Engine owns users.users.oauth2-proxy (UPG)
        stateDir = meta.stateDir or "/var/lib/oauth2-proxy";
        profile = "network";
        hardeningOnly = true;
        sectioned = true;
        extraConfig = {
          UMask = "0007";
          CapabilityBoundingSet = [ "" ];
          AmbientCapabilities = [ "" ];
          PrivateUsers = false;
        };
      };
in
{
  # _0 foundation
  options.medinix.oauth2Proxy = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Start the forward-auth proxy. Enabling it wires 511: `authProxyPresent`
        becomes true and `ingress.auth.forwardAuthUpstream` defaults to
        `unix//run/oauth2-proxy/oauth2-proxy.sock` (ADR-517).
      '';
    };
    oidcIssuerUrl = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "https://id.example.com";
      description = ''
        OIDC issuer reachable by the browser (public URL of the IdP). Must be
        an absolute `https://` URL when `enable` is true (asserted).
        `http://` is rejected without a loopback/local-test exception: the
        secure cookie and the browser redirect need HTTPS, and a local
        exception would silently become the production path.
      '';
    };
    clientID = lib.mkOption {
      type = lib.types.str;
      default = "mediNix";
      description = ''
        OIDC client ID registered with the issuer.
      '';
    };
    clientSecretCredential = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "^/.+");
      default = null;
      description = ''
        Absolute path **string** (quoted) to the sealed credential (systemd
        credential format, ADR-521) containing the OIDC client secret. Do not
        pass an unquoted Nix path literal: Nix would copy the secret into the
        world-readable store. The credential must be sealed with
        `--name=client-secret` because the unit reads `%d/client-secret`;
        loaded via `LoadCredentialEncrypted`; never plaintext.
      '';
    };
    emailDomains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "example.com" ];
      description = ''
        Allowed email domains for login (oauth2-proxy `email.domains`).
        Required when `enable` is true (assertion): no inherited upstream
        default, no empty entries, and no silent "*". To deliberately allow
        every address authenticated by the IdP, set "*" explicitly on the
        host — then Pocket ID (512) is the sole access gate.
      '';
    };
    cookieSecretCredential = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "^/.+");
      default = null;
      description = ''
        Absolute path **string** (quoted) to the **sealed** credential (ADR-521)
        containing the cookie signing secret (32 bytes). Do not pass an
        unquoted Nix path literal: Nix would copy the secret into the
        world-readable store. The credential must be sealed with
        `--name=cookie-secret` because the unit reads `%d/cookie-secret`.
      '';
    };
  };

  # _1 access
  config = lib.mkMerge [
    {
      # ADR-0000 / UPG: register the manifest entry ungated with `enable`
      # matching active state (uniform across 512/513/515/516/517). The engine
      # (501) only derives accounts/units for `enable = true`.
      medinix.manifest.oauth2-proxy = {
        packageVersion = (config.services.oauth2-proxy.package or pkgs.oauth2-proxy).version;
        enable = cfg.enable && oa.enable;
        num = (import ../lib/programm-register.nix).numOf "oauth2-proxy";
        unitName = "oauth2-proxy";
        transport = "uds";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        # upstreamType = "uds" makes 511 add the Caddy user to group
        # oauth2-proxy so Caddy can reach the socket; requires
        # RuntimeDirectoryMode 0770 and UMask 0007 below.
        upstreamType = "uds";
        socketPath = sockPath;
        hasDaemon = true;
        role = "auth-proxy";
        ui = {
          title = "OAuth2-Proxy";
          description = "Forward-auth bridge";
          icon = "oauth2-proxy";
          group = "Security";
        };
        monitoring = {
          enable = false;
        };
        ops = {
          priority = "high";
          ramBudget = "128M";
          notes = "Forward-auth proxy for Caddy (511) and Pocket-ID (512).";
        };
        sources = {
          upstream = "https://oauth2-proxy.github.io/oauth2-proxy/";
          repo = "https://github.com/oauth2-proxy/oauth2-proxy";
          nixos = "https://search.nixos.org/options?query=services.oauth2-proxy";
        };
      };
    }

    (lib.mkIf oa.enable {

      services.oauth2-proxy = {
        enable = true;
        provider = "oidc";
        inherit (oa) clientID oidcIssuerUrl;
        httpAddress = "unix://${sockPath}";
        # 511 sets the X-Forwarded-* headers; without reverseProxy the proxy
        # discards them, and without setXauthrequest the backend sees no user.
        reverseProxy = true;
        # Explicit trust list instead of the upstream trust-all default (#212).
        # The listener is a Unix socket; the real access gate is socket
        # ownership/mode (group oauth2-proxy, RuntimeDirectoryMode 0770).
        # Upstream does not document how UDS peers interact with
        # trustedProxyIP; keep an explicit loopback list (never fall back to
        # 0.0.0.0/0 or ::/0). A live host login test remains required.
        trustedProxyIP = [
          "127.0.0.1"
          "::1/128"
        ];
        setXauthrequest = true;
        email.domains = oa.emailDomains;
        # #115: pin auth defaults explicitly instead of inheriting upstream defaults.
        # Scope is deliberately minimal (OIDC + email + profile for remote groups);
        # email.domains comes from the required host option above (#212).
        scope = "openid email profile";
        cookie = {
          secure = true;
          httpOnly = true;
          expire = "168h0m0s";
          name = "_oauth2_proxy";
        };
        # Payload comes via the credential directory (`%d`). The nixpkgs options
        # clientSecretFile/cookie.secretFile deliberately stay null: they build an
        # UNSEALED LoadCredential that would only copy the encrypted file.
        # Flat key cookie-secret-file instead of `cookie = { secret-file = ...; }`:
        # the module merges extraConfig with flat `//` and would otherwise replace
        # the entire cookie attrset (secure/httponly/expire/name/refresh).
        # `%d` relies on the module rendering extraConfig directly into
        # ExecStart= (systemd expands `%d`); pinned in flake check
        # `mediNix-oauth2-proxy-upg`.
        extraConfig = {
          # #212: pin PKCE S256 instead of inheriting the off default. Pocket ID
          # must allow PKCE for the client; live login remains a host proof.
          code-challenge-method = "S256";
          client-secret-file = "%d/client-secret";
          cookie-secret-file = "%d/cookie-secret";
        };
      };

      # F19: no manual mirror anymore. Whoever enables 517 has an auth proxy,
      # and 511 points to it automatically — both are mkDefault, so the host can
      # override (e.g. to an external proxy).
      medinix.authProxyPresent = lib.mkDefault true;
      medinix.ingress.auth.forwardAuthUpstream = lib.mkDefault "unix/${sockPath}";
      # Upstream already sets Restart=always and after/wants=network-online.target
      # (pinned by mediNix-oauth2-proxy-upg); cap the respawn delay here.
      # Plain (not mkDefault): the factory profile defaults RestartSec to
      # 5s via mkDefault, and two mkDefault values would collide.
      systemd.services.oauth2-proxy.serviceConfig.RestartSec = "2s";
    })

    # Factory carrier slice (profile fields outside _2/_7, e.g. OOM/restart
    # defaults and journal logging) from `hardening` above.
    (lib.mkIf oa.enable {
      systemd.services.oauth2-proxy.serviceConfig = hardening.carrier.serviceConfig;
    })

    # _2 security
    # Factory security slice: the full `network` profile from
    # `5-medinix-core/50-foundation/503-policies.nix` (single source),
    # plus the UDS bind ban and peer state-dir isolation derived by
    # `5-medinix-core/lib/service-factory.nix`. Deliberately WITHOUT a
    # network-interface restriction: the proxy must reach the issuer
    # (network + DNS). External isolation is the Unix socket plus 511
    # as the only WAN face. Wiring in
    # `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`.
    (lib.mkIf oa.enable {
      systemd.services.oauth2-proxy.serviceConfig = hardening.security.serviceConfig;
    })

    (lib.mkIf oa.enable {
      # Sealed credentials (ADR-521 in `docs/adr/ADR-52-security.md#adr-521`).
      # Guard against null before the assertions run (eval may force the unit
      # first): never coerce a missing credential path to a string.
      systemd.services.oauth2-proxy.serviceConfig.LoadCredentialEncrypted =
        lib.optional (oa.clientSecretCredential != null) "client-secret:${oa.clientSecretCredential}"
        ++ lib.optional (oa.cookieSecretCredential != null) "cookie-secret:${oa.cookieSecretCredential}";
    })

    # _7 maintenance
    (lib.mkIf oa.enable {
      systemd.services.oauth2-proxy.serviceConfig = hardening.maintenance.serviceConfig;
    })

    (lib.mkIf oa.enable {
      systemd.services.oauth2-proxy.serviceConfig.RuntimeDirectory = "oauth2-proxy";
      systemd.services.oauth2-proxy.serviceConfig.RuntimeDirectoryMode = "0770";
      systemd.services.oauth2-proxy.serviceConfig.StateDirectory = "oauth2-proxy";
      systemd.services.oauth2-proxy.serviceConfig.StateDirectoryMode = "0700";
    })

    # _9 guardrails
    (lib.mkIf oa.enable {
      # Fail-closed contract checks (assertions fail the evaluation on misconfig).
      # Wiring in `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`.
      assertions = [
        {
          assertion = lib.hasPrefix "https://" oa.oidcIssuerUrl;
          message = ''
            [mediNix/517] oauth2Proxy.enable = true, but oidcIssuerUrl is missing or not https://.
            What: oidcIssuerUrl must be an absolute https:// issuer URL.
            Why: the browser is redirected to the issuer; without HTTPS the secure
              cookie and OIDC discovery break, and there is no login for protected services.
            How: set medinix.oauth2Proxy.oidcIssuerUrl = "https://<idp-host>".
              There is no http:// exception, not even for loopback/local tests.
          '';
        }
        {
          assertion = oa.emailDomains != [ ] && lib.all (d: d != "") oa.emailDomains;
          message = ''
            [mediNix/517] oauth2Proxy.enable = true, but emailDomains is empty or contains an empty entry.
            What: oauth2-proxy needs at least one non-empty pinned email.domains entry.
            Why: the upstream default must not silently decide who gets in.
            How: set medinix.oauth2Proxy.emailDomains = [ "<domain>" ],
              or deliberately [ "*" ] when only Pocket ID is the gate.
          '';
        }
        {
          assertion = oa.clientSecretCredential != null && oa.cookieSecretCredential != null;
          message = ''
            [mediNix/517] oauth2Proxy.enable = true, but the sealed credential paths
            are missing.
            What: clientSecretCredential and cookieSecretCredential must be set.
            Why: secrets only enter in sealed form (ADR-521) — no plaintext in the
              store and no silent fallback to an empty secret.
            How: point both options at the host-generated sealed credential files
              (sealed with --name=client-secret and --name=cookie-secret).
          '';
        }
      ];
    })
  ];
}
