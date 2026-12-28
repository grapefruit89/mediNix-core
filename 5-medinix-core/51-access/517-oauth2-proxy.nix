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
# 51-access/517-oauth2-proxy.nix — Forward-Auth-Bruecke (ADR-51)
#
# Rolle: Caddy (511) fragt diesen Proxy per `forward_auth`, der Proxy fragt das
# IdP (Pocket ID, 512) per OIDC. Kein eigener vhost: 511 reicht `/oauth2/*`
# jedes geschuetzten vhosts hierher durch.
#
# Vertrag mit 511:
#   517 liefert: Prozess auf Unix-Socket `unix:///run/oauth2-proxy/oauth2-proxy.sock`,
#     `authProxyPresent = true` und den Default-Upstream
#     `unix//run/oauth2-proxy/oauth2-proxy.sock`.
#   517 liefert NICHT: TCP-Listener, TLS, vhosts, DNS, Caddyfiles — das bleibt bei 511.
#   (Port 5170 ist nur die abgeleitete Identitaets-/UID-Groesse, kein Listener.)
#
# Secrets sind versiegelt (ADR-52): der Klartext lebt nur im
# Credential-Verzeichnis der Unit (`%d`); der Store sieht nur Pfade.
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
        Forward-Auth-Proxy starten. Wer ihn einschaltet, verdrahtet 511
        mit: `authProxyPresent` wird wahr und
        `ingress.auth.forwardAuthUpstream` defaultet auf
        `unix//run/oauth2-proxy/oauth2-proxy.sock` (ADR-51).
      '';
    };
    oidcIssuerUrl = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "https://id.example.com";
      description = ''
        OIDC-Issuer, den der Browser erreicht (oeffentliche URL des IdP). Muss
        gesetzt sein, wenn `enable` true ist.
      '';
    };
    clientID = lib.mkOption {
      type = lib.types.str;
      default = "mediNix";
      description = ''
        OIDC-Client-ID, die beim Issuer registriert ist.
      '';
    };
    clientSecretCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Pfad zum **versiegelten** Credential (systemd-Credential-Format,
        ADR-52) mit dem OIDC-Client-Secret. Wird als `LoadCredentialEncrypted`
        geladen und ueber `%d/client-secret` gelesen; nie als Klartext.
      '';
    };
    emailDomains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "example.com" ];
      description = ''
        Erlaubte E-Mail-Domains fuer den Login (oauth2-proxy
        `email.domains`). Pflicht bei `enable` (Assertion): kein
        geerbter Upstream-Default und kein stilles "*". Wer bewusst
        jede vom IdP authentifizierte Adresse zulassen will, setzt
        "*" ausdruecklich im Host — dann ist Pocket ID (512) die
        alleinige Zugangsschranke.
      '';
    };
    cookieSecretCredential = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Pfad zum **versiegelten** Credential (ADR-52) mit dem
        Cookie-Signing-Secret (32 Byte). Wird ueber `%d/cookie-secret` gelesen.
      '';
    };
  };

  # _1 access
  # ADR-0000 / UPG: Manifest-Eintrag registrieren. Die Engine (501)
  # leitet daraus automatisch users.users.oauth2-proxy (UID 5170) und
  # users.groups.oauth2-proxy (GID 5170) ab.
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
      description = "Forward-Auth-Brücke";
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
      notes = "Forward-Auth-Proxy für Caddy (511) und Pocket-ID (512).";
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
    # 511 setzt die X-Forwarded-*-Header; ohne reverseProxy verwirft der
    # Proxy sie, ohne setXauthrequest sieht der Dienst keinen Benutzer.
    reverseProxy = true;
    # #212: X-Forwarded-* nur von Loopback vertrauen statt Upstream-
    # Default 0.0.0.0/0 + ::/0. Der Listener ist UDS-only (Socket-
    # Gruppe oauth2-proxy, RuntimeDirectoryMode 0770); Caddy (511)
    # ist der einzige regulaere Peer. Ob oauth2-proxy UDS-Peers als
    # 127.0.0.1 wertet, ist upstream nicht dokumentiert — deshalb
    # bleibt das ein Host-/Live-Beweis (Login-Test), kein Eval-Fakt.
    # Faellt der Login damit aus, ist die Korrektur eine bewusste
    # Erweiterung hier, kein Rueckfall auf den Alles-Trust-Default.
    trustedProxyIP = [
      "127.0.0.1"
      "::1/128"
    ];
    setXauthrequest = true;
    email.domains = oa.emailDomains;
    # #115: Auth-Defaults explizit pinnen statt Upstream-Defaults zu erben.
    # Scope bewusst minimal (OIDC + E-Mail + Profil fuer Remote-Groups);
    # email.domains kommt als Pflicht-Host-Option von oben (#212).
    scope = "openid email profile";
    cookie = {
      secure = true;
      httpOnly = true;
      expire = "168h0m0s";
      name = "_oauth2_proxy";
    };
    # Nutzlast kommt ueber das Credential-Verzeichnis (`%d`). Die
    # nixpkgs-Optionen clientSecretFile/cookie.secretFile bleiben bewusst
    # null: daraus baut das Modul ein UNVERSIEGELTES LoadCredential, das die
    # verschluesselte Datei nur kopieren wuerde.
    # Flacher Key "cookie-secret-file" statt `cookie = { secret-file = ...; }`:
    # das Modul merged extraConfig per flachem // und wuerde sonst den
    # gesamten cookie-Attrset (secure/httponly/expire/name/refresh) ersetzen.
    extraConfig = {
      # #212: PKCE S256 pinnen statt geerbtem Aus-Default. Pocket ID
      # muss PKCE am Client erlauben; Live-Login bleibt Host-Beweis.
      code-challenge-method = "S256";
      client-secret-file = "%d/client-secret";
      "cookie-secret-file" = "%d/cookie-secret";
    };
  };

  # F19: kein manueller Spiegel mehr. Wer 517 einschaltet, hat einen
  # Auth-Proxy, und 511 zeigt automatisch auf ihn - beides mkDefault, der Host
  # kann (z. B. auf einen externen Proxy) ueberschreiben.
  config.medinix.authProxyPresent = lib.mkIf oa.enable (lib.mkDefault true);
  config.medinix.ingress.auth.forwardAuthUpstream = lib.mkIf oa.enable (
    lib.mkDefault "unix/${sockPath}"
  );

  # _2 security
  config.systemd.services.oauth2-proxy.serviceConfig.UMask = lib.mkIf oa.enable "0007";
  config.systemd.services.oauth2-proxy.serviceConfig.LoadCredentialEncrypted = lib.mkIf oa.enable [
    "client-secret:${oa.clientSecretCredential}"
    "cookie-secret:${oa.cookieSecretCredential}"
  ];
  # ADR-50-Baseline. Bewusst OHNE `RestrictNetworkInterfaces`: der Proxy
  # muss den Issuer erreichen koennen (Netz + DNS). Die Abschottung nach
  # aussen macht der Loopback-Listener plus 511 als einziges WAN-Gesicht.
  config.systemd.services.oauth2-proxy.serviceConfig.ProtectSystem = lib.mkIf oa.enable "strict";
  config.systemd.services.oauth2-proxy.serviceConfig.ProtectHome = lib.mkIf oa.enable true;
  config.systemd.services.oauth2-proxy.serviceConfig.PrivateTmp = lib.mkIf oa.enable true;
  config.systemd.services.oauth2-proxy.serviceConfig.NoNewPrivileges = lib.mkIf oa.enable true;
  config.systemd.services.oauth2-proxy.serviceConfig.CapabilityBoundingSet = lib.mkIf oa.enable [
    ""
  ];
  # UDS-Ratsche: Reiner Unix Domain Socket, bind() auf TCP verboten
  config.systemd.services.oauth2-proxy.serviceConfig.SocketBindDeny = lib.mkIf oa.enable [ "any" ];
  # S-03: Dateisystem-Sandboxing (kein FUSE/MergerFS)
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
  config.assertions = lib.mkIf oa.enable [
    {
      assertion = oa.oidcIssuerUrl != "";
      message = ''
        [mediNix/517] oauth2Proxy.enable = true, aber oidcIssuerUrl fehlt.
        Was: Der Auth-Proxy hat keinen OIDC-Issuer.
        Warum: Der Browser wird zum Issuer umgeleitet; ohne URL kein Login -
          also auch kein forward_auth fuer die geschuetzten Dienste.
        Wie: medinix.oauth2Proxy.oidcIssuerUrl = "https://<idp-host>" setzen.
      '';
    }
    {
      assertion = oa.emailDomains != [ ];
      message = ''
        [mediNix/517] oauth2Proxy.enable = true, aber emailDomains ist leer.
        Was: oauth2-proxy haette keinen gepinnten email.domains-Wert.
        Warum: Der Upstream-Default darf nicht still entscheiden, wer
          hereinkommt (Rest aus #115/#212).
        Wie: medinix.oauth2Proxy.emailDomains = [ "<domain>" ] setzen,
          oder bewusst [ "*" ] wenn nur Pocket ID die Schranke ist.
      '';
    }
    {
      assertion = oa.clientSecretCredential != null && oa.cookieSecretCredential != null;
      message = ''
        [mediNix/517] oauth2Proxy.enable = true, aber die versiegelten
        Credential-Pfade fehlen.
        Was: clientSecretCredential und cookieSecretCredential muessen gesetzt sein.
        Warum: Secrets kommen nur versiegelt herein (ADR-52) - kein Klartext im
          Store und kein stiller Fallback auf ein leeres Secret.
        Wie: beide Optionen auf die vom Host erzeugten, versiegelten
          Credential-Dateien zeigen lassen.
      '';
    }
  ];
}
