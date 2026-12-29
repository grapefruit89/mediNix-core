# ---
# id: "pocket-id"
# kind: module
# num: 512
# title: "Pocket ID — self-hosted OIDC IdP (native systemd)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns", "defense-in-depth", "design-by-contract"]
# upstream: "github:pocket-id/pocket-id"
# changelog: "https://github.com/pocket-id/pocket-id/releases"
# version_source: "nixpkgs"
# provides: ["pocket-id"]
# requires: ["ingress-access", "framework", "service-factory"]
# package: "pocket-id"
# ---
# 51-access/512-pocket-id.nix — Pocket ID OIDC IdP
# ADR-51: Pocket ID is the OIDC provider (512, UDS /run/pocket-id/pocket-id.sock,
# UID 5120).
#
# Contract with 511:
#   512 provides: process + Unix socket + manifest entry (accessGroup).
#   511 provides: TLS, templates, forward_auth, abort, .lan, catch-all.
#   512 never writes services.caddy.* / Caddyfiles / ACME / DNS.
#
# Activation is explicit:
#   medinix.pocketId.enable = true
# Silent "forward-auth => start Pocket-ID" is gone. It collided with 511:
#   forward-auth is legal with an external auth proxy and Pocket-ID off.
# Local IdP path: pocketId.enable = true, forwardAuthUpstream empty
#   → 511 renders NO forward_auth at all (there is no local proxy). Pocket-ID
#     is an OIDC OP and has NO forward-auth endpoint, so it can never be the
#     upstream — 511 asserts exactly that.
# External path: authProxyPresent + non-empty forwardAuthUpstream (517)
#   → 512 stays off unless explicitly enabled.
#
# Exposure (browser vs. Caddy):
#   Caddy forward_auth talks to the auth proxy, never to Pocket-ID itself:
#   517 oauth2-proxy on /run/oauth2-proxy/oauth2-proxy.sock.
#   The login UI / OIDC redirect needs a hostname the *browser* can reach.
#   Default accessGroup=idp: HTTPS on the wildcard, no forward_auth (deadlock),
#   no CIDR abort. Override via medinix.ingress.vhosts."pocket-id".accessGroup:
#     "idp"      — WAN login (default, mkDefault)
#     "internal" — only trustedCidrs
#     "none"     — no vhost at all (IdP unreachable in the browser; Pocket-ID
#                  is not a forward_auth upstream, 511 talks only to 517)
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md`
#   ADR-52 security:  `docs/adr/ADR-52-security.md#adr-521`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   Caddy (511):      `5-medinix-core/51-access/511-caddy.nix#_1-access`
#   Auth proxy (517): `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`
#   UPG derivation:   `5-medinix-core/50-foundation/501-decimal-engine.nix`
#   Access resolver:  `5-medinix-core/lib/ingress-access.nix`
#   Service factory:  `5-medinix-core/lib/service-factory.nix`
#   Pin tests:        `tools/tests/test_ingress_hardening.py`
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
  meta = config.medinix.manifest.pocket-id;
  sockPath = "/run/pocket-id/pocket-id.sock";
  ia = import ../lib/ingress-access.nix { inherit lib; };

  externalAuth = (cfg.authProxyPresent or false) && ((ing.auth.forwardAuthUpstream or "") != "");

  # Effective exposure of pocket-id. Consumers resolve accessGroup via
  # `5-medinix-core/lib/ingress-access.nix` (vhost override wins, otherwise
  # manifest). The guards below MUST read the same value: a host override
  # `ingress.vhosts."pocket-id".accessGroup = "idp"` with
  # `pocketId.exposure = "internal"` once opened /setup silently to WAN.
  effectiveExposure = ia.accessGroupOf cfg "pocket-id" (config.medinix.manifest."pocket-id" or { });

  # Extract the port from the forward-auth upstream. Comparison must tolerate
  # scheme (`http://`), `localhost`, and trailing slash — an exact string
  # comparison against "127.0.0.1:5120" missed the documented
  # `http://127.0.0.1:5170` form.
  upstreamPort = lib.last (
    lib.splitString ":" (
      lib.removeSuffix "/" (
        lib.removePrefix "https://" (lib.removePrefix "http://" ing.auth.forwardAuthUpstream)
      )
    )
  );
  upstreamIsPocketId =
    lib.hasInfix meta.udsPath ing.auth.forwardAuthUpstream || upstreamPort == toString meta.derivedPort;

  # No implicit enable from auth.mode. Fail-closed, matches 511.
  active = cfg.pocketId.enable;
  # medinix.pocketId.package is optional (null = NixOS module default).
  # Effective package source for manifest version and services.pocket-id.
  effectivePackage = if cfg.pocketId.package != null then cfg.pocketId.package else pkgs.pocket-id;
  encCred = cfg.pocketId.encryptionKeyCredential or null;
  encCredSet = encCred != null && encCred != "";

