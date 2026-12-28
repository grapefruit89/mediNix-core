# _MAP.md — 53-ingestion

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-53-ingestion](../../docs/adr/ADR-53-ingestion.md)

**Kurzrolle:** Beschaffung — Indexer-Anbindung und die *arr-Suite für Suche, Überwachung und Download-Aufträge.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [531-core-arrs.nix](531-core-arrs.nix) | core-arrs | mod | 92 | Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536) | core-arrs, sonarr, radarr, prowlarr | [arr-factory](../lib/arr-factory.nix), [programm-register](../lib/programm-register.nix) | — |
| [534-readarr.nix](534-readarr.nix) | readarr | mod | 43 | Readarr — Book Management (53-ingestion, Service 534) | readarr | [arr-factory](../lib/arr-factory.nix), [programm-register](../lib/programm-register.nix) | — |
| [535-lidarr.nix](535-lidarr.nix) | lidarr | mod | 43 | Lidarr — Music Download Manager (53-ingestion, Service 535) | lidarr | [arr-factory](../lib/arr-factory.nix), [programm-register](../lib/programm-register.nix) | — |
| [537-recyclarr.nix](537-recyclarr.nix) | recyclarr | mod | 301 | Recyclarr - TRaSH-Guides Sync (Declarative) | recyclarr | [framework](../lib/framework.nix), [version-ratchet](../lib/version-ratchet.nix) | — |
| [538-provisioning.nix](538-provisioning.nix) | provisioning | mod | 566 | Arr API provisioning oneshot | provisioning | [policies](../50-foundation/503-policies.nix) | — |
| [539-sabnzbd.nix](539-sabnzbd.nix) | sabnzbd | mod | 404 | SABnzbd — Usenet Downloader (Optimized with RestrictNetworkInterfaces) | sabnzbd | [policies](../50-foundation/503-policies.nix), [creds-helper](../lib/creds.nix), [framework](../lib/framework.nix), [ingress-access](../lib/ingress-access.nix), [programm-register](../lib/programm-register.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [531-core-arrs.nix](531-core-arrs.nix) | active | [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md), [dry](../../docs/anchors/dry.md) | intern | [SKILL](../../docs/agents/02-medinix-core/medinix-core/SKILL.md) |
| [534-readarr.nix](534-readarr.nix) | active | [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [Readarr/Readarr](https://github.com/Readarr/Readarr) · [releases](https://github.com/Readarr/Readarr/releases) · pkg:`readarr` | — (kein Doku-Link/Backlink) |
| [535-lidarr.nix](535-lidarr.nix) | active | [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [Lidarr/Lidarr](https://github.com/Lidarr/Lidarr) · [releases](https://github.com/Lidarr/Lidarr/releases) · pkg:`lidarr` | — (kein Doku-Link/Backlink) |
| [537-recyclarr.nix](537-recyclarr.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [ssot-principle](../../docs/anchors/ssot-principle.md) | [recyclarr/recyclarr](https://github.com/recyclarr/recyclarr) · [releases](https://github.com/recyclarr/recyclarr/releases) · pkg:`recyclarr` | — (kein Doku-Link/Backlink) |
| [538-provisioning.nix](538-provisioning.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | — (kein Doku-Link/Backlink) |
| [539-sabnzbd.nix](539-sabnzbd.nix) | active | [bulkhead](../../docs/anchors/bulkhead.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [least-privilege](../../docs/anchors/least-privilege.md) | [sabnzbd/sabnzbd](https://github.com/sabnzbd/sabnzbd) · [releases](https://github.com/sabnzbd/sabnzbd/releases) · pkg:`sabnzbd` | [05-profil](../../docs/gesetz/05-profil.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-53-ingestion.md](../../docs/adr/ADR-53-ingestion.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/arr-provision](../../packages/arr-provision/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (4.0K)
- [README.md](README.md) (4.9K)
- [acquisition-snippet.md](acquisition-snippet.md) (7.4K)
- [data/README.md](data/README.md) (0.5K)
- [data/radarr-custom-formats.json](data/radarr-custom-formats.json) (229K)
- [data/radarr-profiles.json](data/radarr-profiles.json) (49K)
- [data/sonarr-custom-formats.json](data/sonarr-custom-formats.json) (185K)
- [data/sonarr-profiles.json](data/sonarr-profiles.json) (27K)
