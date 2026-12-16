# _MAP.md — 51-ingress

[← _MAP.md](../_MAP.md)

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

| Datei | Art | Zeilen | Titel | provides / requires |
|---|---|---:|---|---|
| [511-caddy.nix](511-caddy.nix) | mod | 618 | Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon) | → caddy · ← framework, ingress-access, service-factory |
| [512-pocket-id.nix](512-pocket-id.nix) | mod | 248 | Pocket ID — self-hosted OIDC IdP (native systemd) | → pocket-id · ← ingress-access, framework, service-factory |
| [513-ddns.nix](513-ddns.nix) | mod | 507 | Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511) | → ddns · ← service-factory, ingress-access |
| [513-router-adapter-speedport.nix](513-router-adapter-speedport.nix) | mod | 213 | Speedport Smart 4 — Router-Adapter für 513-ddns | → router-adapter-speedport · ← ddns |
| [514-acme.nix](514-acme.nix) | mod | 131 | Flake-managed ACME (Lego) with Cloudflare DNS-01 | → acme |
| [515-blocky.nix](515-blocky.nix) | mod | 230 | Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi) | → blocky · ← framework, service-factory |
| [516-crowdsec.nix](516-crowdsec.nix) | mod | 299 | CrowdSec — Edge-IPS (Engine + Firewall-Bouncer) | → crowdsec · ← framework, ingress-access, service-factory, caddy |
| [517-oauth2-proxy.nix](517-oauth2-proxy.nix) | mod | 199 | oauth2-proxy — forward-auth bridge to the IdP (ADR-51) | → oauth2-proxy · ← framework |
| [518-landingpage.nix](518-landingpage.nix) | mod | 172 | Family icon page — HTML organ of 511 | → landingpage · ← caddy, ingress-access |
| [519-ingress-guardrails.nix](519-ingress-guardrails.nix) | mod | 110 | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) | → ingress-guardrails · ← caddy |
| [ingress-access.nix](ingress-access.nix) | lib | 97 | Ein Produzent fuer die effektive vHost-Exposure (Vhost-Override gewinnt) | → ingress-access, 51-ingress/ingress-access |

> **Begleitdateien:** `510-ingress-SERVICE.md` (9.9K) · `AGENTS.md` (9.4K) · `README.md` (24K)
