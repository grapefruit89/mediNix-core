# _MAP.md — 56-player

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-56-exposition](../../docs/adr/ADR-56-exposition.md)

**Kurzrolle:** Player-Domäne — LAN-only TV-Kiosk und Player-Apps (Fladder, Moonfin, Moonlight, YouTube).

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [560-player-kiosk.nix](560-player-kiosk.nix) | player-kiosk | mod | 735 | TV-Kiosk-Player (Wayland Labwc, LAN-only) | player | [50-foundation-gpu](../lib/gpu.nix) | [561-moonlight.nix](561-moonlight.nix), [562-youtube.nix](562-youtube.nix), [563-fladder.nix](563-fladder.nix) [+1](#volle-rücklinks--3-verbraucher) |
| [561-moonlight.nix](561-moonlight.nix) | moonlight | mod | 196 | Moonlight — Sunshine-Streaming im Wayland-Kiosk | moonlight | [player](560-player-kiosk.nix), [version-ratchet](../lib/version-ratchet.nix) | — |
| [562-youtube.nix](562-youtube.nix) | youtube | mod | 42 | YouTube — VacuumTube im Wayland-Kiosk | youtube | [player](560-player-kiosk.nix) | — |
| [563-fladder.nix](563-fladder.nix) | fladder | mod | 73 | Fladder — Jellyfin-Client im Wayland-Kiosk | fladder | [player](560-player-kiosk.nix), [version-ratchet](../lib/version-ratchet.nix) | — |
| [564-moonfin.nix](564-moonfin.nix) | moonfin | mod | 72 | Moonfin — Jellyfin-Client im Wayland-Kiosk | moonfin | [player](560-player-kiosk.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [560-player-kiosk.nix](560-player-kiosk.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), `blast-radius` | intern | — (kein Doku-Link/Backlink) |
| [561-moonlight.nix](561-moonlight.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md) | [moonlight-stream/moonlight-qt](https://github.com/moonlight-stream/moonlight-qt) · [releases](https://github.com/moonlight-stream/moonlight-qt/releases) · pkg:`moonlight-qt` | — (kein Doku-Link/Backlink) |
| [562-youtube.nix](562-youtube.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — (kein Doku-Link/Backlink) |
| [563-fladder.nix](563-fladder.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md) | [DonutWare/Fladder](https://github.com/DonutWare/Fladder) · [releases](https://github.com/DonutWare/Fladder/releases) · pkg:`fladder` | — (kein Doku-Link/Backlink) |
| [564-moonfin.nix](564-moonfin.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — (kein Doku-Link/Backlink) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-56-exposition.md](../../docs/adr/ADR-56-exposition.md)
- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

### Volle Rücklinks (> 3 Verbraucher)

- [560-player-kiosk.nix](560-player-kiosk.nix): [561-moonlight.nix](561-moonlight.nix), [562-youtube.nix](562-youtube.nix), [563-fladder.nix](563-fladder.nix), [564-moonfin.nix](564-moonfin.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (3.3K)
- [README.md](README.md) (3.4K)
