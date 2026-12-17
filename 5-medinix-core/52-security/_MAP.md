# _MAP.md — 52-security

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-52-security](../../docs/adr/ADR-52-security.md)

**Kurzrolle:** Fundamentale Host-Sicherheit — sealed systemd-Credentials, Break-glass-Zugang, WireGuard/VPN-Confinement und additive Host-Härtung.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [520-core-security.nix](520-core-security.nix) | core-security | mod | 244 | Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2 | — | [framework](../50-core/500-framework.nix) | — |
| [521-creds.nix](521-creds.nix) | creds | mod | 249 | Sealed-only systemd-creds contract | creds | [creds-helper](creds.nix) | — |
| [525-vpn.nix](525-vpn.nix) | vpn | mod | 505 | WireGuard Interface, Policy Routing & Killswitch (52-security) | vpn | [framework](../50-core/500-framework.nix) | — |
| [526-zonen.nix](526-zonen.nix) | zonen | draft | 353 | Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad | zonen | — | — |
| [527-ssh-guard.nix](527-ssh-guard.nix) | ssh-guard | mod | 360 | SSH-Aussperrschutz: Assertions für Port, Key und Policy | ssh-guard | — | — |
| [528-geoip.nix](528-geoip.nix) | geoip | mod | 209 | GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern | geoip | [policies](../50-core/503-policies.nix) | — |
| [creds.nix](creds.nix) | creds-helper | lib | 69 | systemd-creds path contract | creds-helper, 52-security/creds | — | [521-creds.nix](521-creds.nix), [541-sabnzbd.nix](../54-processing/541-sabnzbd.nix), [551-jellyfin.nix](../55-core/551-jellyfin.nix) [+4](#volle-rücklinks--3-verbraucher) |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [520-core-security.nix](520-core-security.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — |
| [521-creds.nix](521-creds.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | — |
| [525-vpn.nix](525-vpn.nix) | active | [bulkhead](../../docs/anchors/bulkhead.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | — |
| [526-zonen.nix](526-zonen.nix) | draft | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [527-ssh-guard.nix](527-ssh-guard.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | — |
| [528-geoip.nix](528-geoip.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [creds.nix](creds.nix) | active | [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), `single-source-of-truth` | intern | [ADR-52](../../docs/adr/ADR-52-security.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-52-security.md](../../docs/adr/ADR-52-security.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md)
- **Eingehende Dekaden:** [54-processing](../54-processing/_MAP.md) · [55-core](../55-core/_MAP.md)
- **Genutzte Pakete:** [packages/geoip-allow](../../packages/geoip-allow/default.nix)

### Volle Rücklinks (> 3 Verbraucher)

- [creds.nix](creds.nix): [521-creds.nix](521-creds.nix), [541-sabnzbd.nix](../54-processing/541-sabnzbd.nix), [551-jellyfin.nix](../55-core/551-jellyfin.nix), [552-audiobookshelf.nix](../55-core/552-audiobookshelf.nix), [553-navidrome.nix](../55-core/553-navidrome.nix), [555-readmeabook.nix](../55-core/555-readmeabook.nix), [556-droppedneedle.nix](../55-core/556-droppedneedle.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.1K)
- [README.md](README.md) (9.6K)
- [security-snippet.md](security-snippet.md) (9.7K)
