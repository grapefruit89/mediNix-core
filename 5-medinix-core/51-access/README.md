---
id: 51-access
title: Ingress & Edge Domain
description: Manages reverse proxies, DNS, certificates, Split-DNS (Blocky), and authentication boundaries.
aliases: [Ingress, Edge, Caddy]
tags: [architecture, medinix, ingress, caddy, dns, acme, oidc, security]
last_reviewed: 2026-11-26
---

# 51-access: Ingress & Edge Domain

The **Ingress Domain** is the front door of mediNix-core.

It owns the **access path into services**:

* reverse-proxy routing
* TLS termination
* DNS anchors
* Split-DNS (Blocky)
* authentication integration
* edge-level request filtering and protection

It does **not** own individual applications.

> **A service describes itself. Ingress organs consume that description.**

## Security boundary

The decimal domains have deliberately different responsibilities:

> **`51-access` = protect the door and control who gets through.**
> **`52-security` = protect the house itself.**

Therefore, edge-facing controls belong in `51-access`, including:

* access-group policy
* authentication boundaries
* access logging (filtered, since RT-3) as the substrate for forensics and the edge bouncer
* edge bouncer — CrowdSec (slot **516**, implemented): the engine reads the Caddy access logs from the journal, the firewall-bouncer enforces bans (fail2ban is legacy, 519/RT-3)
* edge request filtering
Host-level protection belongs in `52-security`, including:

* host firewall ownership
* secrets and credentials
* VPN confinement
* system-level security policy

The separation is architectural, not merely organizational.

---

## Scope and ownership rules

Ingress is deliberately **service-agnostic**.

No application-specific knowledge belongs in the generic ingress organs.

In particular:

* `511-caddy.nix` must not contain application-specific route knowledge.
* `513-cloudflare-dns.nix` must not contain a second service inventory.
* `515-blocky.nix` must not contain application-specific policy.
* `518-landingpage.nix` must not maintain a preferred-service list or icon registry.
* application-specific knowledge remains in the corresponding service module.

For example, Seerr knowledge belongs in `55-core/554-seerr.nix`, not in 511 or 518.

A new service therefore follows this pattern:

```text
new service module
      │
      ├── service configuration
      └── ingress.vhosts.<name>
                │
                ├── 511 Caddy
                ├── 513 DNS
                ├── 515 Blocky (Split-DNS)
                └── 518 landing page
```

The ingress engine consumes the declaration; it does not become the owner of the service.

---

# How a service joins the edge

A service declares its own ingress metadata:

```nix
lib.mkIf cfg.enable {
  medinix.ingress.vhosts."seerr" = {
    accessGroup = reg.caddyClass;   # stream | internal | public | idp | none
    landing     = true;
    iconSvg     = ''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">…</svg>'';
  };
}
```

The important rule is:

> **The service declares what it is. Ingress decides how that declaration is materialized at the edge.**

## Contract fields

| Field                   | Declared by            | Consumed by                          |
| ----------------------- | ---------------------- | ------------------------------------ |
| `cfg.enable`            | service module         | that service's systemd configuration |
| `ingress.vhosts.<name>` | service module         | 511, 513, 515, 518                   |
| `accessGroup`           | service module         | 511                                  |
| `landing`               | service module         | 518                                  |
| `iconSvg`               | service module         | 518                                  |
| `dns.hostnames.<name>`  | host/DNS configuration | 511, 513, 518                        |

Application modules therefore do not edit Caddy configuration directly.

---

# Access groups

`accessGroup` is the service's ingress classification.

It is consumed by 511 to derive the appropriate access policy.

The value is **policy metadata**, not an application name.

Typical classes are:

```text
stream
internal
public
idp
none
```

The exact behavior is defined by the 511 ingress implementation and its assertions.

An empty or missing security boundary must not silently turn into an open route. Security-sensitive behavior is therefore driven by **explicit intent** and fail-closed assertions.

---

