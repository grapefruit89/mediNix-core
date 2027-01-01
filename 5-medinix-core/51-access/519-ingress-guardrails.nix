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
# 51-access/519-ingress-guardrails.nix — ingress guardrails (ADR-51)
#
# Role: build-time invariants of the ingress domain. The module carrier is
# `_1 access`; every check lives in `_9 guardrails` as an assertion.
#
# Philosophy: the edge has ONE engine (Caddy), ONE edge-bouncer and ONE
# packet filter (nftables). Generic "standard" stacks (nginx, apache,
# iptables) are treated as legacy here.
#
# RT-3 (resolved 2026-10-15): 516 CrowdSec now exists (engine reads Caddy
# access logs from journald, bouncer applies bans in nftables). Thus fail2ban
# is legacy: ONE edge bouncer per edge (ADR-51).
#
# These are build-time ASSERTIONS, not a bash gate. Each one carries its reason
# AND how to silence it — nobody should ever be stuck:
#   allow one name:   medinix.ingress.guardrails.allow = [ "nginx" ];
#   disable all:      medinix.ingress.guardrails.enable = false;
#
# References:
#   ADR-51 access:    `docs/adr/ADR-51-access.md`
#   ADR-52 security:  `docs/adr/ADR-52-security.md`
#   ADR-50 baseline:  `docs/adr/ADR-50-foundation.md`
#   Caddy (511):      `5-medinix-core/51-access/511-caddy.nix#_1-access`
#   IdP (512):        `5-medinix-core/51-access/512-pocket-id.nix#_1-access`
#   ACME (514):       `5-medinix-core/51-access/514-acme.nix#_1-access`
#   Blocky (515):     `5-medinix-core/51-access/515-blocky.nix#_1-access`
#   Auth proxy (517): `5-medinix-core/51-access/517-oauth2-proxy.nix#_1-access`
#   WAN policy:       `5-medinix-core/51-access/wan-policy.json`
#   Access resolver:  `5-medinix-core/lib/ingress-access.nix`
#   WAN policy check: `tools/checks/wan_policy.py`
#   Pin tests:        `tools/tests/test_ingress_hardening.py`
#   Semantic anchors: declared in the Nixmeta header (`anchors:`), vocabulary
#                     `tools/gesetz/anchors.json`, definitions `docs/anchors/`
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
      # Previously: `config.networking.useIPTables or false`. That option does not
      # exist in nixpkgs (checked via search.nixos.org, unstable) — the `or` made
      # the assertion permanently true and the guard ineffective. Now based on the
      # real knob, but ONLY when mediNix manages the firewall: in mode "external"
      # the host firewall stays with the host, where an iptables backend is
      # legitimate (no false alarm).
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
  # Until Review 2026-10-17 there was a third entry `caddy` here. It was
  # tautological: this module itself is bound to `ingress.enable` (below), and
  # 511 always creates either the global Caddy config (then its assertion
  # enforces `services.caddy.enable`) or the standalone `caddy-media` unit.
  # `k.on` could therefore never be false — an assertion that cannot trigger is
  # not a guard but noise (ADR-50: no tautological assertions).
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

  # Auth ratchet (ADR-51, user law 2027-01-01): the auth mode of every
  # 55-core service is FROZEN per service. This table is the only place
  # that decides it; manifest, vhost override and customConfig may not
  # reinterpret it. Native OIDC / plugin services must never gain
  # forward_auth (double auth), proxy services must never claim native
  # OIDC or stream (no auth). A new 55 service without a table entry
  # fails eval until its mode is frozen here deliberately.
  frozenCoreAuth = {
    jellyfin = {
      authMode = "oidc-plugin";
      accessGroup = "stream";
    };
    audiobookshelf = {
      authMode = "oidc-native";
      accessGroup = "stream";
    };
    navidrome = {
      authMode = "forward-auth";
      accessGroup = "public";
    };
    seerr = {
      authMode = "forward-auth";
      accessGroup = "public";
    };
    readmeabook = {
      authMode = "oidc-native";
      accessGroup = "stream";
    };
    droppedneedle = {
      authMode = "oidc-native";
      accessGroup = "stream";
    };
  };
  coreManifest = lib.filterAttrs (_: m: ia.isCoreService m) (cfg.manifest or { });
  frozenCoreAuthAssertions =
    (lib.mapAttrsToList (
      name: frozen:
      let
        m = cfg.manifest.${name} or { };
        vhost = cfg.ingress.vhosts.${name} or { };
        forcedGroup = vhost.accessGroup or null;
        enabled = m.enable or false;
        custom = ia.customConfigOf cfg name m;
        proxyWired =
          cfg.ingress.auth.mode == "forward-auth"
          && cfg.ingress.auth.forwardAuthUpstream != ""
          && cfg.authProxyPresent;
      in
      {
        assertion =
          !(cfg.manifest ? ${name})
          || (
            (m.authMode or "unspecified") == frozen.authMode
            && (m.accessGroup or "") == frozen.accessGroup
            && !(m.allowUnauthenticated or false)
            && (vhost.allowUnauthenticated or null) != true
            # Effective group: frozen, or non-WAN bootstrap internal/none.
            # public on native/plugin = double auth; stream on proxy = no auth.
            && (
              forcedGroup == null
              || lib.elem forcedGroup [
                frozen.accessGroup
                "internal"
                "none"
              ]
            )
            && (frozen.authMode == "forward-auth" || !(lib.hasInfix "forward_auth" custom))
            && (name != "jellyfin" || !enabled || (cfg.jellyfin.sso.enable or false))
            && (frozen.authMode != "forward-auth" || !enabled || proxyWired)
          );
        message = ''
          [mediNix/519] Auth ratchet / OIDC pin / Pocket ID gate violated —
          55-core service ${name} auth mode is frozen as
          authMode = "${frozen.authMode}", accessGroup = "${frozen.accessGroup}".
          No reinterpretation, no double auth, no app-login exception:
          552 Audiobookshelf, 555 ReadMeABook, 556 DroppedNeedle = oidc-native/stream;
          551 Jellyfin = oidc-plugin/stream (sso.enable = true);
          553 Navidrome, 554 Seerr = forward-auth/public (oauth2-proxy wired).
          Current: authMode="${toString (m.authMode or "unspecified")}",
          accessGroup="${toString (m.accessGroup or "")}",
          vhost.accessGroup=${if forcedGroup == null then "null" else forcedGroup},
          ingress.auth.mode="${cfg.ingress.auth.mode}".
          Changing a mode means changing frozenCoreAuth in 519 deliberately.
        '';
      }
    ) frozenCoreAuth)
    ++ (lib.mapAttrsToList (name: _: {
      assertion = frozenCoreAuth ? ${name};
      message = ''
        [mediNix/519] Auth ratchet / Pocket ID gate violated — 55-core
        service ${name} has no frozen auth mode in 519 frozenCoreAuth.
        Freeze it deliberately (native OIDC first, plugin second,
        oauth2-proxy forward-auth only as emergency) before it may run.
      '';
    }) coreManifest);

  # WAN gate (#121/#125/#249): only 55-core services with explicit manifest
  # approval (wanAllowed = true AND WAN class in the manifest) may be
  # WAN-exposed; all other decades are strictly LAN-only. The only exceptions
  # are the edge/IdP services 511 Caddy and 512 Pocket ID named centrally in
  # `51-access/wan-policy.json`. WAN-exposed 55-core services must be visible
  # to non-admin Pocket ID guests in "My apps" (`pocketIdGroupRestricted = false`,
  # `pocketIdGroups = [ ]`); time-limited exceptions carry justification + expiry
  # (`tools/checks/wan_policy.py`).
  wanGate = ia.wanGateOf cfg (cfg.manifest or { });
  wanAssertions = [
    {
      assertion = wanGate.outside == [ ];
      message = ''
        [mediNix/519] WAN gate: WAN entry outside 55-core/edge exceptions:
        ${lib.concatStringsSep ", " wanGate.outside}.
        Only 55-core services with explicit manifest approval (wanAllowed = true)
        plus the centrally declared exceptions 511 Caddy and 512 Pocket ID may
        be WAN-exposed. 56-player and all other decades are strictly LAN-only
        (fail-closed).
      '';
    }
    {
      assertion = wanGate.unapproved == [ ];
      message = ''
        [mediNix/519] WAN gate: WAN entry without manifest approval:
        ${lib.concatStringsSep ", " wanGate.unapproved}.
        55-core services need both: accessGroup = public|stream|idp in the
        manifest and wanAllowed = true. Edge exceptions (511/512) need
        wanAllowed = true. Missing/unclear WAN class is LAN-only (fail-closed).
      '';
    }
    {
      assertion = wanGate.guestRestrictedCore == [ ];
      message = ''
        [mediNix/519] WAN gate: 55-core service(s) restricted in Pocket ID ("My apps" guest policy #249):
        ${lib.concatStringsSep ", " wanGate.guestRestrictedCore}.
        Every WAN-exposed 55-core service must be visible to non-admin Pocket ID guests
        (pocketIdGroupRestricted = false and pocketIdGroups = [ ]), unless a time-limited
        exception exists in 51-access/wan-policy.json.
      '';
    }
  ];
in
{
  # _1 access
  config = lib.mkMerge [
    # _9 guardrails
    (lib.mkIf (cfg.enable && cfg.ingress.enable && g.enable) {
      assertions = legacyAssertions ++ keepAssertions;
    })
    # OIDC pin and WAN gate do NOT depend on the guardrails escape hatch: they are
    # architecture invariants (ADR-51 / #121 / #125).
    (lib.mkIf cfg.enable {
      assertions = frozenCoreAuthAssertions ++ wanAssertions;
    })
  ];
}
