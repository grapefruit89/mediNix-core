---
id: ADR-513
title: "DNS & TLS-Zertifikate: Direct A-Records, Lego DNS-01 & Token-Isolation"
domain: 51
status: active
complexity: 2
last_reviewed: 2026-11-27
tags:
  - cloudflare
  - dns
  - acme
  - tls
  - lego
  - ingress
anchors:
  - least-privilege
  - defense-in-depth
  - separation-of-concerns
  - fail-closed
links:
  adr: ADR-0000 (Dezimalrahmen), ADR-511 (Caddy Ingress), ADR-521 (Secrets)
supersedes: ["ADR-514", "ADR-51-split-dns-note"]
---

# ADR-513: DNS & TLS-Zertifikate — Direct A-Records, Lego DNS-01 & Token-Isolation

## Kontext
Für den sicheren Zugriff auf Homelab-Dienste über vollqualifizierte Hostnamen (`*.example.com`) sind zwei externe Schnittstellen zu Cloudflare erforderlich:
1. **Namensauflösung (DDNS):** Bekanntgabe der dynamischen öffentlichen IP des Routers für eingehende WAN-Verbindungen.
2. **TLS-Verschlüsselung (ACME):** Ausstellung gültiger Zertifikate (inklusive Wildcard `*.example.com`) ohne offenen Port 80.

## Entscheidung

### 1. Direct A-Records (Gray Cloud / No Proxy) (**`separation-of-concerns`**)
- Cloudflare fungiert **ausschließlich als autoritativer DNS-Server** (graue Wolke / Proxy disabled).
- Alle Subdomains verweisen per A/AAAA-Record direkt auf die Heim-IP.
- **Vorteile:**
  - Keine Cloudflare-Bandbreitenbeschränkungen oder ToS-Konflikte bei hochbitratigem Video-Streaming (Jellyfin).
  - Maximale LAN-Übertragungsrate ohne Hairpin-Traffic über externe CDN-Knoten.

### 2. TLS-Ausstellung via Lego & Cloudflare DNS-01 (**`defense-in-depth`**)
- Die Zertifikatsausstellung erfolgt über **Lego** (NixOS ACME-Stack) mittels **Cloudflare DNS-01 Challenge**.
- DNS-01 ist das einzige Verfahren, das Wildcard-Zertifikate ausstellt, ohne Port 80 am Router ins Internet exponieren zu müssen.
- Auslieferung als Unit-Template `acme-<host>`, gehärtet über das systemd `network`-Profil.

### 3. Strikte Token-Trennung (**`least-privilege`**)
- **Zwei unabhängige Tokens:** DDNS (`513-ddns`) und ACME (`514-acme`) nutzen ausnahmslos **getrennte Cloudflare API-Tokens**.
- **Minimaler Scope:** Der ACME-Token besitzt ausschließlich Rechte für `Zone:DNS:Edit` auf die TXT-Records (`_acme-challenge`). Ein Kompromiss des DDNS-Updates kann niemals die Zertifikatsausstellung kompromittieren.

### 4. Keine Klartext-Secrets im Nix-Store (**`fail-closed`**)
- **Kein `tokenFile`:** Die API-Tokens werden zur Laufzeit ausschließlich als **sealed Credentials** (`LoadCredentialEncrypted`, ADR-521) in den Service injiziert.
- Secret-freie Umgebungsvariablen (DNS-Resolver-Einstellungen, TTLs) werden sauber von sensiblen Tokens getrennt.

## Konsequenzen
- **Sicherheit:** Minimaler Blast-Radius durch separierte Tokens; null Secrets im world-readable Nix-Store.
- **Wartbarkeit:** Ein Zonen-Token deckt alle Wildcard-Vhosts ab; neue Dienste erfordern keine neuen TLS-Zertifikatsanforderungen.
