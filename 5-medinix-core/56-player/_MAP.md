# _MAP.md — 56-player

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-56-exposition](../../docs/adr/ADR-56-exposition.md)

**Kurzrolle:** Player-Domäne — LAN-only TV-Kiosk und Player-Apps (Fladder, Moonfin, Moonlight, YouTube).

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [561-player.nix](561-player.nix) | player | mod | 390 | TV-Kiosk-Player (Wayland Labwc, LAN-only) | player | [50-foundation-gpu](../lib/gpu.nix), [version-ratchet](../lib/version-ratchet.nix) | [562-moonlight.nix](562-moonlight.nix) |
| [562-moonlight.nix](562-moonlight.nix) | moonlight | mod | 605 | Player-Modi, Modus-Umschalter und Moonlight-Konfiguration | moonlight | [player](561-player.nix), [version-ratchet](../lib/version-ratchet.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [561-player.nix](561-player.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), `blast-radius` | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [562-moonlight.nix](562-moonlight.nix) | active | [separation-of-concerns](../../docs/anchors/separation-of-concerns.md), [least-privilege](../../docs/anchors/least-privilege.md) | [moonlight-stream/moonlight-qt](https://github.com/moonlight-stream/moonlight-qt) · [releases](https://github.com/moonlight-stream/moonlight-qt/releases) · pkg:`moonlight-qt` | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-56-exposition.md](../../docs/adr/ADR-56-exposition.md)
- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [AGENTS.md](AGENTS.md) (2.8K)
- [README.md](README.md) (3.0K)
