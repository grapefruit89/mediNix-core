# _MAP.md — 55-core

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-55-core](../../docs/adr/ADR-55-core.md)

**Kurzrolle:** Der Kern des Systems — Wiedergabe und Anfrage, paarweise.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [551-jellyfin.nix](551-jellyfin.nix) | jellyfin | mod | 771 | Jellyfin — Media Playback | jellyfin | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [50-foundation-gpu](../lib/gpu.nix), [programm-register](../lib/programm-register.nix) | — |
| [552-audiobookshelf.nix](552-audiobookshelf.nix) | audiobookshelf | mod | 232 | Audiobookshelf | audiobookshelf | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [programm-register](../lib/programm-register.nix) | — |
| [553-navidrome.nix](553-navidrome.nix) | navidrome | mod | 253 | Navidrome — Music Server | navidrome | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [programm-register](../lib/programm-register.nix) | — |
| [554-seerr.nix](554-seerr.nix) | seerr | mod | 165 | Seerr — Request Management (55-core, Service 554) | seerr | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix), [programm-register](../lib/programm-register.nix) | — |
| [555-readmeabook.nix](555-readmeabook.nix) | readmeabook | mod | 371 | ReadMeABook — Audiobook Requests (Next.js + Prisma) | readmeabook | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix), [programm-register](../lib/programm-register.nix) | — |
| [556-droppedneedle.nix](556-droppedneedle.nix) | droppedneedle | mod | 256 | DroppedNeedle — Music Requests & Library | droppedneedle | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix), [programm-register](../lib/programm-register.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [551-jellyfin.nix](551-jellyfin.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [jellyfin/jellyfin](https://github.com/jellyfin/jellyfin) · [releases](https://github.com/jellyfin/jellyfin/releases) · pkg:`jellyfin` | [UPSTREAM-SOURCES](../../docs/UPSTREAM-SOURCES.md), [Dienstmodul-Muster](../../docs/arch/Dienstmodul-Muster.md), [PROGRAMM-INDEX](../../docs/arch/PROGRAMM-INDEX.md) |
| [552-audiobookshelf.nix](552-audiobookshelf.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [advplyr/audiobookshelf](https://github.com/advplyr/audiobookshelf) · [releases](https://github.com/advplyr/audiobookshelf/releases) · pkg:`audiobookshelf` | — (kein Doku-Link/Backlink) |
| [553-navidrome.nix](553-navidrome.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [navidrome/navidrome](https://github.com/navidrome/navidrome) · [releases](https://github.com/navidrome/navidrome/releases) · pkg:`navidrome` | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [554-seerr.nix](554-seerr.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [seerr-team/seerr](https://github.com/seerr-team/seerr) · [releases](https://github.com/seerr-team/seerr/releases) | [ADR-56-exposition](../../docs/adr/ADR-56-exposition.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [555-readmeabook.nix](555-readmeabook.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [kikootwo/ReadMeABook](https://github.com/kikootwo/ReadMeABook) · [releases](https://github.com/kikootwo/ReadMeABook/releases) | [ADR-56-exposition](../../docs/adr/ADR-56-exposition.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [556-droppedneedle.nix](556-droppedneedle.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [DroppedNeedle/DroppedNeedle](https://github.com/DroppedNeedle/DroppedNeedle) · [releases](https://github.com/DroppedNeedle/DroppedNeedle/releases) | [ADR-56-exposition](../../docs/adr/ADR-56-exposition.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-55-core.md](../../docs/adr/ADR-55-core.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [551-jellyfin-tuning-and-spindown.md](551-jellyfin-tuning-and-spindown.md) (23K)
- [AGENTS.md](AGENTS.md) (9.0K)
- [README.md](README.md) (7.0K)
- [data/jellyfin-branding.xml](data/jellyfin-branding.xml) (0.4K)
- [data/jellyfin-dlna.xml](data/jellyfin-dlna.xml) (0.7K)
- [data/jellyfin-encoding.xml](data/jellyfin-encoding.xml) (2.7K)
- [data/jellyfin-network.xml](data/jellyfin-network.xml) (0.8K)
- [data/jellyfin-sso-auth.xml](data/jellyfin-sso-auth.xml) (2.2K)
- [data/jellyfin-system.xml](data/jellyfin-system.xml) (2.6K)
