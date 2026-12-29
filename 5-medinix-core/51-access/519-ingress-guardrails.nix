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
# RT-3 (resolved 2026-10-15): 516 CrowdSec now exists (engine reads Caddy
# access logs from journald, bouncer applies bans in nftables). Thus fail2ban
# is legacy: ONE edge bouncer per edge (ADR-51).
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

  # OIDC pin (ADR-51): services with native OIDC or the OIDC plugin stay
  # permanently on Pocket ID. No fallback to Caddy forward_auth,
  # allowUnauthenticated, or app login.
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
        [mediNix/519] OIDC pin violated — ${name} must stay on Pocket ID with
        native OIDC/OIDC plugin (expected authMode = "${expectedMode}",
        accessGroup = "stream", no allowUnauthenticated, no public/
        forward_auth fallback; Jellyfin additionally sso.enable = true).
        Current: authMode="${toString (m.authMode or "unspecified")}",
        accessGroup="${toString (m.accessGroup or "")}",
        vhost.accessGroup=${if forcedGroup == null then "null" else forcedGroup},
        jellyfin.sso.enable=${lib.boolToString (cfg.jellyfin.sso.enable or false)}.
        ADR-51 stage 1/2 is binding; no fallback to forward_auth
        (stage 3) or allowUnauthenticated/app login (stage 4).
        Ref: 5-medinix-core/55-core/AGENTS.md "Auth-Kette".
      '';
    }
  ) oidcPinned;

  # Former invariant (before #121/#125, historical note only):
  # 55-core WAN invariant: all programs in decade 55 (551-556) were designed to
  # be 100 % WAN-accessible. Manifest and effective route had to keep WAN class;
  # a host override to internal/none was only allowed during a module-owned
  # first-run bootstrap (setupCompleted = false). After that, any downgrade
  # breaks the build.
  #
  # Tightened WAN invariant (#121/#125): only 55-core services with explicit
  # manifest approval (wanAllowed = true AND WAN class in the manifest) may be
  # WAN-exposed; all other decades are strictly LAN-only. The only exceptions are
  # the edge/IdP services 511 Caddy and 512 Pocket ID named centrally in
  # 51-access/wan-policy.json. Additionally, WAN services require: homepage/
  # landing link present, link only with a WAN allowlist entry, Pocket ID client
  # restricted to is_group_restricted + admins. Exceptions require justification
  # and an expiry date (date check in tools/checks/wan_policy.py).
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
      assertion = wanGate.missingHomepage == [ ];
      message = ''
        [mediNix/519] WAN gate: homepage link missing for WAN service(s):
        ${lib.concatStringsSep ", " wanGate.missingHomepage}.
        Every WAN service needs a homepage/landing link
        (ui.showOnLanding = true, no vhosts.<name>.landing = false), unless a
        time-limited, justified exception exists in 51-access/wan-policy.json.
      '';
    }
    {
      assertion = wanGate.homepageWithoutAllowlist == [ ];
      message = ''
        [mediNix/519] WAN gate: homepage link without WAN allowlist entry:
        ${lib.concatStringsSep ", " wanGate.homepageWithoutAllowlist}.
        A WAN homepage link (stream/public) may only appear if the service is
        in the WAN allowlist (wanAllowed = true + permitted WAN class).
      '';
    }
    {
      assertion = wanGate.missingPocketGroup == [ ];
      message = ''
        [mediNix/519] WAN gate: is_group_restricted/admins group missing for
        WAN service(s): ${lib.concatStringsSep ", " wanGate.missingPocketGroup}.
        Every WAN service declares pocketIdGroupRestricted = true
        (is_group_restricted = 1) and pocketIdGroups = [ "admins" ]; otherwise red.
      '';
    }
  ];
in
{
  # _9 guardrails
  config = lib.mkMerge [
    (lib.mkIf (cfg.enable && cfg.ingress.enable && g.enable) {
      assertions = legacyAssertions ++ keepAssertions;
    })
    # OIDC pin and WAN gate do NOT depend on the guardrails escape hatch: they are
    # architecture invariants (ADR-51 / #121 / #125).
    (lib.mkIf cfg.enable {
      assertions = oidcPinAssertions ++ wanAssertions;
    })
  ];
}