# Dependency model

There are two deliberately different graphs.

## 1. Compile-time module metadata

NIXMETA headers declare `requires` and `provides`.

```text
python3 tools/medinix-cli.py meta generate-docs
        │
        ▼
     AGENTS.md
```

The generated graph describes declared module/library relationships.

It is **not** a complete runtime data-flow graph.

Current examples:

| Module             | `requires`                            | `provides`                |
| ------------------ | ------------------------------------- | ------------------------- |
| 511-caddy          | `50-foundation/service-factory`, `50-foundation/registry` | routing / Caddy engine    |
| 512-pocket-id      | `50-foundation/service-factory`, `50-foundation/registry` | Pocket-ID / OIDC          |
| 513-cloudflare-dns           | `50-foundation/service-factory`                 | DDNS (Anchor & Router Adapter) |
| 514-acme           | —                                     | ACME / TLS / certificates |
| 515-blocky         | `50-foundation/registry`                        | Split-DNS (Blocky)        |
| 518-landingpage    | `511-caddy`                           | landing HTML              |

Do **not** add artificial `requires` edges merely because one module consumes data generated by another at evaluation or runtime.

For example, 511 does not import 514 as a Nix module simply because 514 provides certificate material consumed by the resulting Caddy configuration.

If the compile-time dependency graph is intentionally changed, update the module header and regenerate `AGENTS.md`.

Never hand-edit the generated section of `AGENTS.md`.

---

## 2. Runtime/data-flow contract

The runtime relationship is better represented as:

```mermaid
graph TD
  SVC["service module<br/>enable + vhosts.*"] --> VH["medinix.ingress.vhosts"]


  REG["50-foundation/registry"] --> SVC
  REG --> C511["511-caddy"]
  REG --> C512["512-pocket-id"]
  REG --> C515["515-blocky"]


  FAC["50-foundation/service-factory"] --> C511
  FAC --> C512
  FAC --> C513["513-cloudflare-dns"]


  VH --> C511
  VH --> C513
  VH --> C515
  VH --> C518["518-landingpage"]


  C514["514-acme<br/>ACME/TLS"] --> C511
  C518 -->|"landing.root"| C511
  C512 -->|"OIDC / auth integration"| C511


  C513 -.->|"separate credential scope"| CF["Cloudflare DNS"]
  C514 -.->|"separate credential scope"| CF
```

The important distinction is the credential boundary:

> **ACME and DDNS use separate Cloudflare credentials.**

There is no generic credential fallback between the two.

---

# Module boundaries

| Module  | Allowed to know                                            | Must not own                                           |
| ------- | ---------------------------------------------------------- | ------------------------------------------------------ |
| **511** | vhosts, access groups, domain, TLS material, auth contract | application knowledge, icons, DNS writes               |
| **512** | Pocket-ID process and its service configuration            | Caddyfile, ACME, DNS                                   |
| **513** | vhost names and DNS hostname values                        | application-specific inventories                       |
| **514** | `acmeHost`, ACME credential, certificate configuration     | Caddy ACME configuration, HTTP-01, DDNS token          |
| **515** | DNS resolving, upstream forwarders                         | Caddy, TLS, HTML                                       |
| **518** | `landing`, `iconSvg`, public host information              | preferred-service lists, icon maps, `/go/*`, JS, Caddy |

This separation is intentional.

If a module needs information outside its declared boundary, the preferred solution is to define an explicit contract rather than introduce an implicit cross-module dependency.

---

# 511 — Chameleon Caddy

`511-caddy.nix` is the edge engine.

It supports the three host-integration modes:

```text
auto
global
standalone
```

The mode determines how mediNix integrates with an existing Caddy installation.

The important ownership principle is:

> **`auto` detects; `global` integrates; `standalone` owns the Caddy service.**

