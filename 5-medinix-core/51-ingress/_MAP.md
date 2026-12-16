# _MAP.md — 51-ingress

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Ingress und Edge — Reverse Proxy, OIDC-Identität, DNS, Zertifikate und Schutz der Außengrenze.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [511-caddy.nix](511-caddy.nix) | caddy | mod | 618 | Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon) | [framework](../50-core/500-framework.nix), [ingress-access](ingress-access.nix), [service-factory](../50-core/service-factory.nix) | [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [519-ingress-guardrails.nix](519-ingress-guardrails.nix) |
| [512-pocket-id.nix](512-pocket-id.nix) | pocket-id | mod | 248 | Pocket ID — self-hosted OIDC IdP (native systemd) | [ingress-access](ingress-access.nix), [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [513-ddns.nix](513-ddns.nix) | ddns | mod | 507 | Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511) | [service-factory](../50-core/service-factory.nix), [ingress-access](ingress-access.nix) | [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) |
| [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) | router-adapter-speedport | mod | 213 | Speedport Smart 4 — Router-Adapter für 513-ddns | [ddns](513-ddns.nix) | — |
| [514-acme.nix](514-acme.nix) | acme | mod | 131 | Flake-managed ACME (Lego) with Cloudflare DNS-01 | — | — |
| [515-blocky.nix](515-blocky.nix) | blocky | mod | 230 | Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi) | [framework](../50-core/500-framework.nix), [service-factory](../50-core/service-factory.nix) | — |
| [516-crowdsec.nix](516-crowdsec.nix) | crowdsec | mod | 299 | CrowdSec — Edge-IPS (Engine + Firewall-Bouncer) | [framework](../50-core/500-framework.nix), [ingress-access](ingress-access.nix), [service-factory](../50-core/service-factory.nix), [caddy](511-caddy.nix) | — |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | oauth2-proxy | mod | 199 | oauth2-proxy — forward-auth bridge to the IdP (ADR-51) | [framework](../50-core/500-framework.nix) | — |
| [518-landingpage.nix](518-landingpage.nix) | landingpage | mod | 172 | Family icon page — HTML organ of 511 | [caddy](511-caddy.nix), [ingress-access](ingress-access.nix) | — |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | ingress-guardrails | mod | 110 | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) | [caddy](511-caddy.nix) | — |
| [ingress-access.nix](ingress-access.nix) | ingress-access | lib | 97 | Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt) | — | [511-caddy.nix](511-caddy.nix), [512-pocket-id.nix](512-pocket-id.nix), [513-ddns.nix](513-ddns.nix) [+3](#volle-rücklinks--3-verbraucher) |

## Querverbindungen

- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md)
- **Eingehende Dekaden:** [53-acquisition](../53-acquisition/_MAP.md)
- **Genutzte Pakete:** [packages/overlook](../../packages/overlook/default.nix)

### Volle Rücklinks (> 3 Verbraucher)

- [ingress-access.nix](ingress-access.nix): [511-caddy.nix](511-caddy.nix), [512-pocket-id.nix](512-pocket-id.nix), [513-ddns.nix](513-ddns.nix), [516-crowdsec.nix](516-crowdsec.nix), [518-landingpage.nix](518-landingpage.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix)

## Begleitdateien

- [510-ingress-SERVICE.md](510-ingress-SERVICE.md) (9.9K)
- [AGENTS.md](AGENTS.md) (9.4K)
- [README.md](README.md) (24K)
