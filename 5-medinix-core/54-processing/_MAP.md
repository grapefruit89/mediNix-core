# _MAP.md — 54-processing

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-54-processing](../../docs/adr/ADR-54-processing.md)

**Kurzrolle:** Processing — Usenet-Download und das Verschieben von Medien zwischen Speicher-Tiers.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [539-sabnzbd.nix](../53-ingestion/539-sabnzbd.nix) | sabnzbd | mod | 355 | SABnzbd — Usenet Downloader (Optimized with RestrictNetworkInterfaces) | sabnzbd | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [539-sabnzbd.nix](../53-ingestion/539-sabnzbd.nix) | active | [bulkhead](../../docs/anchors/bulkhead.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | [sabnzbd/sabnzbd](https://github.com/sabnzbd/sabnzbd) · [releases](https://github.com/sabnzbd/sabnzbd/releases) · pkg:`sabnzbd` | — |

## Querverbindungen

- **Dekaden-ADR:** [ADR-54-processing.md](../../docs/adr/ADR-54-processing.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [5-medinix-core-bundle.md](5-medinix-core-bundle.md) (23K)
- [AGENTS.md](AGENTS.md) (2.5K)
- [README.md](README.md) (4.0K)
