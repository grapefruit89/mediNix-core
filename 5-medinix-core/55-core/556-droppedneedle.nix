# ---
# id: "droppedneedle"
# kind: module
# num: 556
# title: "DroppedNeedle — Music Requests & Library"
# status: active
# anchors: ["least-privilege", "separation-of-concerns"]
# upstream: "github:DroppedNeedle/DroppedNeedle"
# changelog: "https://github.com/DroppedNeedle/DroppedNeedle/releases"
# version_source: "github-release"
# provides: ["droppedneedle"]
# ---
# 55-core/556-droppedneedle.nix — Anfrage-Portal fuer Musik, Paar zu
# Navidrome (553). SQLite im StateDir, keine externe Datenbank. Dendritische
# Struktur: ein Programm, eine Datei.
#
# ╔══════════════════════════════════════════════════════════════════════════╗
# ║  OIDC-FAKT — NIEMALS WIEDER ALS „KEIN OIDC / EIGENES LOGIN“ ABTUN!        ║
# ║  DroppedNeedle hat NATIVES OIDC und ist Pocket-ID-faehig.                ║
# ║  Upstream-Beleg (Doku, Stand v3.2.0):                                    ║
# ║    docs/accounts-and-sign-in.md: „Any OpenID Connect provider works      ║
# ║    (Authelia, Keycloak, Authentik, Pocket ID, and others)“               ║
# ║    docs/configuration.md: Settings > Sign-in and access > Single sign-on ║
# ║    Redirect URI: https://<host>/api/v3/auth/oidc/callback                ║
# ║  AUTH-KETTE Stufe 1: accessGroup = "stream" (App macht Pocket-ID-OIDC    ║
# ║  selbst, KEIN Caddy-forward_auth, KEIN allowUnauthenticated).            ║
# ║  Nur 554 Seerr (Stufe 4) hat kein OIDC — gilt NICHT fuer 556!            ║
# ╚══════════════════════════════════════════════════════════════════════════╝
{
  config,
  lib,
  ...
}:
let
  cfg = config.medinix.droppedneedle;
  svc = config.medinix;
  ia = import ../lib/ingress-access.nix { inherit lib; };
  meta = config.medinix.manifest.droppedneedle;

  inherit (meta) port stateDir ip;
  profiles = import ../50-foundation/503-policies.nix { inherit lib; };
  memoryPolicy = import ../50-foundation/503-policies.nix { inherit lib; };
  creds = import ../lib/creds.nix { inherit lib; };

  inherit (cfg) package;

  # Effektive Exposure: Vhost-Override gewinnt, LAN-only-Bootstrap loest den
  # WAN-Guard nicht aus.
  exposedWan = ia.isWan (ia.accessGroupOf svc "droppedneedle" meta);

  droppedneedleMusicDir =
    if cfg.musicDir != null then cfg.musicDir else "${svc.storage.mediaRoot}/music";
