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
# ADR-51: Pocket ID = OIDC Provider (512, UDS /run/pocket-id/pocket-id.sock, UID 5120).
#
# Contract with 511 (ADR-5110 / master plan 2026-09-01):
#   512 delivers: process + Unix-Socket + Manifest-Eintrag (accessGroup).
#   511 delivers: TLS, templates, forward_auth, abort, .lan, catch-all.
#   512 never writes services.caddy.* / Caddyfiles / ACME / DNS.
#
# Activation is explicit:
#   medinix.pocketId.enable = true
# Silent "forward-auth => start Pocket-ID" is gone. That collided with 511:
#   forward-auth is legal with an external auth proxy and Pocket-ID off.
# Local IdP path: pocketId.enable = true, forwardAuthUpstream empty
#   → 511 renders NO forward_auth at all (there is no local proxy). Pocket-ID is
#     an OIDC OP and has NO forward-auth endpoint, so it can never be the
#     upstream — 511 asserts exactly that. (This comment claimed
#     "511 targets 127.0.0.1:<pocket-id-port>" until 2026-10-17.)
# External path: authProxyPresent + non-empty forwardAuthUpstream (517, port 5170)
#   → 512 stays off unless explicitly enabled.
#
# Exposure (browser vs. Caddy):
#   Caddy forward_auth talks to the AUTH PROXY, never to Pocket-ID itself:
#   517 oauth2-proxy on Unix-Socket /run/oauth2-proxy/oauth2-proxy.sock (5120 is
#   Pocket-ID's own UID/identitaetswert, kein TCP-Port).
#   The login UI / OIDC redirect needs a hostname the *browser* can reach.
#   Default accessGroup=idp: HTTPS on the wildcard, no forward_auth (deadlock),
#   no CIDR abort. Override via medinix.ingress.vhosts."pocket-id".accessGroup:
#     "idp"      — WAN login (default, mkDefault)
#     "internal" — only trustedCidrs
#     "none"     — no vhost at all (IdP im Browser nicht erreichbar; Pocket-ID
#                  ist kein forward_auth-Upstream, 511 spricht nur mit 517)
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

  # Effektive Exposure von pocket-id. 511/513/515/518 loesen die Zugriffsgruppe
  # ueber lib/ingress-access.nix auf (Vhost-Override gewinnt, sonst Manifest).
  # Die Guards unten MUESSEN dieselbe Groesse lesen: vorher prueften sie
  # `pocketId.exposure` (die deklarierte Policy) — ein Host-Override
  # `ingress.vhosts."pocket-id".accessGroup = "idp"` bei
  # `pocketId.exposure = "internal"` oeffnete /setup damit still im WAN.
  # Ref: Review 2026-10-17, Finding 2.
  effectiveExposure = ia.accessGroupOf cfg "pocket-id" (config.medinix.manifest."pocket-id" or { });

  # Port aus dem forward-auth-Upstream ziehen. Der Vergleich muss Schema
  # (`http://`), `localhost` und Trailing-Slash tolerieren — vorher stand hier
  # ein exakter String-Vergleich gegen "127.0.0.1:5120", und genau das
  # dokumentierte Format (http://127.0.0.1:5170, 510-ingress-SERVICE.md) kam
  # daran vorbei. Ref: Review 2026-10-17, Finding 3.
  upstreamPort = lib.last (
    lib.splitString ":" (
      lib.removeSuffix "/" (
        lib.removePrefix "https://" (lib.removePrefix "http://" ing.auth.forwardAuthUpstream)
      )
    )
  );
  upstreamIsPocketId =
    lib.hasInfix meta.udsPath ing.auth.forwardAuthUpstream || upstreamPort == toString meta.derivedPort;

  # No more implicit enable from auth.mode. Fail-closed, matches 511.
  active = cfg.pocketId.enable;
  # medinix.pocketId.package ist optional (null = NixOS-Modul-Default).
  # Effective Paketquelle fuer Manifest-Version und services.pocket-id.
  effectivePackage = if cfg.pocketId.package != null then cfg.pocketId.package else pkgs.pocket-id;
  encCred = cfg.pocketId.encryptionKeyCredential or null;
  encCredSet = encCred != null && encCred != "";