What `global` takes over (Review 2026-10-17, Finding 7): `511` writes
`services.caddy.globalConfig` (`admin unix//run/caddy/admin.sock` and
`auto_https off`, because TLS is issued by 514/ACME), renders every vhost into
that instance and adjusts the unit (`OOMScoreAdjust`, `RuntimeDirectory` — both
`mkDefault`, so a host may override them). A host that serves its own sites from
the same global Caddy loses auto-HTTPS for those sites; `standalone` leaves the
global Caddy untouched.

The module generates Caddy configuration from one authoritative site/vhost representation rather than maintaining parallel hand-written route inventories.

The current security model is intentionally fail-closed:

* `trustedCidrs` defaults to an empty list.
* active ingress requires explicit trusted CIDRs.
* `.lan` vhosts are CIDR-gated only (`lanAbort`), no `forward_auth`; WAN exposure of `public` requires `forward_auth`.
* unauthenticated paths are explicitly named.
* public unauthenticated access requires explicit intent.
* forward-auth requires an explicit upstream.
* request-auth headers are stripped using request-header handling before authentication.
* authentication bypasses are not inferred from application defaults.

---

# Authentication contract

Ingress distinguishes the **identity provider** from the **forward-auth enforcement endpoint**.

Pocket-ID is an OIDC identity provider. It is therefore not silently treated as a generic `/oauth2/auth` forward-auth endpoint.

For:

```text
auth.mode = "forward-auth"
```

the configuration must provide an explicit `forwardAuthUpstream`.

Typical architecture:

```text
browser
   │
   ▼
 Caddy / 511
   │
   ├── public route
   │
   └── forward_auth
          │
          ▼
   explicit auth gateway
          │
          ▼
      identity / OIDC
          │
          ▼
       Pocket-ID
```

The important contract is:

> **OIDC provider ≠ forward-auth endpoint.**

An invalid or missing forward-auth upstream is an assertion failure, not a silent fallback.

---

# Addresses

The conceptual address model is:

```text
https://{name}.{domain}
    └── HTTPS ingress; policy derived from accessGroup


http://{name}.{domain}
    └── redirects to HTTPS when TLS is enabled


http://{name}.lan
    └── Split-DNS A record (515/blocky) — LAN-only Caddy site (.lan)
```

Blocky ([`515-blocky.nix`](515-blocky.nix)) acts as the internal Split-Horizon DNS resolver on Port 53,
resolving `{name}.lan` and `{name}.{domain}` directly to the server's LAN IP. mDNS (Avahi/`.local`)
has been fully decommissioned in favor of RFC-compliant unicast DNS resolution.

---

# TLS and DNS

## 513 — Cloudflare DNS

513 owns the DNS anchor mechanism.

Its job is deliberately simple:

```text
routesOf (lib/ingress-access.nix)
       │
       ▼
WAN allowlist (wanAllowed) ──► explicit CNAMEs → wan.<zone>
       │
       ▼
Cloudflare DNS anchor + marker-bounded prune
```

It must not maintain a second list of applications. There is **no wildcard or
apex CNAME**; LAN-only names and `.lan` stay private. ACME (514) still issues
the wildcard certificate `*.domain` independently via DNS-01.

