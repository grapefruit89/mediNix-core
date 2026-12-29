# _MAP.md — 51-access

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-51-access](../../docs/adr/ADR-51-access.md)

**Kurzrolle:** Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [511-caddy.nix](511-caddy.nix) | caddy | mod | 499 | Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon) | caddy | [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix), [service-factory](../lib/service-factory.nix), [caddy-render](../lib/caddy-render.nix), [programm-register](../lib/programm-register.nix) | [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [519-ingress-guardrails.nix](519-ingress-guardrails.nix) |
| [512-pocket-id.nix](512-pocket-id.nix) | pocket-id | mod | 330 | Pocket ID — self-hosted OIDC IdP (native systemd) | pocket-id | [ingress-access](../lib/ingress-access.nix), [framework](../lib/framework.nix), [service-factory](../lib/service-factory.nix), [programm-register](../lib/programm-register.nix) | — |
| [513-cloudflare-dns.nix](513-cloudflare-dns.nix) | cloudflare-dns | mod | 703 | Anchor DDNS — wan A + explicit WAN-only CNAMEs (organ of 511) | ddns | [service-factory](../lib/service-factory.nix), [ingress-access](../lib/ingress-access.nix), [framework](../lib/framework.nix) | [router-adapter-speedport.nix](../lib/router-adapter-speedport.nix) |
| [514-acme.nix](514-acme.nix) | acme | mod | 201 | Flake-managed ACME (Lego) with Cloudflare DNS-01 | acme | — | — |
| [515-blocky.nix](515-blocky.nix) | blocky | mod | 488 | Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi) | blocky | [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix), [service-factory](../lib/service-factory.nix), [programm-register](../lib/programm-register.nix) | — |
| [516-crowdsec.nix](516-crowdsec.nix) | crowdsec | mod | 666 | CrowdSec — Edge-IPS (Engine + Firewall-Bouncer) | crowdsec | [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix), [service-factory](../lib/service-factory.nix), [caddy](511-caddy.nix), [policies](../50-foundation/503-policies.nix), [programm-register](../lib/programm-register.nix) | — |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | oauth2-proxy | mod | 310 | oauth2-proxy — forward-auth bridge to the IdP (ADR-51) | oauth2-proxy | [framework](../lib/framework.nix), [programm-register](../lib/programm-register.nix) | — |
| [518-landingpage.nix](518-landingpage.nix) | landingpage | mod | 188 | Family icon page — HTML organ of 511 | landingpage | [caddy](511-caddy.nix), [ingress-access](../lib/ingress-access.nix) | — |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | ingress-guardrails | mod | 253 | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) | ingress-guardrails | [caddy](511-caddy.nix), [ingress-access](../lib/ingress-access.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [511-caddy.nix](511-caddy.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | [caddyserver/caddy](https://github.com/caddyserver/caddy) · [releases](https://github.com/caddyserver/caddy/releases) · pkg:`caddy` | [NAVIGATION](../../docs/NAVIGATION.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md), [05-profil](../../docs/gesetz/05-profil.md) |
| [512-pocket-id.nix](512-pocket-id.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | [pocket-id/pocket-id](https://github.com/pocket-id/pocket-id) · [releases](https://github.com/pocket-id/pocket-id/releases) · pkg:`pocket-id` | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md), [NIX-DATEI-REZEPT](../../docs/meta/NIX-DATEI-REZEPT.md) |
| [513-cloudflare-dns.nix](513-cloudflare-dns.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [514-acme.nix](514-acme.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [515-blocky.nix](515-blocky.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | [0xERR0R/blocky](https://github.com/0xERR0R/blocky) · [releases](https://github.com/0xERR0R/blocky/releases) · pkg:`blocky` | [ARCH-51-access-modules](../../docs/arch/ARCH-51-access-modules.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [516-crowdsec.nix](516-crowdsec.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | [crowdsecurity/crowdsec](https://github.com/crowdsecurity/crowdsec) · [releases](https://github.com/crowdsecurity/crowdsec/releases) · pkg:`crowdsec` | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [deep-modules](../../docs/anchors/deep-modules.md) | [oauth2-proxy/oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) · [releases](https://github.com/oauth2-proxy/oauth2-proxy/releases) · pkg:`oauth2-proxy` | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md), [NIX-DATEI-REZEPT](../../docs/meta/NIX-DATEI-REZEPT.md) |
| [518-landingpage.nix](518-landingpage.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [gof-template-method-pattern](../../docs/anchors/gof-template-method-pattern.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-51-access.md](../../docs/adr/ADR-51-access.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [510-ingress-SERVICE.md](510-ingress-SERVICE.md) (11K)
- [AGENTS.md](AGENTS.md) (11K)
- [README.md](README.md) (7.0K)
- [ingress-wissensbasis.md](ingress-wissensbasis.md) (22K)
- [phishing-army-extended.txt](phishing-army-extended.txt) (3119K)
- [wan-policy.json](wan-policy.json) (0.7K)
