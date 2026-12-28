---
title: Ingress Security Matrix (Red-Team R1–R20)
sections: [findings, findings-from-the-independent-cold-start-audit-2nd-pass, findings-from-the-51-access-red-team-round-3-2026-10-02, runtime-access-matrix]
status: active
---
# Ingress Security Matrix (Red-Team R1–R20)

Scope: the red-team audit of `51-access` / `52-security`. This file records the
**verified verdict** per finding and **which assertion or test enforces it**.

Rule for this document: it claims nothing that is not backed by an executed
check. Verify with:

```bash
nix flake check            # evaluates all checks
nix build .#checks.x86_64-linux.<name>   # runs the named negative/positive test
```

Design principle: **security by explicit intent** — unsafe choices stay
possible, but they must be *declared*, never inherited from a default.

## Findings

| ID  | Verdict | Enforced by |
| --- | --- | --- |
| R1  | DESIGN  | `stream` accessGroup template has no `forward_auth` (511); app auth is authoritative. WAN exposure is an explicit choice. |
| R2  | REAL → fixed | public vhost without auth → build error unless `auth.mode = "forward-auth"` or `allowUnauthenticated = true` (511 assertion). |
| R3  | CORRECTED | `localBypass` (global + per-vhost + manifest) war **nie verdrahtet** — ein toter Schalter, der LAN-Auth versprach, die es nicht gab. Entfernt. `.lan` ist **nur** CIDR-gegated (`lanAbort`); WAN-`public` erzwingt `forward_auth` (511). |
| R4  | REAL → fixed | `trustedCidrs` default `[]`; any enabled vhost with empty list → build error (511). |
| R5  | ACCEPTED | `customConfig` is the documented owner escape hatch; the security policy owner stays 511. |
| R6  | REAL → fixed | `skipPaths` renamed to `unauthenticatedPaths`; public vhost with bypass paths → build error (511). |
| R7  | REAL → fixed (2nd pass) | 1st fix used response-only `header`; corrected to `request_header` (F1). `checks.mediNix-ingress-header-strip` now requires `request_header` + order before `forward_auth`. |
| R8  | DESIGN  | DDNS needs `Zone:DNS:Edit` + `Zone:Read`; that is exactly the documented token scope (default.nix, 513). |
| R9  | PHANTOM | 513 reads its credential consistently (`$CREDENTIALS_DIRECTORY/cf-ddns-token`, 513:110). |
| R10 | PHANTOM | 513 uses `profile = "network"`, not `script`. |
| R11 | REAL → fixed | ACME/DDNS use separate tokens; equal paths → build error (514). `checks.mediNix-negative-token-shared` now uses `expectAssertion` (fires for the **right reason** — v1 was green because an unrelated option was broken, F3). |
| R12 | REAL → fixed | `firewall = "managed"` → 500 enables `networking.firewall.enable`; C1 guardrail + single-owner assertion (520) + `checks.mediNix-firewall-managed`. |
| R13 | ACCEPTED | `rp_filter = 2` is a **recommendation** (520 `recommended.sysctl`), loose mode is correct for WireGuard/policy-routing. |
| R14 | REAL → fixed | emergency user restarts **only** `security.emergencyUser.allowedServices`; empty/unknown → build error (520) + `checks.mediNix-negative-emergency-*`. |
| R15 | REAL → fixed | 526 asserts `registry.uid == instance.uid == users.<unit-user>.uid` + `checks.mediNix-negative-uid-chain`. |
| R16 | REAL → fixed | 526 asserts `ipv6 \|\| !networking.enableIPv6` (fail-closed) + `checks.mediNix-negative-vpn-ipv6`. |
| R17 | DESIGN  | 526 permits loopback + explicit LAN CIDRs — it is *egress confinement*, not "all traffic must use VPN". |
| R18 | DESIGN  | 52 protects processes; 51 owns the ingress policy. Kept separate by design. |
| R19 | DESIGN  | forward_auth header trust = strip client headers, then copy trusted ones (R7 test closes the regression gap). |
| R20 | ADDRESSED | Batch B0 + this matrix: fail-closed defaults, explicit intent, executed checks. |

## Findings from the independent cold-start audit (2nd pass)

These are additional findings from a fresh, independent review that did **not**
read this file. They are kept separate from R1–R20.

