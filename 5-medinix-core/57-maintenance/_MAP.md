# _MAP.md — 57-maintenance

[← Hauptkarte](../_MAP.md) · [Module & Libs](#module--libs) · [Querverbindungen](#querverbindungen) · [Begleitdateien](#begleitdateien) · [Upstreams](../_QUELLEN.md)

**Kurzrolle:** Wartung — Provisionierung, Backup, Drift- und Müll-Erkennung, Updates und Speicher-Tiering.

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

## Module & Libs

| Datei | ID | Art | Z | Titel | Nutzt (→) | Genutzt von (←) |
|---|---|---|---:|---|---|---|
| [570-storage.nix](570-storage.nix) | storage | mod | 563 | Storage Tiering, Spindown, Power-Logging & Piggyback-Mover (57-maintenance) | — | — |
| [571-sqlite-wal.nix](571-sqlite-wal.nix) | sqlite-wal | mod | 168 | SQLite WAL High-Performance Tuning + periodic Checkpoints | — | — |
| [575-update-notifier.nix](575-update-notifier.nix) | update-notifier | mod | 69 | Update Notifier — checks mediNix-core flake for new version, notifies via ntfy | — | — |
| [576-backup.nix](576-backup.nix) | backup | mod | 311 | Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop) | — | — |
| [577-hygiene.nix](577-hygiene.nix) | hygiene | mod | 192 | System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance) | — | — |
| [578-admin-triggers.nix](578-admin-triggers.nix) | admin-triggers | mod | 86 | Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo) | — | — |

## Querverbindungen

- **Ausgehende Dekaden:** —
- **Eingehende Dekaden:** —
- **Genutzte Pakete:** —

## Begleitdateien

- [573-maintainerr.placeholder.md](573-maintainerr.placeholder.md) (0.4K)
- [AGENTS.md](AGENTS.md) (3.2K)
- [README.md](README.md) (2.8K)
- [STORAGE-PANZERBAND.md](STORAGE-PANZERBAND.md) (6.6K)
