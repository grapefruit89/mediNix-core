# _MAP.md — 57-maintenance

[← _MAP.md](../_MAP.md)

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

| Datei | Art | Zeilen | Titel | provides / requires |
|---|---|---:|---|---|
| [570-storage.nix](570-storage.nix) | mod | 563 | Storage Tiering, Spindown, Power-Logging & Piggyback-Mover (57-maintenance) | — |
| [571-sqlite-wal.nix](571-sqlite-wal.nix) | mod | 168 | SQLite WAL High-Performance Tuning + periodic Checkpoints | → sqlite-wal |
| [575-update-notifier.nix](575-update-notifier.nix) | mod | 69 | Update Notifier — checks mediNix-core flake for new version, notifies via ntfy | → update-notifier |
| [576-backup.nix](576-backup.nix) | mod | 311 | Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop) | → backup |
| [577-hygiene.nix](577-hygiene.nix) | mod | 192 | System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance) | → hygiene |
| [578-admin-triggers.nix](578-admin-triggers.nix) | mod | 86 | Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo) | → admin-triggers |

> **Begleitdateien:** `573-maintainerr.placeholder.md` (0.4K) · `AGENTS.md` (3.2K) · `README.md` (2.8K) · `STORAGE-PANZERBAND.md` (6.6K)
