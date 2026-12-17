# _MAP.md — 53-acquisition

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-53-acquisition](../../docs/adr/ADR-53-acquisition.md)

**Kurzrolle:** Beschaffung — Indexer-Anbindung und die *arr-Suite für Suche, Überwachung und Download-Aufträge.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [531-core-arrs.nix](531-core-arrs.nix) | core-arrs | mod | 85 | Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536) | core-arrs | [arr-factory](arr-factory.nix) | — |
| [534-readarr.nix](534-readarr.nix) | readarr | mod | 34 | Readarr — Book Management (53-acquisition, Service 534) | readarr | [arr-factory](arr-factory.nix) | — |
| [535-lidarr.nix](535-lidarr.nix) | lidarr | mod | 34 | Lidarr — Music Download Manager (53-acquisition, Service 535) | lidarr | [arr-factory](arr-factory.nix) | — |
| [537-recyclarr.nix](537-recyclarr.nix) | recyclarr | mod | 276 | Recyclarr - TRaSH-Guides Sync (Declarative) | recyclarr | [framework](../50-core/500-framework.nix) | — |
| [538-provisioning.nix](538-provisioning.nix) | provisioning | mod | 269 | Arr API provisioning oneshot | provisioning | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [arr-factory.nix](arr-factory.nix) | arr-factory | lib | 331 | Servarr-Factory: Modul-Factory + .NET-Env + API-Key-Sync (eine Datei) | arr-factory, 53-acquisition/arr-factory, arr-module, arr-settings, arr-key-sync | [50-core/500-framework](../50-core/500-framework.nix), [50-core/service-factory](../50-core/service-factory.nix), [50-core/503-policies](../50-core/503-policies.nix), [51-ingress/ingress-access](../51-ingress/ingress-access.nix) | [531-core-arrs.nix](531-core-arrs.nix), [534-readarr.nix](534-readarr.nix), [535-lidarr.nix](535-lidarr.nix) |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [531-core-arrs.nix](531-core-arrs.nix) | active | [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md), [dry](../../docs/anchors/dry.md) | intern | — |
| [534-readarr.nix](534-readarr.nix) | active | [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [Readarr/Readarr](https://github.com/Readarr/Readarr) · [releases](https://github.com/Readarr/Readarr/releases) · pkg:`readarr` | — |
| [535-lidarr.nix](535-lidarr.nix) | active | [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | [Lidarr/Lidarr](https://github.com/Lidarr/Lidarr) · [releases](https://github.com/Lidarr/Lidarr/releases) · pkg:`lidarr` | — |
| [537-recyclarr.nix](537-recyclarr.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [ssot-principle](../../docs/anchors/ssot-principle.md) | [recyclarr/recyclarr](https://github.com/recyclarr/recyclarr) · [releases](https://github.com/recyclarr/recyclarr/releases) · pkg:`recyclarr` | — |
| [538-provisioning.nix](538-provisioning.nix) | active | [poka-yoke](../../docs/anchors/poka-yoke.md), [design-by-contract](../../docs/anchors/design-by-contract.md) | intern | — |
| [arr-factory.nix](arr-factory.nix) | active | [gof-factory-method-pattern](../../docs/anchors/gof-factory-method-pattern.md), [dry](../../docs/anchors/dry.md), [twelve-factor-app](../../docs/anchors/twelve-factor-app.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [ADR-53](../../docs/adr/ADR-53-acquisition.md), [ADR-50](../../docs/adr/ADR-50-core.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-53-acquisition.md](../../docs/adr/ADR-53-acquisition.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md) · [51-ingress](../51-ingress/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/arr-provision](../../packages/arr-provision/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (4.5K)
- [README.md](README.md) (4.9K)
- [acquisition-snippet.md](acquisition-snippet.md) (7.4K)
- [data/README.md](data/README.md) (0.5K)
- [data/radarr-custom-formats.json](data/radarr-custom-formats.json) (229K)
- [data/radarr-profiles.json](data/radarr-profiles.json) (49K)
- [data/sonarr-custom-formats.json](data/sonarr-custom-formats.json) (185K)
- [data/sonarr-profiles.json](data/sonarr-profiles.json) (27K)
