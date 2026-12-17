# _MAP.md — 51-ingress

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-51-ingress](../../docs/adr/ADR-51-ingress.md)

**Kurzrolle:** Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [511-caddy.nix](511-caddy.nix) | caddy | mod | 632 | Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon) | caddy | [framework](../50-core/500-framework.nix), [ingress-access](ingress-access.nix), [service-factory](../50-core/service-factory.nix) | [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [519-ingress-guardrails.nix](519-ingress-guardrails.nix) |
| [512-pocket-id.nix](512-pocket-id.nix) | pocket-id | mod | 258 | Pocket ID — self-hosted OIDC IdP (native systemd) | pocket-id | [ingress-access](ingress-access.nix), [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [513-ddns.nix](513-ddns.nix) | ddns | mod | 507 | Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511) | ddns | [service-factory](../50-core/service-factory.nix), [ingress-access](ingress-access.nix), [framework](../50-core/500-framework.nix) | [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) |
| [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) | router-adapter-speedport | mod | 213 | Speedport Smart 4 — Router-Adapter für 513-ddns | router-adapter-speedport | [ddns](513-ddns.nix) | — |
| [514-acme.nix](514-acme.nix) | acme | mod | 149 | Flake-managed ACME (Lego) with Cloudflare DNS-01 | acme | — | — |
| [515-blocky.nix](515-blocky.nix) | blocky | mod | 235 | Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi) | blocky | [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [516-crowdsec.nix](516-crowdsec.nix) | crowdsec | mod | 299 | CrowdSec — Edge-IPS (Engine + Firewall-Bouncer) | crowdsec | [framework](../50-core/500-framework.nix), [ingress-access](ingress-access.nix), [service-factory](../50-core/service-factory.nix), [caddy](511-caddy.nix) | — |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | oauth2-proxy | mod | 200 | oauth2-proxy — forward-auth bridge to the IdP (ADR-51) | oauth2-proxy | [framework](../50-core/500-framework.nix) | — |
| [518-landingpage.nix](518-landingpage.nix) | landingpage | mod | 172 | Family icon page — HTML organ of 511 | landingpage | [caddy](511-caddy.nix), [ingress-access](ingress-access.nix) | — |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | ingress-guardrails | mod | 110 | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) | ingress-guardrails | [caddy](511-caddy.nix) | — |
| [ingress-access.nix](ingress-access.nix) | ingress-access | lib | 97 | Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt) | ingress-access, 51-ingress/ingress-access | — | [511-caddy.nix](511-caddy.nix), [512-pocket-id.nix](512-pocket-id.nix), [513-ddns.nix](513-ddns.nix) [+4](#volle-rücklinks--3-verbraucher) |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [511-caddy.nix](511-caddy.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | [caddyserver/caddy](https://github.com/caddyserver/caddy) · [releases](https://github.com/caddyserver/caddy/releases) · pkg:`caddy` | — |
| [512-pocket-id.nix](512-pocket-id.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | [pocket-id/pocket-id](https://github.com/pocket-id/pocket-id) · [releases](https://github.com/pocket-id/pocket-id/releases) · pkg:`pocket-id` | — |
| [513-ddns.nix](513-ddns.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | — |
| [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [defensive-programming](../../docs/anchors/defensive-programming.md) | intern | — |
| [514-acme.nix](514-acme.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | — |
| [515-blocky.nix](515-blocky.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | [0xERR0R/blocky](https://github.com/0xERR0R/blocky) · [releases](https://github.com/0xERR0R/blocky/releases) · pkg:`blocky` | — |
| [516-crowdsec.nix](516-crowdsec.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | [crowdsecurity/crowdsec](https://github.com/crowdsecurity/crowdsec) · [releases](https://github.com/crowdsecurity/crowdsec/releases) · pkg:`crowdsec` | — |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [deep-modules](../../docs/anchors/deep-modules.md) | [oauth2-proxy/oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) · [releases](https://github.com/oauth2-proxy/oauth2-proxy/releases) · pkg:`oauth2-proxy` | — |
| [518-landingpage.nix](518-landingpage.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [gof-template-method-pattern](../../docs/anchors/gof-template-method-pattern.md) | intern | — |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [ingress-access.nix](ingress-access.nix) | active | `single-source-of-truth`, [dry](../../docs/anchors/dry.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | [ADR-51](../../docs/adr/ADR-51-ingress.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-51-ingress.md](../../docs/adr/ADR-51-ingress.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md)
- **Eingehende Dekaden:** [53-acquisition](../53-acquisition/_MAP.md) · [58-observability](../58-observability/_MAP.md)
- **Genutzte Pakete:** [packages/overlook](../../packages/overlook/default.nix)

### Volle Rücklinks (> 3 Verbraucher)

- [ingress-access.nix](ingress-access.nix): [511-caddy.nix](511-caddy.nix), [512-pocket-id.nix](512-pocket-id.nix), [513-ddns.nix](513-ddns.nix), [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix), [581-ntfy.nix](../58-observability/581-ntfy.nix)

## Begleitdateien

- [51-ingress-bundle.md](51-ingress-bundle.md) (194K)
- [510-ingress-SERVICE.md](510-ingress-SERVICE.md) (9.9K)
- [AGENTS.md](AGENTS.md) (9.3K)
- [README.md](README.md) (24K)
- [ingress-snippet.md](ingress-snippet.md) (21K)
