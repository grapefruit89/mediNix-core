# ---
# id: "ingress-guardrails"
# kind: module
# num: 519
# title: "Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch)"
# status: "active"
# anchors: ["poka-yoke", "design-by-contract", "defense-in-depth", "least-privilege"]
# upstream: "intern"
# provides: ["ingress-guardrails"]
# requires: ["caddy"]
# ---
# Local invariants of the ingress domain — the `_9` anchor at domain level.
#
# Philosophy: the edge has ONE engine (Caddy), ONE edge-bouncer and ONE
# packet filter (nftables). Generic "standard" stacks (nginx, apache,
# iptables) are treated as legacy here.
#
# RT-3 (2026-10-15 aufgeloest): 516 CrowdSec existiert jetzt (Engine liest die
# Caddy-Access-Logs aus dem journald, Bouncer setzt Bans in nftables). Damit ist
# fail2ban Legacy: EIN Edge-Bouncer pro Rand (ADR-51).
#
# These are build-time ASSERTIONS, not a bash gate. Each one carries its reason
# AND how to silence it — nobody should ever be stuck:
#   allow one name:   medinix.ingress.guardrails.allow = [ "nginx" ];
#   disable all:      medinix.ingress.guardrails.enable = false;
{ config, lib, ... }:

let
  cfg = config.medinix;
  g = cfg.ingress.guardrails;
  ia = import ../lib/ingress-access.nix { inherit lib; };

  # Generic "standard" stacks we consider legacy on this edge.
  # name -> { enabled, why, instead }
  legacy = {
    nginx = {
      enabled = config.services.nginx.enable or false;
      why = "Caddy is the single ingress engine (ADR-51); a second proxy is redundant.";
      instead = "Caddy (511)";
    };
    httpd = {
      enabled = config.services.httpd.enable or false;
      why = "Caddy is the single ingress engine (ADR-51); Apache/httpd is redundant here.";
      instead = "Caddy (511)";
    };
    iptables = {
      # Vorher: `config.networking.useIPTables or false`. Diese Option existiert
      # in nixpkgs nicht (geprueft via search.nixos.org, unstable) — das `or`
      # machte die Assertion damit dauerhaft wahr und den Guard wirkungslos.
      # Jetzt auf die echte Groesse gestuetzt, aber NUR wenn mediNix die
      # Firewall fuehrt: im Modus "external" bleibt die Host-Firewall beim Host,
      # dort ist ein iptables-Backend legitim (kein Fehlalarm).
      # Ref: Review 2026-10-17, Finding 21.
      enabled =
        (config.medinix.hostIntegration.firewall or "managed") == "managed"
        && config.networking.firewall.backend == "iptables";
      why = "The stack filters packets with nftables natively (ADR-52).";
      instead = "nftables";
    };
    fail2ban = {
      enabled = config.services.fail2ban.enable or false;
      why = "CrowdSec (516) is the single edge bouncer; a second ban engine duplicates state.";
      instead = "CrowdSec (516)";
    };
  };
  legacyAssertions = lib.mapAttrsToList (n: v: {
    assertion = !(v.enabled && !(lib.elem n g.allow));
    message = ''
      [mediNix/519] "${n}" is enabled — we consider it LEGACY here and advise against it.
        Why:     ${v.why}
        Instead: ${v.instead}
        Really need it?   medinix.ingress.guardrails.allow = [ "${n}" ];
        Disable guardrails: medinix.ingress.guardrails.enable = false;
    '';
  }) legacy;

  # Things the ingress domain needs switched ON. Mode-aware: 511 can run the
  # global Caddy or its own standalone caddy-media unit (chameleon), and the
  # firewall may be managed here or by an external host firewall.
  #
  # Hier stand bis Review 2026-10-17 ein dritter Eintrag `caddy`. Er war
  # tautologisch: dieses Modul ist selbst an `ingress.enable` gebunden (unten),
  # und 511 erzeugt unter `ingress.enable` immer entweder die globale
  # Caddy-Config (dann erzwingt seine Assertion `services.caddy.enable`) oder
  # die standalone `caddy-media`-Unit. `k.on` konnte damit nie false sein —
  # eine Assertion, die nicht ausloesen kann, ist kein Guard, sondern Rauschen
  # (ADR-50: keine tautologischen Assertions).
  keepOn = [
    {
      name = "firewall";
      on =
        (config.networking.firewall.enable or false)
        || (config.networking.nftables.enable or false)
        || (config.medinix.hostIntegration.firewall or "managed") == "external";
      hint = "the packet filter (managed, nftables, or external)";
    }
  ];

  keepAssertions = lib.map (k: {
    # RT-8: selective escape hatch — a single `allow` entry silences exactly
    # one keepOn requirement; disabling ALL of 519 is no longer the only way.
    assertion = k.on || lib.elem k.name g.allow;
    message = ''
      [mediNix/519] ${k.name} is disabled — the ingress domain requires it (${k.hint}).
        Allow explicitly: medinix.ingress.guardrails.allow = [ "${k.name}" ];
        Disable guardrails: medinix.ingress.guardrails.enable = false;
    '';
  }) keepOn;

  # OIDC-Pin (ADR-51): Dienste mit nativem OIDC bzw. OIDC-Plugin bleiben
  # dauerhaft auf Pocket ID. Kein Rueckfall auf Caddy-forward_auth,
  # allowUnauthenticated oder App-Login.
  oidcPinned = {
    jellyfin = "oidc-plugin";
    audiobookshelf = "oidc-native";
    readmeabook = "oidc-native";
    droppedneedle = "oidc-native";
  };
  oidcPinAssertions = lib.mapAttrsToList (
    name: expectedMode:
    let
      m = cfg.manifest.${name} or { };
      vhost = cfg.ingress.vhosts.${name} or { };
      forcedGroup = vhost.accessGroup or null;
      enabled = m.enable or false;
    in
    {
      assertion =
        !enabled
        || (
          (m.authMode or "unspecified") == expectedMode
          && (m.accessGroup or "") == "stream"
          && !(m.allowUnauthenticated or false)
          && (vhost.allowUnauthenticated or null) != true
          && (
            forcedGroup == null
            || lib.elem forcedGroup [
              "stream"
              "internal"
              "none"
            ]
          )
          && (name != "jellyfin" || (cfg.jellyfin.sso.enable or false))
        );
      message = ''
        [mediNix/519] OIDC-Pin verletzt — ${name} muss bei nativem OIDC/OIDC-Plugin
        gegen Pocket ID bleiben (erwartet authMode = "${expectedMode}",
        accessGroup = "stream", kein allowUnauthenticated, kein public-/
        forward_auth-Fallback; Jellyfin zusaetzlich sso.enable = true).
        Aktuell: authMode="${toString (m.authMode or "unspecified")}",
        accessGroup="${toString (m.accessGroup or "")}",
        vhost.accessGroup=${if forcedGroup == null then "null" else forcedGroup},
        jellyfin.sso.enable=${lib.boolToString (cfg.jellyfin.sso.enable or false)}.
        ADR-51 Stufe 1/2 ist verbindlich; kein Rueckfall auf forward_auth
        (Stufe 3) oder allowUnauthenticated/App-Login (Stufe 4).
        Ref: 5-medinix-core/55-core/AGENTS.md "Auth-Kette".
      '';
    }
  ) oidcPinned;

  # Ehemalige Invariante (vor #121/#125, nur historische Notiz):
  # 55-core WAN-Invariante: alle Programme der Dekade 55 (551-556) sind zu
  # 100 % fuer WAN-Zugaenglichkeit konzipiert. Manifest und effektive Route
  # muessen WAN-Klasse behalten; ein Host-Override auf internal/none ist nur
  # waehrend eines modul-eigenen First-Run-Bootstraps (setupCompleted = false)
  # erlaubt. Danach bricht jede Herabstufung den Build.
  #
  # Geschaerfte WAN-Invariante (#121/#125): Nur 55-core-Dienste mit expliziter
  # Manifest-Freigabe (wanAllowed = true UND WAN-Klasse im Manifest) duerfen
  # WAN-exponiert sein; alle anderen Dekaden sind strikt LAN-only. Einzige
  # Ausnahmen sind die zentral in 51-access/wan-policy.json benannten Edge-/IdP-
  # Dienste 511 Caddy und 512 Pocket ID. Zusaetzlich gilt fuer WAN-Dienste:
  # Homepage-/Landing-Link vorhanden, Link nur mit WAN-Allowlist-Eintrag,
  # Pocket-ID-Client auf is_group_restricted + admins beschraenkt. Ausnahmen
  # nur mit Begruendung und Ablaufdatum (Datumspruefung in
  # tools/checks/wan_policy.py).
  wanGate = ia.wanGateOf cfg (cfg.manifest or { });
  wanAssertions = [
    {
      assertion = wanGate.outside == [ ];
      message = ''
        [mediNix/519] WAN-Gate: WAN-Eintrag ausserhalb 55-core/Edge-Ausnahmen:
        ${lib.concatStringsSep ", " wanGate.outside}.
        Nur 55-core-Dienste mit expliziter Manifest-Freigabe (wanAllowed = true)
        sowie die zentral deklarierten Ausnahmen 511 Caddy und 512 Pocket ID
        duerfen WAN-exponiert sein. 56-player und alle anderen Dekaden sind
        strikt LAN-only (fail-closed).
      '';
    }
    {
      assertion = wanGate.unapproved == [ ];
      message = ''
        [mediNix/519] WAN-Gate: WAN-Eintrag ohne Manifest-Freigabe:
        ${lib.concatStringsSep ", " wanGate.unapproved}.
        55-core-Dienste brauchen beides: accessGroup = public|stream|idp im
        Manifest und wanAllowed = true. Edge-Ausnahmen (511/512) brauchen
        wanAllowed = true. Fehlende/unklare WAN-Klasse ist LAN-only (fail-closed).
      '';
    }
    {
      assertion = wanGate.missingHomepage == [ ];
      message = ''
        [mediNix/519] WAN-Gate: Homepage-Link fehlt fuer WAN-Dienst(e):
        ${lib.concatStringsSep ", " wanGate.missingHomepage}.
        Jeder WAN-Dienst braucht einen Homepage-/Landing-Link
        (ui.showOnLanding = true, kein vhosts.<name>.landing = false), sofern
        keine befristete, begruendete Ausnahme in 51-access/wan-policy.json steht.
      '';
    }
    {
      assertion = wanGate.homepageWithoutAllowlist == [ ];
      message = ''
        [mediNix/519] WAN-Gate: Homepage-Link ohne WAN-Allowlist-Eintrag:
        ${lib.concatStringsSep ", " wanGate.homepageWithoutAllowlist}.
        Ein WAN-Homepage-Link (stream/public) darf nur erscheinen, wenn der
        Dienst in der WAN-Allowlist (wanAllowed = true + zulaessige WAN-Klasse)
        steht.
      '';
    }
    {
      assertion = wanGate.missingPocketGroup == [ ];
      message = ''
        [mediNix/519] WAN-Gate: is_group_restricted/admins-Gruppe fehlt fuer
        WAN-Dienst(e): ${lib.concatStringsSep ", " wanGate.missingPocketGroup}.
        Jeder WAN-Dienst deklariert pocketIdGroupRestricted = true
        (is_group_restricted = 1) und pocketIdGroups = [ "admins" ]; sonst rot.
      '';
    }
  ];
in
lib.mkMerge [
  (lib.mkIf (cfg.enable && cfg.ingress.enable && g.enable) {
    assertions = legacyAssertions ++ keepAssertions;
  })
  # OIDC-Pin und WAN-Gate haengen NICHT am Guardrails-Escape-Hatch: sie sind
  # Architektur-Invarianten (ADR-51 / #121 / #125).
  (lib.mkIf cfg.enable {
    assertions = oidcPinAssertions ++ wanAssertions;
  })
]
