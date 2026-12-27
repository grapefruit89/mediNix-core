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

# Weitere Architektur

Modulgrenzen, detaillierte Modulnotizen, Verifikationsstatus und Designregeln
stehen in [ARCH-51-access-modules](../../docs/arch/ARCH-51-access-modules.md).
