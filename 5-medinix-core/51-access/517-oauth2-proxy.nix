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
# Secrets are sealed (ADR-52): plaintext lives only in the unit's credential
# directory (`%d`); the Nix store only sees paths.
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md`
#   ADR-52 security:  `docs/adr/ADR-52-security.md`
#   Semantic anchors: `defense-in-depth`, `least-privilege`,
#     `separation-of-concerns`, `deep-modules`
#     (definitions: `docs/anchors/<id>.md`; vocabulary: `tools/gesetz/anchors.json`)
#   Tests: `tools/tests/test_ingress_hardening.py` (`test_oauth_pins`)
#
# Sections (nano routing, Issue #229):
#   `_0 foundation`  public options and defaults
#   `_1 access`      manifest entry, oauth2-proxy service, 511 wiring
#   `_2 security`    unit hardening and sealed credentials
#   `_7 maintenance` runtime and state directories
#   `_9 guardrails`  fail-closed assertions
{
  config,
  lib,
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
        `unix//run/oauth2-proxy/oauth2-proxy.sock` (ADR-51).
      '';
    };
    oidcIssuerUrl = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "https://id.example.com";
      description = ''
        OIDC issuer reachable by the browser (public URL of the IdP). Must be
        set when `enable` is true.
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
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to the **sealed** credential (systemd credential format, ADR-52)
        containing the OIDC client secret. Loaded via `LoadCredentialEncrypted`
        and read from `%d/client-secret`; never plaintext.
      '';
    };
    emailDomains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "example.com" ];
      description = ''
        Allowed email domains for login (oauth2-proxy `email.domains`).
        Required when `enable` is true (assertion): no inherited upstream
        default and no silent "*". To deliberately allow every address
        authenticated by the IdP, set "*" explicitly on the host — then
        Pocket ID (512) is the sole access gate.
      '';
    };
    cookieSecretCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to the **sealed** credential (ADR-52) containing the cookie
        signing secret (32 bytes). Read from `%d/cookie-secret`.
      '';
    };
  };

  # _1 access
  # ADR-0000 / UPG: register the manifest entry. The engine (501) derives
  # users.users.oauth2-proxy (UID 5170) and users.groups.oauth2-proxy (GID 5170).
  # Wiring contract: `docs/adr/ADR-51-access.md`; Caddy side:
  # `5-medinix-core/51-access/511-caddy.nix`.
  config.medinix.manifest.oauth2-proxy = lib.mkIf oa.enable {
    packageVersion = config.services.oauth2-proxy.package.version;
    inherit (oa) enable;
    num = (import ../lib/programm-register.nix).numOf "oauth2-proxy";
    unitName = "oauth2-proxy";
    transport = "uds";
    stateMode = "stateful";
    realization = "module";
    hardeningProfile = "network";
    accessGroup = "none";
    upstreamType = "uds";
    socketPath = sockPath;
    hasDaemon = true;
    role = "auth-proxy";
    ui = {
      title = "OAuth2-Proxy";
      description = "Forward-auth bridge";
      icon = "oauth2-proxy";
      group = "Security";
      showOnLanding = false;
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

  config.services.oauth2-proxy = lib.mkIf oa.enable {
    enable = true;
    provider = "oidc";
    inherit (oa) clientID oidcIssuerUrl;
    httpAddress = "unix://${sockPath}";
    # 511 sets the X-Forwarded-* headers; without reverseProxy the proxy
    # discards them, and without setXauthrequest the backend sees no user.
    reverseProxy = true;
    # #212: trust X-Forwarded-* only from loopback instead of the upstream
    # default 0.0.0.0/0 + ::/0. The listener is UDS-only (socket group
    # oauth2-proxy, RuntimeDirectoryMode 0770); Caddy (511) is the only
    # regular peer. Whether oauth2-proxy treats UDS peers as 127.0.0.1 is not
    # documented upstream — therefore this remains a host/live check (login
    # test), not an eval fact. If login fails, the fix is a deliberate
    # extension here, never a fallback to the trust-all default.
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
    # Flat key "cookie-secret-file" instead of `cookie = { secret-file = ...; }`:
    # the module merges extraConfig with flat `//` and would otherwise replace
    # the entire cookie attrset (secure/httponly/expire/name/refresh).
    extraConfig = {
      # #212: pin PKCE S256 instead of inheriting the off default. Pocket ID
      # must allow PKCE for the client; live login remains a host proof.
      code-challenge-method = "S256";
      client-secret-file = "%d/client-secret";
      "cookie-secret-file" = "%d/cookie-secret";
    };
  };

  # F19: no manual mirror anymore. Whoever enables 517 has an auth proxy,
  # and 511 points to it automatically — both are mkDefault, so the host can
  # override (e.g. to an external proxy).
  config.medinix.authProxyPresent = lib.mkIf oa.enable (lib.mkDefault true);
  config.medinix.ingress.auth.forwardAuthUpstream = lib.mkIf oa.enable (
    lib.mkDefault "unix/${sockPath}"
  );

  # _2 security
  # Threat model and secret handling: `docs/adr/ADR-52-security.md`.
  # Semantic anchors: `docs/anchors/defense-in-depth.md`,
  # `docs/anchors/least-privilege.md`.
  config.systemd.services.oauth2-proxy.serviceConfig.UMask = lib.mkIf oa.enable "0007";
  config.systemd.services.oauth2-proxy.serviceConfig.LoadCredentialEncrypted = lib.mkIf oa.enable [
    "client-secret:${oa.clientSecretCredential}"
    "cookie-secret:${oa.cookieSecretCredential}"
  ];
  # ADR-50 baseline. Deliberately WITHOUT `RestrictNetworkInterfaces`: the
  # proxy must reach the issuer (network + DNS). External isolation is
  # provided by the loopback listener plus 511 as the only WAN face.
  config.systemd.services.oauth2-proxy.serviceConfig.ProtectSystem = lib.mkIf oa.enable "strict";
  config.systemd.services.oauth2-proxy.serviceConfig.ProtectHome = lib.mkIf oa.enable true;
  config.systemd.services.oauth2-proxy.serviceConfig.PrivateTmp = lib.mkIf oa.enable true;
  config.systemd.services.oauth2-proxy.serviceConfig.NoNewPrivileges = lib.mkIf oa.enable true;
  config.systemd.services.oauth2-proxy.serviceConfig.CapabilityBoundingSet = lib.mkIf oa.enable [
    ""
  ];
  # UDS ratchet: pure Unix domain socket, bind() to TCP forbidden.
  config.systemd.services.oauth2-proxy.serviceConfig.SocketBindDeny = lib.mkIf oa.enable [ "any" ];
  # S-03: filesystem sandboxing (no FUSE/MergerFS).
  config.systemd.services.oauth2-proxy.serviceConfig.RestrictFileSystems = lib.mkIf oa.enable [
    "@basic-api"
    "@common-block"
    "@temporary"
    "@anonymous"
  ];

  # _7 maintenance
  config.systemd.services.oauth2-proxy.serviceConfig.RuntimeDirectory =
    lib.mkIf oa.enable "oauth2-proxy";
  config.systemd.services.oauth2-proxy.serviceConfig.RuntimeDirectoryMode = lib.mkIf oa.enable "0770";
  config.systemd.services.oauth2-proxy.serviceConfig.StateDirectory =
    lib.mkIf oa.enable "oauth2-proxy";
  config.systemd.services.oauth2-proxy.serviceConfig.StateDirectoryMode = lib.mkIf oa.enable "0700";

  # _9 guardrails
  # Fail-closed contract checks (assertions fail the evaluation on misconfig).
  # Semantic anchor: `docs/anchors/defense-in-depth.md`.
  config.assertions = lib.mkIf oa.enable [
    {
      assertion = oa.oidcIssuerUrl != "";
      message = ''
        [mediNix/517] oauth2Proxy.enable = true, but oidcIssuerUrl is missing.
        What: the auth proxy has no OIDC issuer.
        Why: the browser is redirected to the issuer; without a URL there is no
          login, and therefore no forward_auth for protected services.
        How: set medinix.oauth2Proxy.oidcIssuerUrl = "https://<idp-host>".
      '';
    }
    {
      assertion = oa.emailDomains != [ ];
      message = ''
        [mediNix/517] oauth2Proxy.enable = true, but emailDomains is empty.
        What: oauth2-proxy would have no pinned email.domains value.
        Why: the upstream default must not silently decide who gets in
          (remaining item from #115/#212).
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
        Why: secrets only enter in sealed form (ADR-52) — no plaintext in the
          store and no silent fallback to an empty secret.
        How: point both options at the host-generated sealed credential files.
      '';
    }
  ];
}