in
{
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
      - none: do not register an ingress vhost. Pocket-ID ist ein OIDC-Provider
        und kein forward_auth-Upstream; 511 spricht nur mit 517. Nutzer koennen
        das IdP nicht ueber {name}.{domain} oder {name}.lan im Browser oeffnen.

      This option sets the manifest accessGroup of pocket-id (the declared
      default). A host-level ingress.vhosts."pocket-id".accessGroup override
      wins (lib/ingress-access.nix accessGroupOf); guards read the effective
      exposure, not this declared value.
    '';
  };

  # RT-2 (first-run race) — dieselbe Sperre wie 552/553, hier fuer den IdP
  # selbst: Pocket-ID oeffnet /setup, BIS der erste Account existiert; der
  # erste angelegte Nutzer wird Admin (First-Admin-Verhalten, Upstream-Doku
  # "Initial Setup"). Pocket-ID ist der IdP hinter forward_auth — eine
  # Uebernahme ist damit eine Uebernahme des ganzen Stacks, nicht nur einer App.
  options.medinix.pocketId.setupCompleted = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Ack, dass der erste Pocket-ID-Admin (mit Passkey) angelegt ist.
      Bootstrap-Reihenfolge:
        1. exposure = "internal"  (LAN-only, CIDR-Abort)
        2. {name}.{domain}/setup im Browser oeffnen, Admin + Passkey anlegen
        3. setupCompleted = true
        4. exposure = "idp"
    '';
  };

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
            Ref: ADR-51 / 51-access contracts.authentication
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
            pocketId.exposure = "none" (kein vhost, IdP browser-unerreichbar).
          '';
        }
        {
          # Der Guard prueft die WIRKSAME Exposure (`effectiveExposure`), nicht
          # `pocketId.exposure`. Vorher umging ein Host-Override
          # (`ingress.vhosts."pocket-id".accessGroup = "idp"` bei
          # `exposure = "internal"`) den Guard vollstaendig: /setup war im WAN
          # offen, der erste Besucher wurde IdP-Admin.
          # `isWan` deckt public/stream/idp — jede WAN-Klasse zaehlt hier.
          # Ref: Review 2026-10-17, Finding 2.
          assertion = !(ia.isWan effectiveExposure) || cfg.pocketId.setupCompleted;
          message = ''
            [mediNix] pocket-id is WAN-exposed (effective accessGroup =
            "${effectiveExposure}", declared exposure = "${cfg.pocketId.exposure}"),
            but the first-run /setup page is still OPEN — the first visitor becomes
            the IdP admin, and with it the admin of every forward_auth service.

            Bootstrap: set exposure = "internal" (LAN-only + CIDR abort), create the
            admin + passkey at {name}.{domain}/setup, then set
            pocketId.setupCompleted = true and switch exposure back to "idp".

            Ref: ADR-51 / RT-2 (same guard as 552/553).
          '';
        }
      ];

      services.pocket-id = {
        enable = true;
        # Option verdrahtet (K-10, #225): medinix.pocketId.package ist die
        # eine Paketquelle (null -> nixpkgs-Default pkgs.pocket-id); Manifest-
        # packageVersion liest dieselbe effectivePackage.
        package = effectivePackage;
        settings = {
          UNIX_SOCKET = sockPath;
          UNIX_SOCKET_MODE = "0660";
          # K-08 (#225): TRUST_PROXY nur, weil der einzige Client Caddy ueber
          # den UDS ist (kein TCP-Listener, Socket 0660 Gruppe caddy);
          # X-Forwarded-* kann damit kein fremder Client faelschen.
          TRUST_PROXY = true;
          # K-04 (#225): v3-Callbacks muessen https sein; unsichere
          # http-Callback-URLs explizit verboten statt Upstream-Default.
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

      # Hardening: network profile. Loopback-only — Caddy is the only WAN face.
      systemd.services.pocket-id = (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
        name = "pocket-id";
        ownsAccount = false; # users.users.pocket-id besitzt die Engine (UPG)
        inherit (meta) stateDir;
        profile = "network";
        hardeningOnly = true;
        extraConfig = {
          RuntimeDirectory = "pocket-id";
          RuntimeDirectoryMode = "0770";
          # UMask kommt vom Upstream-Modul (0077) - Dateien bleiben streng.
          # Den Socket gibt UNIX_SOCKET_MODE = "0660" fuer Gruppe caddy frei.
          StateDirectoryMode = "0700";
          RestrictNetworkInterfaces = [ "lo" ];
          ReadWritePaths = [ meta.stateDir ];
          LoadCredentialEncrypted = lib.optional encCredSet "encryption-key:${encCred}";
          Environment = lib.optional encCredSet "ENCRYPTION_KEY_FILE=%d/encryption-key";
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
  ];
}

# Gold-Standard (ADR-51):
# - Pocket ID is the OIDC IdP; 511 decides if/when a forward_auth upstream exists
#   (Pocket-ID itself is never one)
# - Unix-Socket /run/pocket-id/pocket-id.sock (UID 5120 als Identitaet);
#   kein TCP-Listener, keine TLS/DNS/Caddyfile-Logik in dieser Datei
# - enable is explicit; forward-auth no longer implies a local IdP
# - vhost class idp = deadlock shield; exposure is a declared policy
# - UPG: Primaergruppe = pocket-id (UID/GID 5120); media (GID 5000) nur als
#   supplementary group. users.users.pocket-id besitzt die Engine.
