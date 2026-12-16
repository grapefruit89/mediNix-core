# _MAP.md — 57-maintenance

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Metadaten-Header](#metadaten-header) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md) · [ADR-57-maintenance](../../docs/adr/ADR-57-maintenance.md)

**Kurzrolle:** Wartung — Provisionierung, Backup, Drift- und Müll-Erkennung, Updates und Speicher-Tiering.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Bietet (provides) | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|---|
| [570-storage.nix](570-storage.nix) | storage | mod | 563 | Storage Tiering, Spindown, Power-Logging & Piggyback-Mover (57-maintenance) | — | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [571-sqlite-wal.nix](571-sqlite-wal.nix) | sqlite-wal | mod | 168 | SQLite WAL High-Performance Tuning + periodic Checkpoints | sqlite-wal | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [575-update-notifier.nix](575-update-notifier.nix) | update-notifier | mod | 69 | Update Notifier — checks mediNix-core flake for new version, notifies via ntfy | update-notifier | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [576-backup.nix](576-backup.nix) | backup | mod | 311 | Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop) | backup | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [577-hygiene.nix](577-hygiene.nix) | hygiene | mod | 192 | System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance) | hygiene | [framework](../50-core/500-framework.nix), [policies](../50-core/503-policies.nix) | — |
| [578-admin-triggers.nix](578-admin-triggers.nix) | admin-triggers | mod | 86 | Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo) | admin-triggers | — | — |

## Metadaten-Header

| Datei | Status | Anchors | Upstream / Paket | Doku & Links |
|---|---|---|---|---|
| [570-storage.nix](570-storage.nix) | active | [ssot-principle](../../docs/anchors/ssot-principle.md), [poka-yoke](../../docs/anchors/poka-yoke.md), [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |
| [571-sqlite-wal.nix](571-sqlite-wal.nix) | active | [defensive-programming](../../docs/anchors/defensive-programming.md), [site-reliability-engineering](../../docs/anchors/site-reliability-engineering.md) | intern | — |
| [575-update-notifier.nix](575-update-notifier.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [andon](../../docs/anchors/andon.md) | intern | — |
| [576-backup.nix](576-backup.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md), [defense-in-depth](../../docs/anchors/defense-in-depth.md) | intern | — |
| [577-hygiene.nix](577-hygiene.nix) | active | [defensive-programming](../../docs/anchors/defensive-programming.md), [poka-yoke](../../docs/anchors/poka-yoke.md) | intern | — |
| [578-admin-triggers.nix](578-admin-triggers.nix) | active | [least-privilege](../../docs/anchors/least-privilege.md) | intern | — |

## Querverbindungen

- **Dekaden-ADR:** [ADR-57-maintenance.md](../../docs/adr/ADR-57-maintenance.md)
- **Ausgehende Dekaden:** [50-core](../50-core/_MAP.md)
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [573-maintainerr.placeholder.md](573-maintainerr.placeholder.md) (0.4K)
- [AGENTS.md](AGENTS.md) (3.2K)
- [README.md](README.md) (2.8K)
- [STORAGE-PANZERBAND.md](STORAGE-PANZERBAND.md) (6.6K)
