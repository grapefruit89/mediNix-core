# _MAP.md — 57-maintenance

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-57-maintenance](../../docs/adr/ADR-57-maintenance.md)

**Kurzrolle:** Wartung — Provisionierung, Backup, Drift- und Müll-Erkennung, Updates und Speicher-Tiering.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [570-storage.nix](570-storage.nix) | storage | mod | 564 | Storage Tiering, Spindown, Power-Logging & Piggyback-Mover (57-maintenance) | — | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix) | — |
| [571-sqlite-wal.nix](571-sqlite-wal.nix) | sqlite-wal | mod | 122 | SQLite WAL Tuning + batch TRUNCATE/optimize | sqlite-wal | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix) | — |
| [574-doctor.nix](574-doctor.nix) | doctor | mod | 103 | Doctor-Pilot: medinix-ops Soll/Ist-Check (lesend, JSON) | — | — | — |
| [575-update-notifier.nix](575-update-notifier.nix) | update-notifier | mod | 78 | Update Notifier — checks mediNix-core flake for new version, notifies via ntfy | update-notifier | [policies](../50-foundation/503-policies.nix) | — |
| [576-backup.nix](576-backup.nix) | backup | mod | 390 | Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop) | backup | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix), [version-ratchet](../lib/version-ratchet.nix) | — |
| [577-hygiene.nix](577-hygiene.nix) | hygiene | mod | 232 | System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance) | hygiene | [policies](../50-foundation/503-policies.nix), [framework](../lib/framework.nix) | — |
| [578-admin-triggers.nix](578-admin-triggers.nix) | admin-triggers | mod | 87 | Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo) | admin-triggers | — | — |
| [579-jellyfin-delete-sync.nix](579-jellyfin-delete-sync.nix) | jellyfin-delete-sync | mod | 183 | Jellyfin Delete Sync — ItemDeleted raeumt Radarr/Sonarr/Seerr auf | jellyfin-delete-sync | [framework](../lib/framework.nix), [service-factory](../lib/service-factory.nix) | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [570-storage.nix](570-storage.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [ADR-54-processing](../../docs/adr/ADR-54-processing.md), [ADR-57-maintenance](../../docs/adr/ADR-57-maintenance.md), [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [571-sqlite-wal.nix](571-sqlite-wal.nix) | active | [defensive-programming](../../docs/anchors/defensive-programming.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [574-doctor.nix](574-doctor.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [design-by-contract](../../docs/anchors/design-by-contract.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [575-update-notifier.nix](575-update-notifier.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [andon](../../docs/anchors/andon.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [576-backup.nix](576-backup.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [577-hygiene.nix](577-hygiene.nix) | active | [defensive-programming](../../docs/anchors/defensive-programming.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |
| [578-admin-triggers.nix](578-admin-triggers.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md) | intern | — (kein Doku-Link/Backlink) |
| [579-jellyfin-delete-sync.nix](579-jellyfin-delete-sync.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | [script-inventory-2026-12-29](../../docs/audit/script-inventory-2026-12-29.md) |

## Querverbindungen

- **Dekaden-ADR:** [ADR-57-maintenance.md](../../docs/adr/ADR-57-maintenance.md)
- **Ausgehende Dekaden:** [50-foundation](../50-foundation/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** [packages/jellyfin-delete-sync](../../packages/jellyfin-delete-sync/default.nix) · [packages/medinix-ops](../../packages/medinix-ops/default.nix)

## Begleitdateien

- [573-maintainerr.placeholder.md](573-maintainerr.placeholder.md) (0.7K)
- [AGENTS.md](AGENTS.md) (3.5K)
- [README.md](README.md) (2.8K)
- [STORAGE-PANZERBAND.md](STORAGE-PANZERBAND.md) (6.6K)