in
{
  # _0 foundation
  options.medinix.pocketId.exposure = lib.mkOption {
    type = lib.types.enum [
      "idp"
      "internal"
      "none"
    ];
    default = "idp";
    description = ''
      How 511 publishes pocket-id when the service is enabled.

      - idp: public hostname, no forward_auth, no LAN-abort (browser login / OIDC).
      - internal: same hostname, abort outside ingress.trustedCidrs.
      - none: do not register an ingress vhost. Pocket-ID is an OIDC provider
        and not a forward_auth upstream; 511 talks only to 517. Users cannot
        open the IdP via {name}.{domain} or {name}.lan in the browser.

      This option sets the manifest accessGroup of pocket-id (the declared
      default). A host-level ingress.vhosts."pocket-id".accessGroup override
      wins (lib/ingress-access.nix accessGroupOf); guards read the effective
      exposure, not this declared value.
    '';
  };

  # RT-2 (first-run race) — same lock as 552/553, here for the IdP itself:
  # Pocket-ID exposes /setup until the first account exists; the first user
  # becomes admin. Pocket-ID is the IdP behind forward_auth — taking it over
  # means taking over the whole stack, not just one app.
  options.medinix.pocketId.setupCompleted = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Ack that the first Pocket-ID admin (with passkey) has been created.
      Bootstrap order:
        1. exposure = "internal"  (LAN-only, CIDR abort)
        2. open {name}.{domain}/setup in the browser, create admin + passkey
        3. setupCompleted = true
        4. exposure = "idp"
    '';
  };

  # _1 access
  config = lib.mkMerge [
    {
      medinix.manifest.pocket-id = {
        packageVersion = effectivePackage.version;
        enable = active;
        num = (import ../lib/programm-register.nix).numOf "pocket-id";
        unitName = "pocket-id";
        transport = "uds";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = cfg.pocketId.exposure;
        upstreamType = "uds";
        socketPath = sockPath;
        authMode = "idp";
        ui = {
          title = "Pocket ID";
          description = "OIDC Identity Provider";
          icon = "pocket-id";
          group = "Security";
          showOnLanding = effectiveExposure == "idp";
        };
        monitoring = {
          enable = active;
          type = "http";
          healthPath = "/healthz";
          expectedStatus = 204;
        };
        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "OIDC Identity Provider.";
        };
        sources = {
          upstream = "https://pocket-id.org/docs/";
          repo = "https://github.com/pocket-id/pocket-id";
          nixos = "https://search.nixos.org/options?query=services.pocket-id";
        };
      };
    }

    (lib.mkIf (cfg.enable && active) {
      services.pocket-id = {
        enable = true;
        # Option wired (K-10, #225): medinix.pocketId.package is the single
        # package source (null -> nixpkgs default pkgs.pocket-id); manifest
        # packageVersion reads the same effectivePackage.
        package = effectivePackage;
        settings = {
          UNIX_SOCKET = sockPath;
          UNIX_SOCKET_MODE = "0660";
          # K-08 (#225): TRUST_PROXY only because the single client is Caddy
          # over the UDS (no TCP listener, socket 0660 group caddy);
          # X-Forwarded-* cannot be forged by any other client.
          TRUST_PROXY = true;
          # K-04 (#225): v3 callbacks must be https; insecure http callback
          # URLs are explicitly forbidden instead of relying on upstream default.
          ALLOW_INSECURE_CALLBACK_URLS = false;
          ANALYTICS_DISABLED = true;
          VERSION_CHECK_DISABLED = true;
          LOG_JSON = true;
          LOG_QUERY_ARGS = false;
          ALLOW_USER_SIGNUPS = "disabled";
          EMAIL_LOGIN_CODES = "disabled";
          DISABLE_RATE_LIMITING = false;
          ICON_LIBRARY_URL = "disabled";
        }
        // lib.optionalAttrs (cfg.host.domain != null) {
          APP_URL = "https://pocket-id.${cfg.host.domain}";
        };
        user = "pocket-id";
      };
    })

    (lib.mkIf (cfg.enable && active) {
      # Hardening: network profile. UDS-only — Caddy is the only WAN face.
      systemd.services.pocket-id = (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
        name = "pocket-id";
        ownsAccount = false; # Engine owns users.users.pocket-id (UPG)
        inherit (meta) stateDir;
        profile = "network";
        hardeningOnly = true;
        extraConfig = {
          # UMask comes from the upstream module (0077); UNIX_SOCKET_MODE =
          # "0660" exposes the socket to group caddy.
          RestrictNetworkInterfaces = [ "lo" ];
          ReadWritePaths = [ meta.stateDir ];
          Environment = lib.optional encCredSet "ENCRYPTION_KEY_FILE=%d/encryption-key";
          # LoadCredentialEncrypted lives in _2 security; Runtime*/State* in _7.
        };
      };
    })

    (lib.mkIf (cfg.enable && active) {
      systemd.services.pocket-id.after = lib.optional (
        cfg.timeBootstrap.enable && (cfg.baseline.enable || cfg.enable)
      ) "mediNix-time-gate.service";
      systemd.services.pocket-id.wants = lib.optional (
        cfg.timeBootstrap.enable && (cfg.baseline.enable || cfg.enable)
      ) "mediNix-time-gate.service";
    })

    # _2 security
    (lib.mkIf (cfg.enable && active) {
      systemd.services.pocket-id.serviceConfig.LoadCredentialEncrypted =
        lib.optional encCredSet "encryption-key:${encCred}";
    })

    # _7 maintenance
    (lib.mkIf (cfg.enable && active) {
      systemd.services.pocket-id.serviceConfig.RuntimeDirectory = "pocket-id";
      systemd.services.pocket-id.serviceConfig.RuntimeDirectoryMode = "0770";
      systemd.services.pocket-id.serviceConfig.StateDirectoryMode = "0700";
    })

    # _9 guardrails
    (lib.mkIf (cfg.enable && active) {
      assertions = [
        {
          assertion = encCredSet;
          message = ''
            [mediNix/512] pocketId.enable = true requires medinix.pocketId.encryptionKeyCredential.
            Set it to a sealed systemd-creds blob for ENCRYPTION_KEY (ADR-52), e.g.:
              echo -n "$(openssl rand -base64 32)" | sudo systemd-creds encrypt --name=encryption-key --with-key=tpm2+host - /var/lib/medinix/secrets/encryption-key.encrypted
            Pocket-ID v3 refuses to start without ENCRYPTION_KEY; plaintext values in settings/store are forbidden.
          '';
        }
        {
          assertion =
            !(ing.auth.mode == "forward-auth" && externalAuth && cfg.pocketId.enable && upstreamIsPocketId);
          message = ''
            [mediNix] Pocket-ID is enabled and authProxyPresent points forwardAuthUpstream
            (${ing.auth.forwardAuthUpstream}) back at ${meta.udsPath}. Pick one owner:
            local Pocket-ID (no local forward-auth proxy) or an external proxy
            (different upstream port). Scheme/trailing slash are tolerated here.
            Ref: docs/adr/ADR-51-access.md
          '';
        }
        {
          assertion = effectiveExposure == "none" || cfg.host.domain != null;
          message = "[mediNix/512] Pocket ID APP_URL needs medinix.host.domain when exposed (#115/#116).";
        }
        {
          assertion = cfg.pocketId.exposure != "idp" || ing.enable;
          message = ''
            [mediNix] pocketId.exposure = "idp" publishes pocket-id.{domain} through 511,
            but ingress is disabled. Either enable medinix.ingress or set
            pocketId.exposure = "none" (no vhost, IdP unreachable in the browser).
          '';
        }
        {
          # Guard checks effective exposure, not pocketId.exposure: a host
          # override (`ingress.vhosts."pocket-id".accessGroup = "idp"` with
          # `exposure = "internal"`) would otherwise bypass it and leave /setup
          # open to WAN, where the first visitor becomes IdP admin.
          # `isWan` covers public/stream/idp — every WAN class counts here.
          assertion = !(ia.isWan effectiveExposure) || cfg.pocketId.setupCompleted;
          message = ''
            [mediNix] pocket-id is WAN-exposed (effective accessGroup =
            "${effectiveExposure}", declared exposure = "${cfg.pocketId.exposure}"),
            but the first-run /setup page is still OPEN — the first visitor becomes
            the IdP admin, and with it the admin of every forward_auth service.

            Bootstrap: set exposure = "internal" (LAN-only + CIDR abort), create the
            admin + passkey at {name}.{domain}/setup, then set
            pocketId.setupCompleted = true and switch exposure back to "idp".

            Ref: docs/adr/ADR-51-access.md / RT-2 (same guard as 552/553).
          '';
        }
      ];
    })
  ];
}

# Gold standard (ADR-51):
# - Pocket ID is the OIDC IdP; 511 decides if/when a forward_auth upstream
#   exists (Pocket-ID itself is never one)
# - Unix socket /run/pocket-id/pocket-id.sock (UID 5120 as identity); no TCP
#   listener, no TLS/DNS/Caddyfile logic in this file
# - enable is explicit; forward-auth no longer implies a local IdP
# - vhost class idp = deadlock shield; exposure is a declared policy
# - UPG: primary group = pocket-id (UID/GID 5120); media (GID 5000) only as a
#   supplementary group. The engine owns users.users.pocket-id.