in
{
  # _0 foundation
  options.medinix.droppedneedle = {
    enable = lib.mkEnableOption "DroppedNeedle music request portal";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Pflicht, sobald `enable = true`: das Flake-Paket
        `packages.<system>.droppedneedle` (aus `packages/droppedneedle`).
        Es gibt keinen nixpkgs-Default — das Paket wird aus dem Upstream
        gebaut. Der Host reicht es herein:
        `medinix.droppedneedle.package = inputs.mediNix-core.packages.<system>.droppedneedle;`
      '';
    };

    musicDir = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionaler Pfad zur Musikbibliothek (read-only eingehaengt). null =
        `${svc.storage.mediaRoot}/music` wie bei Navidrome.
      '';
    };

    allowPasswordLogin = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Lokale Benutzer/Passwort-Anmeldung (`ALLOW_PASSWORD_LOGIN`). Default
        false: Anmeldung nur ueber Pocket ID (OIDC). Break-glass: true setzen
        und neu starten, wenn der IdP nicht erreichbar ist oder ein
        Recovery-Code genutzt wird (Upstream: docs/configuration.md).
        Der First-Admin-Setup unter /setup funktioniert auch bei false.
      '';
    };

    setupCompleted = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Explizite Bestaetigung, dass Setup UND Pocket-ID-OIDC in DroppedNeedle
        abgeschlossen und geprueft sind. Solange false, darf der WAN-Vhost
        (stream/public/idp) nicht gerendert werden. Prozedur: Bootstrap per
        `ingress.vhosts."droppedneedle".accessGroup = "internal"` (LAN-only),
        Pocket-ID-Client anlegen (Redirect URI
        `https://droppedneedle.<domain>/api/v3/auth/oidc/callback`), in
        DroppedNeedle Settings > Sign-in and access > Single sign-on Issuer,
        Client-ID/Secret und Redirect URI eintragen, Test klicken, SSO
        aktivieren, Login testen, danach setupCompleted = true und stream oeffnen.
      '';
    };
  };

  options.medinix.ports.droppedneedle = lib.mkOption {
    type = lib.types.port;
    default =
      ((import ../lib/framework.nix { inherit lib; }).deriveIdentity "droppedneedle" (
        (import ../lib/programm-register.nix).numOf "droppedneedle"
      )).derivedPort;
    description = "Port für droppedneedle (Num × 10, ADR-50).";
  };

  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.droppedneedle.serviceConfig.User = "droppedneedle";
      systemd.services.droppedneedle.serviceConfig.SocketBindAllow = [ "ipv4:tcp:${toString port}" ];
      systemd.services.droppedneedle.serviceConfig.InaccessiblePaths = [ "-${creds.storeDir}" ];
    })

    # _5 core
    # ── 1. SERVICE-MANIFEST (Top-Level: Immer im Katalog, SSoT) ─────────────
    {
      medinix.manifest.droppedneedle = {
        packageVersion = if cfg.package != null then cfg.package.version or null else null;
        inherit (cfg) enable;
        num = (import ../lib/programm-register.nix).numOf "droppedneedle";
        unitName = "droppedneedle";
        transport = "tcp";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        # ╔══ OIDC-FAKT (siehe Modulkopf): DroppedNeedle hat natives OIDC. ══╗
        # ║ accessGroup = "stream" = WAN ohne Caddy-forward_auth, weil die  ║
        # ║ App selbst per Pocket ID (OIDC) authentifiziert.                ║
        # ║ NIEMALS public+allowUnauthenticated wie Seerr (554) setzen!     ║
        # ╚═════════════════════════════════════════════════════════════════╝
        accessGroup = "stream";
        pocketIdGroupRestricted = false;
        pocketIdGroups = [ ];
        authMode = "oidc-native";
        needsSharedGroup = true; # liest Bibliothek (BindReadOnlyPaths), D5

        ui = {
          title = "DroppedNeedle";
          description = "Musik-Anfragen & Bibliothek";
          icon = "droppedneedle";
          group = "Media";
        };

        monitoring = {
          inherit (cfg) enable;
          type = "http";
          healthPath = "/health";
          expectedStatus = 200;
        };

        ops = {
          priority = "medium";
          ramBudget = "1G";
          notes = "Musik-Request-Portal (Rust/Axum, SQLite).";
        };

        sources = {
          upstream = "https://github.com/DroppedNeedle/DroppedNeedle/tree/main/docs";
          repo = "https://github.com/DroppedNeedle/DroppedNeedle";
          nixos = "https://github.com/DroppedNeedle/DroppedNeedle";
        };
      };
    }

    # ── 2. RUNTIME & SYSTEMD (Nur aktiv wenn cfg.enable = true) ─────────────
    (lib.mkIf cfg.enable {
      systemd.services.droppedneedle = {
        description = "DroppedNeedle music request portal";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        onFailure = [ "alert-ntfy@%p.service" ];
        serviceConfig = lib.mkMerge [
          profiles.network
          (memoryPolicy.droppedneedle or { })
          {
            # Paket installiert nach $out/bin/droppedneedle; FFmpeg haengt im
            # Wrapper-PATH (packages/droppedneedle, postInstall).
            ExecStart = lib.getExe package;
            # systemd 262 erzwingt SocketBindAllow auch beim bind() (S-94).
            ReadWritePaths = [ stateDir ];
            BindReadOnlyPaths = [ droppedneedleMusicDir ];
          }
        ];
        environment = {
          PORT = toString port;
          # Backend bindet strikt an seine abgeleitete Loopback-Adresse (AGENTS.md §4).
          BIND_HOST = ip;
          ROOT_APP_DIR = stateDir;
          CONFIG_DIR = "${stateDir}/config";
          DROPPEDNEEDLE_STATIC_DIR = "${package}/share/droppedneedle/static";
          LOG_FORMAT = "json";
          # Caddy laeuft auf Loopback; nur dessen X-Forwarded-* sind vertrauens-
          # wuerdig (Upstream: docs/reverse-proxy-and-security.md).
          TRUSTED_PROXY_IPS = "127.0.0.1,::1";
          # Pocket ID ist der einzige regulaere Login (OIDC); lokales Passwort
          # nur als Break-glass ueber allowPasswordLogin = true.
          ALLOW_PASSWORD_LOGIN = if cfg.allowPasswordLogin then "true" else "false";
        };
      };
    })

    # _7 maintenance
    (lib.mkIf cfg.enable {
      systemd.tmpfiles.rules = [
        "d '${stateDir}' 0750 droppedneedle droppedneedle -"
      ];
    })

    # _9 guardrails
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion =
            !(meta.allowUnauthenticated or false)
            && (config.medinix.ingress.vhosts.droppedneedle.allowUnauthenticated or null) != true;
          message = ''
            [mediNix/556-droppedneedle] DroppedNeedle darf NICHT
            allowUnauthenticated sein: Die App hat natives OIDC gegen Pocket ID
            (Settings > Sign-in and access > Single sign-on, Callback
            /api/v3/auth/oidc/callback, Dokumentation nennt Pocket ID explizit).
            accessGroup = "stream" + App-OIDC ist der richtige Weg; die
            Seerr-Ausnahme (554, kein OIDC) gilt nicht hier.
          '';
        }
        {
          assertion = !exposedWan || cfg.setupCompleted;
          message = ''
            [mediNix/556-droppedneedle] DroppedNeedle ist WAN-exponiert (stream)
            und der Setup-/OIDC-Abschluss ist nicht bestaetigt. Ohne Pocket-ID-
            OIDC ist die App nicht hinter dem IdP; der erste Account unter
            /setup wird Admin.
            Fix: vhost waehrend Bootstrap auf accessGroup = "internal"
            (LAN-only), in DroppedNeedle unter Settings > Sign-in and access >
            Single sign-on die Pocket-ID-Werte eintragen (Issuer z. B.
            https://pocketid.<domain>, Redirect URI
            https://droppedneedle.<domain>/api/v3/auth/oidc/callback, Scopes
            openid email profile groups), Test + SSO aktivieren, danach
            setupCompleted = true und stream oeffnen.
          '';
        }
        {
          assertion = cfg.package != null;
          message = ''
            [mediNix/556-droppedneedle] enable = true, aber kein Paket gesetzt.
            DroppedNeedle ist nicht in nixpkgs; reiche die Repo-Derivation herein:
            medinix.droppedneedle.package = inputs.mediNix-core.packages.<system>.droppedneedle;
          '';
        }
      ];
    })
  ];
}
