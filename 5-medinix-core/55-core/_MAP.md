# _MAP.md — 55-core

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Der Kern des Systems — Wiedergabe und Anfrage, paarweise.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [551-jellyfin.nix](551-jellyfin.nix) | jellyfin | mod | 442 | Jellyfin — Media Playback | — | — |
| [552-audiobookshelf.nix](552-audiobookshelf.nix) | audiobookshelf | mod | 196 | Audiobookshelf | — | — |
| [553-navidrome.nix](553-navidrome.nix) | navidrome | mod | 225 | Navidrome — Music Server | — | — |
| [554-seerr.nix](554-seerr.nix) | seerr | mod | 136 | Seerr — Request Management (55-core, Service 554) | — | — |
| [555-readmeabook.nix](555-readmeabook.nix) | readmeabook | mod | 235 | ReadMeABook — Audiobook Requests (Next.js + Prisma) | — | — |
| [556-droppedneedle.nix](556-droppedneedle.nix) | droppedneedle | mod | 160 | DroppedNeedle — Music Requests & Library | — | — |
| [557-player.nix](557-player.nix) | player | mod | 210 | Jellyfin TV-Kiosk-Player (Wayland cage + jellyfin-desktop) | — | — |

## Querverbindungen

- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [551-jellyfin-tuning-and-spindown.md](551-jellyfin-tuning-and-spindown.md) (23K)
- [AGENTS.md](AGENTS.md) (6.3K)
- [README.md](README.md) (4.6K)
- [data/jellyfin-branding.xml](data/jellyfin-branding.xml) (0.4K)
- [data/jellyfin-dlna.xml](data/jellyfin-dlna.xml) (0.7K)
- [data/jellyfin-encoding.xml](data/jellyfin-encoding.xml) (2.7K)
- [data/jellyfin-network.xml](data/jellyfin-network.xml) (0.7K)
- [data/jellyfin-sso-auth.xml](data/jellyfin-sso-auth.xml) (2.2K)
- [data/jellyfin-system.xml](data/jellyfin-system.xml) (2.6K)