| ID  | Verdict | Evidence |
| --- | --- | --- |
| F1  | REAL → fixed | `stripAuthHeaders` used response-only `header`; now `request_header` (511:73). Covered by `checks.mediNix-ingress-header-strip`. |
| F2  | REAL → fixed | `AUTH__METHOD = External` iff `auth.mode=forward-auth`, but the 511 `internal` template (`511:169`) has **no `authBlock`** → rendered `sonarr.example.com` = CIDR-abort + `reverse_proxy` only (`forward_auth` count 0), while `public` (seerr) gets `request_header`+`forward_auth` ⇒ LAN client reaches *arr which trusts a non-existent proxy → admin without login. Fix (532/533/536): `External` only when the **resolved** vhost exposure is `public`, else `Forms` (534/535 already `Forms`). Test `checks.mediNix-arr-auth-method`. |
| F3  | REAL → fixed | 514 used `security.acme.certs.<n>.environment`, which does not exist in nixpkgs → `tls.acmeHost` broke evaluation. Now `dnsResolver`; `checks.mediNix-acme-positive`. |
| F4  | REAL → fixed | Rendered with `landing.enable`, no vHosts, `trustedCidrs=[]`: `http://home.local { root * …; file_server }` with **no abort** → reachable via WAN `Host: home.local`. Fix: assertion now `(enabledServices == {} && !landingOn) \|\| trustedCidrs != []`. Test `mediNix-negative-landing-cidrs`. |
| F5  | REAL → fixed | Pocket-ID docs: *"exclusively an OIDC provider … no built-in proxy provider"*; `/oauth2/auth` is oauth2-proxy's endpoint. Fix: removed the Pocket-ID fallback; assertion requires `authProxyPresent` + non-empty `forwardAuthUpstream`. Test `mediNix-negative-forward-auth-upstream`. |
| F6  | fixed | Assertion (514): `domain == null \|\| domain == acmeHost \|\| hasSuffix ".${acmeHost}" domain`. Test `mediNix-negative-acme-domain`. |
| F7  | DESIGN (open) | `customConfig`-only vHosts never render (`enabled` requires `medinix.<name>.enable`); `hasStatic` effectively unreachable. **Deliberately not touched** — architecture decision. |
| F8  | fixed | `515-mdns` filter now also requires `accessGroup != "none"`. |
| F9  | fixed | `unauthenticatedPaths` typed `strMatching "^/[^ \t\"{}]*$"` (global + per-vhost) → whitespace/quotes/braces rejected, no silent bypass widening. |

## Findings from the 51-access red-team round 3 (2026-10-02)

Depth dissection of the ingress domain against the repo's own threat model
(a compromised service is assumed; LAN semi-trusted, WAN hostile). Static
analysis — `nix flake check` must be run on the target; runtime verification
is still pending (see 51-access README).

| ID  | Verdict | Action taken |
| --- | --- | --- |
| RT-1 | REAL → fixed | Caddy admin API was unauthenticated on `127.0.0.1:2019`, reachable from EVERY sandboxed service (hardening profiles allow loopback egress) — full edge takeover without root. Now a unix socket inside the unit's RuntimeDirectory (`/run/caddy-media/admin.sock`, global `/run/caddy/admin.sock` + `RuntimeDirectory`); `caddy reload` reads the admin address from the config (upstream fix v2.6.1). `caddy-media` gets `ExecReload` (ACME `try-reload-or-restart` degraded to a restart before). |
| RT-2 | REAL → fixed | First-run admin race: navidrome/audiobookshelf on WAN `stream` with an open first-run setup (any first visitor becomes admin; wildcard DNS + CT logs expose fresh deployments). 553 pre-seeds via `ND_DEVAUTOCREATEADMINPASSWORD` (sealed credential; maintainer-confirmed create-only-if-setup-incomplete) or requires `setupCompleted = true`; 552 requires the internal-first procedure + `setupCompleted`. Check: `mediNix-negative-first-run`. |
| RT-3 | REAL → fixed | No edge bouncer AND 519 blocked fail2ban pointing at the non-existent CrowdSec 516 AND no access logs at all. 511 now logs every site (filtered JSON, query stripped, auth headers deleted — Caddy redacts Cookie/Authorization by default); 519 no longer blocks fail2ban (sanctioned interim until 516). |
| RT-4 | REAL → fixed | 513 published the RFC1918 LAN IP as a public A record and fed unvalidated third-party echo-service output into the Cloudflare API. `lan.{zone}` is now opt-in (`dns.ddns.publishLanRecord`, default false, self-healing prune of leftovers) + strict IPv4 format validation for WAN/LAN IP. |
| RT-5 | REAL → fixed | ntfy's vhost never rendered (enable flag lives at `observability.ntfy`; `enabledOf` only checked two paths) while 581 claims "Caddy is the wall". `enabledOf` now has three lookup paths (511/515/518), and a declared vhost that cannot be resolved is a BUILD ERROR (F7 loud instead of silently dead). Checks: `mediNix-ntfy-vhost-and-admin-socket`, `mediNix-negative-vhost-unresolved`. |
| RT-6 | REAL (doc) → fixed | ADR-51 described protections that never existed in code (`data-go`, `/go/X` routes, honeypot elements, CrowdSec bans). Rewritten to describe actual behavior; phantom measures moved to an explicit "never implemented" section. |
| RT-7 | REAL → fixed | `trustedCidrs`, `dns.hostnames`, `ingress.auth.forwardAuthUpstream` were unvalidated strings interpolated into the Caddyfile (injection by admin typo — inconsistent with the F9 care for `unauthenticatedPaths`). Now charset-typed; check: `mediNix-negative-cidr-injection`. |
| RT-8 | DOCUMENTED / fixed | Zone≠domain wildcard gap (F6-allowed config yields service FQDNs the one-level wildcard cannot cover) documented at `dns.ddns.zone` + 513; 519 escape hatch is now selective (`allow` silences a single keepOn requirement instead of forcing `enable = false`). |
| RT-9 | OPEN (design) | Loopback is treated as a trusted zone (e.g. ntfy listens read-write on 127.0.0.1:5810 without auth — a compromised service can read/phish notifications). Cross-domain design topic for a future round. |

