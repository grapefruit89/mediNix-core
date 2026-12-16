# _MAP.md — 53-acquisition

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Beschaffung — Indexer-Anbindung und die *arr-Suite für Suche, Überwachung und Download-Aufträge.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [531-core-arrs.nix](531-core-arrs.nix) | core-arrs | mod | 85 | Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536) | [arr-factory](arr-factory.nix) | — |
| [534-readarr.nix](534-readarr.nix) | readarr | mod | 34 | Readarr — Book Management (53-acquisition, Service 534) | [arr-factory](arr-factory.nix) | — |
| [535-lidarr.nix](535-lidarr.nix) | lidarr | mod | 34 | Lidarr — Music Download Manager (53-acquisition, Service 535) | [arr-factory](arr-factory.nix) | — |
| [537-recyclarr.nix](537-recyclarr.nix) | recyclarr | mod | 221 | Recyclarr - TRaSH-Guides Sync (Declarative) | [framework](../50-core/500-framework.nix) | — |
| [538-provisioning.nix](538-provisioning.nix) | provisioning | mod | 260 | Arr API provisioning oneshot | — | — |
| [arr-factory.nix](arr-factory.nix) | arr-factory | lib | 327 | Servarr-Factory: Modul-Factory + .NET-Env + API-Key-Sync (eine Datei) | [50-core/500-framework](../50-core/500-framework.nix), [50-core/service-factory](../50-core/service-factory.nix), [50-core/503-policies](../50-core/503-policies.nix), [51-ingress/ingress-access](../51-ingress/ingress-access.nix) | [531-core-arrs.nix](531-core-arrs.nix), [534-readarr.nix](534-readarr.nix), [535-lidarr.nix](535-lidarr.nix) |

## Querverbindungen

- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md) · [51-ingress](../51-ingress/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/arr-provision](../../packages/arr-provision/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (4.5K)
- [README.md](README.md) (4.6K)
- [data/radarr-custom-formats.json](data/radarr-custom-formats.json) (229K)
- [data/radarr-profiles.json](data/radarr-profiles.json) (49K)
- [data/sonarr-custom-formats.json](data/sonarr-custom-formats.json) (185K)
- [data/sonarr-profiles.json](data/sonarr-profiles.json) (27K)
