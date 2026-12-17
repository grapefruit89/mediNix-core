# _MAP.md — 55-core

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-55-core](../../docs/adr/ADR-55-core.md)

**Kurzrolle:** Der Kern des Systems — Wiedergabe und Anfrage, paarweise.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [551-jellyfin.nix](551-jellyfin.nix) | jellyfin | mod | 479 | Jellyfin — Media Playback | jellyfin | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix), [50-core-gpu](../50-core/gpu.nix), [creds-helper](../52-security/creds.nix) | — |
| [552-audiobookshelf.nix](552-audiobookshelf.nix) | audiobookshelf | mod | 198 | Audiobookshelf | audiobookshelf | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix), [creds-helper](../52-security/creds.nix) | — |
| [553-navidrome.nix](553-navidrome.nix) | navidrome | mod | 225 | Navidrome — Music Server | navidrome | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix), [creds-helper](../52-security/creds.nix) | — |
| [554-seerr.nix](554-seerr.nix) | seerr | mod | 137 | Seerr — Request Management (55-core, Service 554) | seerr | [policies](../50-core/503-policies.nix) | — |
| [555-readmeabook.nix](555-readmeabook.nix) | readmeabook | mod | 235 | ReadMeABook — Audiobook Requests (Next.js + Prisma) | readmeabook | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix), [creds-helper](../52-security/creds.nix) | — |
| [556-droppedneedle.nix](556-droppedneedle.nix) | droppedneedle | mod | 160 | DroppedNeedle — Music Requests & Library | droppedneedle | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix), [creds-helper](../52-security/creds.nix) | — |
| [557-player.nix](557-player.nix) | player | mod | 222 | Jellyfin TV-Kiosk-Player (Wayland cage + jellyfin-desktop) | player | [50-core-gpu](../50-core/gpu.nix) | [558-moonlight.nix](558-moonlight.nix) |
| [558-moonlight.nix](558-moonlight.nix) | moonlight | mod | 409 | Moonlight-Kiosk (Sunshine-Streaming im mediNix-Player) | moonlight | [player](557-player.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [551-jellyfin.nix](551-jellyfin.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [jellyfin/jellyfin](https://github.com/jellyfin/jellyfin) · [releases](https://github.com/jellyfin/jellyfin/releases) · pkg:`jellyfin` | — |
| [552-audiobookshelf.nix](552-audiobookshelf.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [advplyr/audiobookshelf](https://github.com/advplyr/audiobookshelf) · [releases](https://github.com/advplyr/audiobookshelf/releases) · pkg:`audiobookshelf` | — |
| [553-navidrome.nix](553-navidrome.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [navidrome/navidrome](https://github.com/navidrome/navidrome) · [releases](https://github.com/navidrome/navidrome/releases) · pkg:`navidrome` | — |
| [554-seerr.nix](554-seerr.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [seerr-team/seerr](https://github.com/seerr-team/seerr) · [releases](https://github.com/seerr-team/seerr/releases) | — |
| [555-readmeabook.nix](555-readmeabook.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [kikootwo/ReadMeABook](https://github.com/kikootwo/ReadMeABook) · [releases](https://github.com/kikootwo/ReadMeABook/releases) | — |
| [556-droppedneedle.nix](556-droppedneedle.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [DroppedNeedle/DroppedNeedle](https://github.com/DroppedNeedle/DroppedNeedle) · [releases](https://github.com/DroppedNeedle/DroppedNeedle/releases) | — |
| [557-player.nix](557-player.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), `blast-radius` | intern | — |
| [558-moonlight.nix](558-moonlight.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md) | [moonlight-stream/moonlight-qt](https://github.com/moonlight-stream/moonlight-qt) · [releases](https://github.com/moonlight-stream/moonlight-qt/releases) · pkg:`moonlight-qt` | — |

## Querverbindungen

- **Dekaden-ADR:** [ADR-55-core.md](../../docs/adr/ADR-55-core.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md) · [52-security](../52-security/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [551-jellyfin-tuning-and-spindown.md](551-jellyfin-tuning-and-spindown.md) (23K)
- [AGENTS.md](AGENTS.md) (6.4K)
- [README.md](README.md) (4.6K)
- [data/jellyfin-branding.xml](data/jellyfin-branding.xml) (0.4K)
- [data/jellyfin-dlna.xml](data/jellyfin-dlna.xml) (0.7K)
- [data/jellyfin-encoding.xml](data/jellyfin-encoding.xml) (2.7K)
- [data/jellyfin-network.xml](data/jellyfin-network.xml) (0.8K)
- [data/jellyfin-sso-auth.xml](data/jellyfin-sso-auth.xml) (2.2K)
- [data/jellyfin-system.xml](data/jellyfin-system.xml) (2.6K)
