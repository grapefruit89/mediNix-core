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
      systemd.services.oauth2-proxy.serviceConfig.RestartSec = lib.mkDefault "2s";
    })

    # _2 security
    (lib.mkIf oa.enable {
      # Unit hardening and sealed credentials; threat model: ADR-521 in
      # `docs/adr/ADR-52-security.md#adr-521`; baseline:
      # `docs/adr/ADR-50-foundation.md`. S-03 filesystem sandboxing:
      # `docs/meta/SCRATCHBOARD.md`.
      # The explicit subset mirrors the `network` profile in
      # `5-medinix-core/50-foundation/503-policies.nix` (single source for
      # profile semantics); it stays section-bound here instead of importing
      # the factory so `_2 security` and `_7 maintenance` keep their A9
      # decades. Intentional tightening: UMask 0007, no capabilities, UDS-only.
      # Wiring in `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`.
      systemd.services.oauth2-proxy.serviceConfig.UMask = "0007";
      # Guard against null before the assertions run (eval may force the unit
      # first): never coerce a missing credential path to a string.
      systemd.services.oauth2-proxy.serviceConfig.LoadCredentialEncrypted =
        lib.optional (oa.clientSecretCredential != null) "client-secret:${oa.clientSecretCredential}"
        ++ lib.optional (oa.cookieSecretCredential != null) "cookie-secret:${oa.cookieSecretCredential}";
      # ADR-50 baseline. Deliberately WITHOUT `RestrictNetworkInterfaces`: the
      # proxy must reach the issuer (network + DNS). External isolation is
      # provided by the Unix socket plus 511 as the only WAN face.
      systemd.services.oauth2-proxy.serviceConfig.ProtectSystem = "strict";
      systemd.services.oauth2-proxy.serviceConfig.ProtectHome = true;
      systemd.services.oauth2-proxy.serviceConfig.PrivateTmp = true;
      systemd.services.oauth2-proxy.serviceConfig.NoNewPrivileges = true;
      systemd.services.oauth2-proxy.serviceConfig.CapabilityBoundingSet = [
        ""
      ];
      # UDS ratchet: pure Unix domain socket; every IPv4/IPv6 bind() (TCP and
      # UDP) is forbidden.
      systemd.services.oauth2-proxy.serviceConfig.SocketBindDeny = [ "any" ];
      # S-03: filesystem sandboxing (no FUSE/MergerFS).
      systemd.services.oauth2-proxy.serviceConfig.RestrictFileSystems = [
        "@basic-api"
        "@common-block"
        "@temporary"
        "@anonymous"
      ];
    })

    # _7 maintenance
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