**IPv4-only (Decision 2026-12-26, Issue #42):** 513 intentionally publishes
only the `wan.<zone>` A anchor and explicit CNAMEs; managed-by=mediNix-core/513
AAAA records are pruned. WAN IPv6 is deferred until a concrete homelab need
exists (for example no public IPv4 / CGNAT); LAN IPv6 is independent. For this
homelab there is no current advantage over IPv4: no CGNAT/IPv6-only uplink,
while dynamic prefixes, firewall pinholes and dual-stack failure modes add
moving parts.

The DNS credential is explicitly scoped to the DDNS operation.

## 514 — ACME

514 owns wildcard certificate issuance through DNS-01.

The ACME credential is separate from the DDNS credential.

The implementation uses systemd credentials and does not rely on the DDNS token as a fallback.

The `domain`/`acmeHost` relationship is validated so that a requested hostname cannot silently escape the intended certificate domain.

---

# 515 — Blocky (Split-DNS)

515 is the local Split-DNS resolver for the homelab LAN (port 53, uid 5150).

Its purpose is local DNS resolution from the same `routesOf` source as 511/513/518:

```text
service.lan / service.<domain> / aliases
```

maps explicitly to the LAN ingress path (Caddy). No `lan`/`<domain>` wildcard
base mappings; `localRecords` collisions fail the build, and
`medinix.ingress.splitHorizon = false` disables the generated records.
* authorization
* WAN protection

The module only publishes eligible ingress names according to the declared service metadata.

---

# 518 — Landing page

518 owns the landing-page data model.

Services contribute:

```text
landing
iconSvg
```

The landing page does not maintain a second service inventory.

This is deliberate:

> **One vhost declaration, multiple consumers.**

The landing page therefore consumes the same service metadata that drives Caddy, DNS, and Blocky.

---

# 519 — Ingress guardrails

519 contains advisory/architectural assertions around the ingress boundary.

Examples include detection of competing ingress technologies or ownership conflicts such as:

```text
nginx
httpd
iptables
fail2ban
```

fail2ban **is** on this list: since 2026-10-15 CrowdSec (slot **516**) is
implemented and is the single edge bouncer (519, RT-3 aufgelöst). A second ban
engine would duplicate state. (Corrected 2026-10-17 — this paragraph claimed the
opposite, and the 519 option description carried the same stale text.)
The purpose is not to claim that mediNix can control every possible host configuration.

Instead, the guardrails make the intended ownership model explicit and provide a controlled escape hatch through:

```text
medinix.ingress.guardrails
```

---

# Decimal frame

| ID      | File                         | Role                                        |
| ------- | ---------------------------- | ------------------------------------------- |
| **510** | `510-ingress-SERVICE.md`     | How-to documentation; not a Nix module      |
| **511** | `511-caddy.nix`              | Chameleon Caddy edge engine                 |
| **512** | `512-pocket-id.nix`          | Explicitly enabled Pocket-ID / OIDC service |
| **513** | `513-cloudflare-dns.nix`               | Dynamic DNS (Cloudflare & Router Adapter)   |
| **514** | `514-acme.nix`               | Wildcard DNS-01 certificate management      |
| **515** | `515-blocky.nix`             | Split-DNS resolver (Blocky, Port 53, UID 5150) |
| **516** | `516-crowdsec.nix`           | Edge-IPS: CrowdSec engine + firewall-bouncer |
| **517** | `517-oauth2-proxy.nix`       | Forward-auth bridge (oauth2-proxy -> Pocket ID) |
| **518** | `518-landingpage.nix`        | Generic landing-page data and rendering     |
| **519** | `519-ingress-guardrails.nix` | Ingress ownership/architecture guardrails   |

516 (CrowdSec) and 517 (oauth2-proxy, forward-auth, ADR-51, port/UID 5170) are
implemented and active. 517 is **oauth2-proxy**, not an "edge firewall" — the
earlier naming came from the pre-ADR-51 plan and contradicted
`510-ingress-SERVICE.md` (corrected 2026-10-17).

---

# Security-audit status

The ingress/security hardening work was performed as an explicit-intent audit.

The resulting changes covered, among other things:

* fail-closed trusted CIDR defaults
* disabled local authentication bypass by default
* explicit unauthenticated paths
* explicit public unauthenticated intent
* forward-auth upstream validation
* correct request-header stripping
* authentication behavior for internal *arr services
* separate ACME/DDNS credentials
* ACME domain validation
* landing-page trusted-CIDR enforcement (the `dashboard.lan` site; the WAN apex
  `https://{domain}` landing has NO CIDR abort — see the Landing section)
* VPN identity-chain assertions
* IPv6 killswitch assertions
* firewall ownership/activation assertions
* emergency-service allowlisting

The audit also identified real implementation bugs, including:

* broken Nix syntax in existing modules
* incorrect `header` vs `request_header` semantics
* an *arr authentication mismatch
* incorrect assumptions around the ACME option interface
* invalid Pocket-ID forward-auth fallback
* missing landing-page CIDR enforcement
* unsafe assumptions around unused function parameters during automated cleanup

These findings were fixed and independently re-checked.

One design issue remains intentionally open:

> **F7 — customConfig-only vhosts and how they should interact with a static
> flag remain an explicit design question.** (The name `hasStatic` used here
> earlier does **not** exist in any `.nix` file — it was a placeholder for a
> flag that has not been designed yet. Corrected 2026-10-17.)

It must not be silently converted into an implementation assumption.

---

# Verification status

**This block is a snapshot, not a promise.** It carries a date and a commit so it
can be re-checked instead of believed (CONVENTIONS §6: CI proof, not CI claim).

Last verified: **2026-09-24** (Review) — **stale as of 2026-10-17.**

```text
Local flake/evaluation       PASS   (2026-09-24)
Security checks              PASS   (2026-09-24)
Negative tests               PASS   (2026-09-24)
Smoke tests                  PASS   (2026-09-24)
Relevant system builds       PASS   (2026-09-24)
nixfmt                       PASS   (2026-09-24)
statix                       PASS   (2026-09-24)
deadnix                      PASS   (2026-09-24)
git diff --check             PASS   (2026-09-24)
GitHub CI Flake Check        FAIL   (2026-10-17, run 39030306072)
```

Why the Flake Check is red (measured, not guessed): every check — including all
`negative-*` fixtures and the ingress header-strip checks — **evaluated
successfully**; the run then died in the binary-cache step:

```text
error: unable to download 'http://127.0.0.1:37515/…narinfo': HTTP error 418
GitHub API error: TwirpErrorResponse { code: ResourceExhausted, msg: "rate limit exceeded" }
GitHub Actions Cache throttled Magic Nix Cache. Not trying to use it again on this run.
```

That is infrastructure (Actions cache / rate limit), not a code regression.
Re-verify with `gh run list` / `nix flake check` before trusting this table.

The repository state at that snapshot:

```text
main == origin/main          (2026-09-24)
working tree clean           (2026-09-24)
```

The verification boundary is important:

> **Build/evaluation success is not runtime success.**

The following runtime layer remains separately unverified until tested on the target machine:

```text
mediahost
 ├── systemd activation
 ├── service startup
 ├── firewall behavior
 ├── Caddy runtime
 ├── TLS/ACME
 ├── Cloudflare DNS
 ├── authentication
 ├── VPN confinement
 └── Split-DNS (Blocky)
```

Therefore this README does **not** claim that the complete ingress stack has been runtime-verified.

---

# Change discipline

Ingress changes follow the repository-wide change pipeline defined by:

```text
docs/agents/01-discipline/medinix-change-pipeline/SKILL.md
```

The relevant principle is:

> **Every automated rewrite is itself a code change.**

In particular:

```text
nixfmt
statix fix
deadnix --edit
```

must not be treated as inherently safe.

After an automated mutation:

1. inspect the diff size and scope
2. inspect deleted/added files
3. review semantic changes
4. run evaluation/build checks
5. run `git diff --check`
6. commit only after the resulting state is verified

### API-parameter rule

Unused parameters in ordinary Nix functions are not automatically dead code.

A parameter can be part of an API even when the function body does not reference it.

For example:

```nix
{ lib, port ? null, ... }:
```

may be intentionally supplied by callers.

Therefore `deadnix --edit` must not blindly remove such parameters.

This rule exists because a repository-wide automated cleanup previously removed API parameters from `packages/medinix-cli/cli.nix` and `lib/service-factory.nix`, causing Nix evaluation to fail with unexpected arguments.

The incident is now documented as a concrete case study in the change pipeline.

### Statix W20

`repeated_keys` (W20) is disabled through the repository's `statix.toml` policy where the existing dotted-prefix style is intentional.

The policy avoids invasive restructuring merely to satisfy a stylistic lint rule.

---

# Current state versus planned work

## Implemented and verified

```text
511  Caddy ingress engine
512  Pocket-ID / OIDC service
513  Cloudflare DNS/DDNS
514  ACME DNS-01
515  Blocky (Split-DNS)
516  CrowdSec
517  oauth2-proxy (forward-auth)
518  Landing page
519  ingress guardrails


Security explicit-intent model
Credential separation
Auth contract assertions
VPN identity assertions
Firewall ownership assertions
Automated change pipeline
```

## Formerly planned (now implemented)

```text
516  CrowdSec (implemented — see the slot table above)
517  oauth2-proxy (forward-auth), ADR-51, port/UID 5170 (implemented — see the slot table above)
```

## Runtime verification still required

```text
mediahost deployment
systemd runtime behavior
Caddy live route matrix
ACME issuance/renewal
VPN killswitch behavior
firewall behavior
Split-DNS (Blocky) behavior
WAN/LAN/authentication matrix
```

---

# Relationship to the Unraid edge

The Unraid Caddy configuration and mediNix ingress solve a similar architectural problem but are **different implementations**.

The comparison should therefore be used as a requirements/reference matrix, not as a claim that the two systems are currently feature-identical.

| Concern                       | Unraid edge                              | mediNix                             |
| ----------------------------- | ---------------------------------------- | ----------------------------------- |
| Route inventory               | explicit route files + registry/map      | Nix service declarations + `vhosts` |
| Route generation              | Caddy configuration                      | generated by 511                    |
| WAN/LAN policy                | explicit edge policy                     | `accessGroup` + ingress assertions  |
| Authentication                | forward-auth integration                 | explicit forward-auth contract      |
| DNS                           | Cloudflare                               | 513                                 |
| Certificates                  | Cloudflare DNS-01                        | 514                                 |
| Deployment                    | explicit deploy/validation tooling       | Nix evaluation/build/activation     |
| Docker dependency             | optional/available in surrounding design | none                                |
| Runtime HTTP assertion matrix | implemented externally                   | not yet equivalent                  |
| Red-team mutation suite       | implemented externally                   | not yet equivalent                  |
| Wake-on-demand/Sablier        | optional                                 | not currently planned               |

The Unraid system should therefore not be described as proof that the Nix implementation is already at runtime parity.

Instead:

> **The Unraid edge is a security/architecture reference point. mediNix implements the applicable concepts through declarative Nix/systemd mechanisms. Feature parity is evaluated per control, not claimed globally.**

---

# Design principles

The ingress domain follows six rules:

1. **One service declaration.**
   No parallel application inventories.

2. **Explicit intent.**
   Security-sensitive behavior must be deliberately enabled.

3. **Fail closed.**
   Missing security configuration produces an assertion/error rather than silently weakening the boundary.

4. **Separate ownership.**
   DNS, certificates, authentication, Caddy, and host security have distinct owners.

5. **Data flow over imports.**
   Runtime/evaluation contracts are not artificially represented as Nix module imports.

6. **Verification is layered.**
   Source review, evaluation, build, CI, and runtime are separate evidence levels.

---

# Operational rule

When modifying `51-access`, do not ask:

> “Does this make Caddy work?”

Ask:

> **“Which domain contract changes, who owns that contract, and what evidence proves that the new behavior is correct?”**

That keeps the ingress layer small, composable, auditable, and compatible with the wider mediNix change pipeline.

- **516 CrowdSec** — Edge-IPS: Engine (journald-Acquisition der Caddy-Logs) +
  optionaler Firewall-Bouncer (nur bei `hostIntegration.nftables = "managed"`).
  Ersetzt fail2ban als einzigen Bann-Mechanismus am Rand.