## WAN-Invariante und Homepage-/Pocket-ID-Gate (#121/#125)

Verbindlich durch `519-ingress-guardrails.nix` (Eval-Assertions), zentrale
Ausnahmen in `5-medinix-core/51-access/wan-policy.json` und
`tools/checks/wan_policy.py` (Ablaufdaten):

| Fall | Ergebnis | Nachweis |
| --- | --- | --- |
| `55-core`-Dienst mit `wanAllowed = true` + WAN-Klasse im Manifest | WAN erlaubt | positive Checks (Stack/Beispiele) |
| `55-core`-Dienst mit WAN-Eintrag ohne `wanAllowed` oder ohne WAN-Klasse | Gate rot | `mediNix-negative-core-wan-manifest`, `mediNix-negative-wan-core-no-class` |
| WAN-Eintrag ausserhalb `55-core` (ausser `511` Caddy / `512` Pocket ID) | Gate rot | `mediNix-negative-wan-non-core` |
| Player-App (z. B. `561`/`562`) mit WAN-Eintrag | Gate rot | `mediNix-negative-wan-player-app` |
| WAN-Dienst ohne Homepage-/Landing-Link | Gate rot | `mediNix-negative-wan-gate-homepage-missing` |
| Homepage-WAN-Link ohne WAN-Allowlist-Eintrag | Gate rot | `mediNix-negative-wan-gate-homepage-without-allowlist` |
| WAN-Dienst mit `is_group_restricted != 1` oder ohne `admins`-Gruppe | Gate rot | `mediNix-negative-wan-gate-group-restricted`, `mediNix-negative-wan-gate-admins-group` |
| befristete Ausnahme ohne Begruendung/Ablaufdatum oder abgelaufen | Gate rot | `tools/checks/wan_policy.py --self-test` |

## Decisions

| ID | Decision | Rationale |
| --- | --- | --- |
| D1 | **IPv4-only WAN DNS** (2026-12-26, #42) | 513 publishes only `wan.<zone>` A + explicit CNAMEs; managed `mediNix-core/513` AAAA records are pruned. No homelab advantage over IPv4 today (no CGNAT/IPv6-only uplink); avoids dynamic-prefix, firewall-pinhole and dual-stack failure modes. Revisit only on concrete need (e.g. loss of public IPv4); LAN IPv6 is independent. |

## Runtime access matrix
| Source        | Host                | accessGroup | Expectation                    |
| ------------- | ------------------- | ----------- | ------------------------------ |
| WAN           | `svc.{domain}`      | `internal`  | abort (not in trustedCidrs)     |
| LAN           | `svc.{domain}`      | `internal`  | reachable (CIDR-gated)          |
| WAN/LAN       | `svc.{domain}`      | `public`    | forward_auth required           |
| WAN           | `svc.{domain}`      | `stream`    | app auth (explicit exception)   |
| WAN           | `svc.{domain}`      | `idp`       | login reachable, no forward_auth|
| WAN           | `svc.local`         | (any)       | abort (CIDR-gated)              |
| WAN           | unknown host        | catch-all   | abort                           |
| client sends  | `Remote-User` hdr   | `public`    | ignored; auth response wins     |
| VPN down      | confined uid (IPv4) | —           | DROP                            |
| VPN down      | confined uid (IPv6) | —           | DROP (ipv6 asserted on)         |
