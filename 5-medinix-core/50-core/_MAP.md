# _MAP.md — 50-core

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-50-core](../../docs/adr/ADR-50-core.md)

**Kurzrolle:** Fundament-Domäne — Host-Baseline und der **Dezimalrahmen** (ADR-0000) als gemeinsame Basis aller Dienste.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [500-host-baseline.nix](500-host-baseline.nix) | host-baseline | mod | 2519 | Host Hygiene & Systemd Journald Baseline | — | — | — |
| [501-decimal-engine.nix](501-decimal-engine.nix) | decimal-engine | mod | 194 | Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000) | — | [framework](framework.nix) | — |
| [502-host.nix](502-host.nix) | host | mod | 343 | Host Settings, Domain Baseline & Chameleon Host Integration (50-core) | — | — | — |
| [503-policies.nix](503-policies.nix) | policies | mod | 567 | Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei) | — | — | [service-factory.nix](service-factory.nix), [528-geoip.nix](../52-security/528-geoip.nix), [538-provisioning.nix](../53-acquisition/538-provisioning.nix) [+16](#volle-rücklinks--3-verbraucher) |
| [504-roles.nix](504-roles.nix) | roles | mod | 71 | Rollen-Preset: medinix.role (none\|minimal\|server\|player) | — | — | — |
| [506-smoke-tests.nix](506-smoke-tests.nix) | smoke-tests | mod | 160 | Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start | — | [framework](framework.nix) | — |
| [508-cluster-contract.nix](508-cluster-contract.nix) | cluster-contract | mod | 109 | Cluster-Vertrag: gemeinsame Host-Werte fuer Server- und Player-Host | — | — | — |
| [509-installer.nix](509-installer.nix) | installer | mod | 707 | Headless WLAN-SSH-USB-Installer | — | — | — |
| [framework.nix](framework.nix) | framework | lib | 333 | Dezimalrahmen + Registry + Manifest-Schema (eine Datei) | — | — | [501-decimal-engine.nix](501-decimal-engine.nix), [506-smoke-tests.nix](506-smoke-tests.nix), [service-contract.nix](service-contract.nix) [+31](#volle-rücklinks--3-verbraucher) |
| [gpu.nix](gpu.nix) | 50-core-gpu | lib | 271 | GPU hardware acceleration abstraction | gpuLib | — | [551-jellyfin.nix](../55-core/551-jellyfin.nix), [557-player.nix](../55-core/557-player.nix) |
| [repl.nix](repl.nix) | repl | lib | 34 | Nix-REPL mit gepinnten nixpkgs | — | — | — |
| [service-contract.nix](service-contract.nix) | service-contract | lib | 504 | Manifest-Schema und Compliance-Assertions | — | [framework](framework.nix) | — |
| [service-factory.nix](service-factory.nix) | service-factory | lib | 247 | Systemd-native Service Factory (mkService, isolation=systemd-only) | mkService | [policies](503-policies.nix), [framework](framework.nix) | [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [513-ddns.nix](../51-ingress/513-ddns.nix) [+6](#volle-rücklinks--3-verbraucher) |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [500-host-baseline.nix](500-host-baseline.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — |
| [501-decimal-engine.nix](501-decimal-engine.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | — |
| [502-host.nix](502-host.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [dry](../../docs/anchors/dry.md), [gof-strategy-pattern](../../docs/anchors/gof-strategy-pattern.md), [deep-modules](../../docs/anchors/deep-modules.md) | intern | — |
| [503-policies.nix](503-policies.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md), [bulkhead](../../docs/anchors/bulkhead.md) | intern | — |
| [504-roles.nix](504-roles.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | — |
| [506-smoke-tests.nix](506-smoke-tests.nix) | active | [testing-pyramid](../../docs/anchors/testing-pyramid.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — |
| [508-cluster-contract.nix](508-cluster-contract.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [separation-of-concerns](../../docs/anchors/separation-of-concerns.md) | intern | — |
| [509-installer.nix](509-installer.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | — |
| [framework.nix](framework.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [dry](../../docs/anchors/dry.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [mece](../../docs/anchors/mece.md) | intern | [ADR-0000](../../docs/adr/ADR-0000-dezimalrahmen-verfassung.md) |
| [gpu.nix](gpu.nix) | active | `abstraction`, [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md), [dry](../../docs/anchors/dry.md) | intern | [ADR-0000](../../docs/adr/ADR-0000-dezimalrahmen-verfassung.md) |
| [repl.nix](repl.nix) | active | `developer-experience`, [dry](../../docs/anchors/dry.md), [unix-philosophy](../../docs/anchors/unix-philosophy.md) | intern | [ADR-0000](../../docs/adr/ADR-0000-dezimalrahmen-verfassung.md) |
| [service-contract.nix](service-contract.nix) | active | [design-by-contract](../../docs/anchors/design-by-contract.md), [poka-yoke](../../docs/anchors/poka-yoke.md), `single-source-of-truth`, `fail-loud` | intern | [ADR-0010](../../docs/adr/ADR-0010-api-vs-filesystem.md) |
| [service-factory.nix](service-factory.nix) | active | [gof-factory-method-pattern](../../docs/anchors/gof-factory-method-pattern.md), [dry](../../docs/anchors/dry.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [ADR-0000](../../docs/adr/ADR-0000-dezimalrahmen-verfassung.md), [ADR-50](../../docs/adr/ADR-50-core.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-50-core.md](../../docs/adr/ADR-50-core.md)
- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** [51-ingress](../51-ingress/_MAP.md) · [52-security](../52-security/_MAP.md) · [53-acquisition](../53-acquisition/_MAP.md) · [54-processing](../54-processing/_MAP.md) · [55-core](../55-core/_MAP.md) · [57-maintenance](../57-maintenance/_MAP.md) · [58-observability](../58-observability/_MAP.md) · [59-guardrails](../59-guardrails/_MAP.md)
- **Genutzte Pakete:** [packages/droppedneedle](../../packages/droppedneedle/default.nix) · [packages/overlook](../../packages/overlook/default.nix) · [packages/readmeabook](../../packages/readmeabook/default.nix)

### Volle Rücklinks (> 3 Verbraucher)

- [503-policies.nix](503-policies.nix): [service-factory.nix](service-factory.nix), [528-geoip.nix](../52-security/528-geoip.nix), [538-provisioning.nix](../53-acquisition/538-provisioning.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix), [541-sabnzbd.nix](../54-processing/541-sabnzbd.nix), [551-jellyfin.nix](../55-core/551-jellyfin.nix), [552-audiobookshelf.nix](../55-core/552-audiobookshelf.nix), [553-navidrome.nix](../55-core/553-navidrome.nix), [554-seerr.nix](../55-core/554-seerr.nix), [555-readmeabook.nix](../55-core/555-readmeabook.nix), [556-droppedneedle.nix](../55-core/556-droppedneedle.nix), [570-storage.nix](../57-maintenance/570-storage.nix), [571-sqlite-wal.nix](../57-maintenance/571-sqlite-wal.nix), [575-update-notifier.nix](../57-maintenance/575-update-notifier.nix), [576-backup.nix](../57-maintenance/576-backup.nix), [577-hygiene.nix](../57-maintenance/577-hygiene.nix), [583-runtime-guard.nix](../58-observability/583-runtime-guard.nix), [584-post-boot-watchdog.nix](../58-observability/584-post-boot-watchdog.nix), [585-exporters.nix](../58-observability/585-exporters.nix)
- [framework.nix](framework.nix): [501-decimal-engine.nix](501-decimal-engine.nix), [506-smoke-tests.nix](506-smoke-tests.nix), [service-contract.nix](service-contract.nix), [service-factory.nix](service-factory.nix), [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [513-ddns.nix](../51-ingress/513-ddns.nix), [515-blocky.nix](../51-ingress/515-blocky.nix), [516-crowdsec.nix](../51-ingress/516-crowdsec.nix), [517-oauth2-proxy.nix](../51-ingress/517-oauth2-proxy.nix), [520-core-security.nix](../52-security/520-core-security.nix), [525-vpn.nix](../52-security/525-vpn.nix), [537-recyclarr.nix](../53-acquisition/537-recyclarr.nix), [538-provisioning.nix](../53-acquisition/538-provisioning.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix), [551-jellyfin.nix](../55-core/551-jellyfin.nix), [552-audiobookshelf.nix](../55-core/552-audiobookshelf.nix), [553-navidrome.nix](../55-core/553-navidrome.nix), [555-readmeabook.nix](../55-core/555-readmeabook.nix), [556-droppedneedle.nix](../55-core/556-droppedneedle.nix), [570-storage.nix](../57-maintenance/570-storage.nix), [571-sqlite-wal.nix](../57-maintenance/571-sqlite-wal.nix), [575-update-notifier.nix](../57-maintenance/575-update-notifier.nix), [576-backup.nix](../57-maintenance/576-backup.nix), [577-hygiene.nix](../57-maintenance/577-hygiene.nix), [581-ntfy.nix](../58-observability/581-ntfy.nix), [582-gatus.nix](../58-observability/582-gatus.nix), [583-runtime-guard.nix](../58-observability/583-runtime-guard.nix), [584-post-boot-watchdog.nix](../58-observability/584-post-boot-watchdog.nix), [586-vpn-selftest.nix](../58-observability/586-vpn-selftest.nix), [587-disk-health.nix](../58-observability/587-disk-health.nix), [589-overlook.nix](../58-observability/589-overlook.nix), [591-cross-domain.nix](../59-guardrails/591-cross-domain.nix), [592-architecture-guardrails.nix](../59-guardrails/592-architecture-guardrails.nix)
- [service-factory.nix](service-factory.nix): [511-caddy.nix](../51-ingress/511-caddy.nix), [512-pocket-id.nix](../51-ingress/512-pocket-id.nix), [513-ddns.nix](../51-ingress/513-ddns.nix), [515-blocky.nix](../51-ingress/515-blocky.nix), [516-crowdsec.nix](../51-ingress/516-crowdsec.nix), [arr-factory.nix](../53-acquisition/arr-factory.nix), [581-ntfy.nix](../58-observability/581-ntfy.nix), [582-gatus.nix](../58-observability/582-gatus.nix), [589-overlook.nix](../58-observability/589-overlook.nix)

## Begleitdateien

- [AGENTS.md](AGENTS.md) (5.9K)
- [BANNED_TECHNOLOGIES.md](BANNED_TECHNOLOGIES.md) (31K)
- [README.md](README.md) (1.0K)
- [banned-ratchet.json](banned-ratchet.json) (48K)
- [banned-ratchet.lock.json](banned-ratchet.lock.json) (7.7K)
- [host-hygiene-rules.json](host-hygiene-rules.json) (3.2K)
