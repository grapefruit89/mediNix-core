# _MAP.md — 55-core

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-55-core](../../docs/adr/ADR-55-core.md)

**Kurzrolle:** Der Kern des Systems — Wiedergabe und Anfrage, paarweise.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [551-jellyfin.nix](551-jellyfin.nix) | jellyfin | mod | 483 | Jellyfin — Media Playback | jellyfin | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [50-foundation-gpu](../lib/gpu.nix) | — |
| [552-audiobookshelf.nix](552-audiobookshelf.nix) | audiobookshelf | mod | 204 | Audiobookshelf | audiobookshelf | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix) | — |
| [553-navidrome.nix](553-navidrome.nix) | navidrome | mod | 247 | Navidrome — Music Server | navidrome | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix) | — |
| [554-seerr.nix](554-seerr.nix) | seerr | mod | 152 | Seerr — Request Management (55-core, Service 554) | seerr | [policies](../50-foundation/503-policies.nix) | — |
| [555-readmeabook.nix](555-readmeabook.nix) | readmeabook | mod | 327 | ReadMeABook — Audiobook Requests (Next.js + Prisma) | readmeabook | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix) | — |
| [556-droppedneedle.nix](556-droppedneedle.nix) | droppedneedle | mod | 246 | DroppedNeedle — Music Requests & Library | droppedneedle | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix) | — |
| [557-player.nix](557-player.nix) | player | mod | 277 | Jellyfin TV-Kiosk-Player (Wayland cage + jellyfin-desktop) | player | [50-foundation-gpu](../lib/gpu.nix) | [558-moonlight.nix](558-moonlight.nix) |
| [558-moonlight.nix](558-moonlight.nix) | moonlight | mod | 407 | Moonlight-Kiosk (Sunshine-Streaming im mediNix-Player) | moonlight | [player](557-player.nix) | — |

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
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [551-jellyfin-tuning-and-spindown.md](551-jellyfin-tuning-and-spindown.md) (23K)
- [AGENTS.md](AGENTS.md) (8.6K)
- [README.md](README.md) (5.5K)
- [data/jellyfin-branding.xml](data/jellyfin-branding.xml) (0.4K)
- [data/jellyfin-dlna.xml](data/jellyfin-dlna.xml) (0.7K)
- [data/jellyfin-encoding.xml](data/jellyfin-encoding.xml) (2.7K)
- [data/jellyfin-network.xml](data/jellyfin-network.xml) (0.8K)
- [data/jellyfin-sso-auth.xml](data/jellyfin-sso-auth.xml) (2.2K)
- [data/jellyfin-system.xml](data/jellyfin-system.xml) (2.6K)
