# _MAP.md — 50-foundation

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-50-foundation](../../docs/adr/ADR-50-foundation.md)

**Kurzrolle:** Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000) als gemeinsame Basis aller Dienste.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [500-host-baseline.nix](500-host-baseline.nix) | host-baseline | mod | 1507 | Host Hygiene, Network & Systemd Journald Baseline | — | [policies](503-policies.nix) | — |
| [501-decimal-engine.nix](501-decimal-engine.nix) | decimal-engine | mod | 287 | Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000) | — | [framework](../lib/framework.nix) | — |
| [502-host.nix](502-host.nix) | host | mod | 375 | Host Settings, Domain Baseline & Chameleon Host Integration | — | — | — |
| [503-policies.nix](503-policies.nix) | policies | mod | 486 | Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei) | — | — | [500-host-baseline.nix](500-host-baseline.nix), [516-crowdsec.nix](../51-access/516-crowdsec.nix), [528-geoip.nix](../52-security/528-geoip.nix) [+18](#volle-rücklinks--3-verbraucher) |
| [504-roles.nix](504-roles.nix) | roles | mod | 125 | Rollen-Preset: medinix.role (none\|minimal\|server\|player\|observer) | — | — | — |
| [505-network-recovery.nix](505-network-recovery.nix) | network-recovery | mod | 1256 | Generic WLAN recovery: powersave, wpa_supplicant runtime, reset, S3 resume | — | — | — |
| [506-smoke-tests.nix](506-smoke-tests.nix) | smoke-tests | mod | 83 | Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start | — | — | — |
| [507-observability-baseline.nix](507-observability-baseline.nix) | observability-baseline | mod | 390 | Generic observability baseline: journal upload and node exporter | — | [framework](../lib/framework.nix) | — |
| [508-cluster-contract.nix](508-cluster-contract.nix) | cluster-contract | mod | 146 | Cluster-Vertrag: gemeinsame Host-Werte fuer Server-, Player- und Observer-Host | — | — | — |
| [509-installer.nix](509-installer.nix) | installer | mod | 855 | Headless WLAN-SSH-USB-Installer | — | — | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [500-host-baseline.nix](500-host-baseline.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [501-decimal-engine.nix](501-decimal-engine.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | [NAVIGATION](../../docs/NAVIGATION.md) |
| [502-host.nix](502-host.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [dry](../../docs/anchors/dry.md), [gof-strategy-pattern](../../docs/anchors/gof-strategy-pattern.md), [deep-modules](../../docs/anchors/deep-modules.md) | intern | [SCRATCHBOARD](../../docs/meta/SCRATCHBOARD.md) |
| [503-policies.nix](503-policies.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [bulkhead](../../docs/anchors/bulkhead.md) | intern | [NAVIGATION](../../docs/NAVIGATION.md), [UPSTREAM-SOURCES](../../docs/UPSTREAM-SOURCES.md) |
| [504-roles.nix](504-roles.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [HOST-PROFILES](../../docs/HOST-PROFILES.md) |
| [505-network-recovery.nix](505-network-recovery.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [506-smoke-tests.nix](506-smoke-tests.nix) | active | [testing-pyramid](../../docs/anchors/testing-pyramid.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — (kein Doku-Link/Backlink) |
| [507-observability-baseline.nix](507-observability-baseline.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [508-cluster-contract.nix](508-cluster-contract.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | intern | [HOST-PROFILES](../../docs/HOST-PROFILES.md) |
| [509-installer.nix](509-installer.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [HOST-PROFILES](../../docs/HOST-PROFILES.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-50-foundation.md](../../docs/adr/ADR-50-foundation.md)
- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** [51-access](../51-access/_MAP.md) · [52-security](../52-security/_MAP.md) · [53-ingestion](../53-ingestion/_MAP.md) · [55-core](../55-core/_MAP.md) · [57-maintenance](../57-maintenance/_MAP.md) · [58-observability](../58-observability/_MAP.md)
- **Genutzte Pakete:** —

### Volle Rücklinks (> 3 Verbraucher)

- [503-policies.nix](503-policies.nix): [500-host-baseline.nix](500-host-baseline.nix), [516-crowdsec.nix](../51-access/516-crowdsec.nix), [528-geoip.nix](../52-security/528-geoip.nix), [538-provisioning.nix](../53-ingestion/538-provisioning.nix), [539-sabnzbd.nix](../53-ingestion/539-sabnzbd.nix), [551-jellyfin.nix](../55-core/551-jellyfin.nix), [552-audiobookshelf.nix](../55-core/552-audiobookshelf.nix), [553-navidrome.nix](../55-core/553-navidrome.nix), [554-seerr.nix](../55-core/554-seerr.nix), [555-readmeabook.nix](../55-core/555-readmeabook.nix), [556-droppedneedle.nix](../55-core/556-droppedneedle.nix), [570-storage.nix](../57-maintenance/570-storage.nix), [571-sqlite-wal.nix](../57-maintenance/571-sqlite-wal.nix), [575-update-notifier.nix](../57-maintenance/575-update-notifier.nix), [576-backup.nix](../57-maintenance/576-backup.nix), [577-hygiene.nix](../57-maintenance/577-hygiene.nix), [583-runtime-guard.nix](../58-observability/583-runtime-guard.nix), [584-post-boot-watchdog.nix](../58-observability/584-post-boot-watchdog.nix), [585-exporters.nix](../58-observability/585-exporters.nix), [arr-factory.nix](../lib/arr-factory.nix), [service-factory.nix](../lib/service-factory.nix)

## Begleitdateien

- [00-gesetz.md](00-gesetz.md) (37K)
- [05-profil.md](05-profil.md) (24K)
- [AGENTS.md](AGENTS.md) (5.7K)
- [BANNED_TECHNOLOGIES.md](BANNED_TECHNOLOGIES.md) (38K)
- [README.md](README.md) (1.0K)
- [banned-ratchet.json](banned-ratchet.json) (65K)
- [banned-ratchet.lock.json](banned-ratchet.lock.json) (9.8K)
- [bloat.json](bloat.json) (0.3K)
- [host-hygiene-rules.json](host-hygiene-rules.json) (4.3K)
- [icons.svg](icons.svg) (31K)
- [programm-register.json](programm-register.json) (38K)
