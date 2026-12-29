# _MAP.md — 52-security

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-52-security](../../docs/adr/ADR-52-security.md)

**Kurzrolle:** Fundamentale Host-Sicherheit — sealed systemd-Credentials, Break-glass-Zugang, WireGuard/VPN-Confinement und additive Host-Härtung.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [520-core-security.nix](520-core-security.nix) | core-security | mod | 274 | Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2 | — | [framework](../lib/framework.nix) | — |
| [521-creds.nix](521-creds.nix) | creds | mod | 813 | Sealed-only systemd-creds contract | creds | [creds-helper](../lib/creds.nix) | — |
| [522-deploy-lockdown.nix](522-deploy-lockdown.nix) | deploy-lockdown | mod | 289 | Signierte Einbahnstrassen-Deploy- und Lockdown-Schicht | deploy-lockdown | — | — |
| [525-vpn.nix](525-vpn.nix) | vpn | mod | 534 | WireGuard Interface, Policy Routing & Killswitch (52-security) | vpn | [framework](../lib/framework.nix) | — |
| [526-zonen.nix](526-zonen.nix) | zonen | draft | 367 | Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad | zonen | — | — |
| [527-ssh-guard.nix](527-ssh-guard.nix) | ssh-guard | mod | 380 | SSH-Aussperrschutz: Assertions für Port, Key und Policy | ssh-guard | — | — |
| [528-geoip.nix](528-geoip.nix) | geoip | mod | 369 | GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern | geoip | [policies](../50-foundation/503-policies.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [520-core-security.nix](520-core-security.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — (kein Doku-Link/Backlink) |
| [521-creds.nix](521-creds.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [NAVIGATION](../../docs/NAVIGATION.md), [ADR-52-security](../../docs/adr/ADR-52-security.md), [credential-audit-2026-12-22](../../docs/audit/2026-12/credential-audit-2026-12-22.md) |
| [522-deploy-lockdown.nix](522-deploy-lockdown.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [525-vpn.nix](525-vpn.nix) | active | [bulkhead](../../docs/anchors/bulkhead.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [526-zonen.nix](526-zonen.nix) | draft | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — (kein Doku-Link/Backlink) |
| [527-ssh-guard.nix](527-ssh-guard.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [528-geoip.nix](528-geoip.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-52-security.md](../../docs/adr/ADR-52-security.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/geoip-allow](../../packages/geoip-allow/default.nix) · [packages/overlook](../../packages/overlook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.2K)
- [README.md](README.md) (19K)
- [security-wissensbasis.md](security-wissensbasis.md) (10K)
