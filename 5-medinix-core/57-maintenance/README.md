---
id: 57-maintenance
title: Maintenance Domain
description: Cross-cutting background maintenance tasks, DB optimization, and backups.
aliases: [Maintenance, Optimization]
tags: [architecture, medinix, maintenance, sqlite, vacuum]
anchors: [lifecycle-management, garbage-collection, defensive-programming, poka-yoke, single-source-of-truth]
---

# 57-maintenance: Maintenance Domain

The **Maintenance Domain** (Domain 57) acts as the janitor of mediNix-core. It hosts cross-cutting background jobs that ensure the system remains fast, clean, and reliable over long periods of uptime.

These tasks typically do not serve users or acquire media directly; instead, they operate on the state left behind by other domains.

## ⚓ Semantic Anchors

- **`Lifecycle Management` / `Garbage Collection`:** Continuous cleaning of transient files, cache rot, and orphaned assets.
- **`Defensive Programming` / `Poka-Yoke`:** Safe state flushing (WAL checkpoints) ensuring zero DB corruption on host power events.
- **`Single Source of Truth`:** Declarative backup manifests and storage path contracts.

## 🎯 Core Responsibilities

1. **Database Optimization:** Keeping SQLite databases across all domains in peak condition.
2. **Backup & Restore-Nachweis:** Restic-Snapshots (576) mit DB-sicherem Stop/Start, woechentlichem Check und monatlichem Restore-Drill als Timer — gebaut ist erst bewiesen, wenn der Drill-Lauf gruen ist.
3. **Soll/Ist-Doctor:** Taeglicher lesender Vergleich Manifest-Soll gegen Maschine (574), Fehler alarmieren.

## 🧩 Services in the Dezimalrahmen

| ID  | Module / Service | Port/UID | Responsibility |
| :--- | :--- | :--- | :--- |
| **570** | [storage](570-storage.nix) <br> [ADR-57](../../docs/adr/ADR-57-maintenance.md) | N/A | **Storage & Spindown Zentrum**. Tiering, SetGID, Spindown-Timer, Power-Logging & Piggyback-Mover. |
| **571** | [sqlite-wal](571-sqlite-wal.nix) <br> [ADR-57](../../docs/adr/ADR-57-maintenance.md) | N/A | **Database Optimizer**. Enforces WAL and runs batch `TRUNCATE`/`optimize`/`ANALYZE`; passive checkpoints are left to SQLite. |
| **575** | [update-notifier](575-update-notifier.nix) | N/A | **Update-Benachrichtigung**. Informiert ueber anstehende Flake-Updates via ntfy. |
| **576** | [backup](576-backup.nix) <br> [ADR-57](../../docs/adr/ADR-57-maintenance.md) | N/A | **Kanonisches Backup**. Restic-Snapshots fuer State (Klasse A) mit DB-Safe Stop/Start & SSH-Pull. |
| **574** | [doctor](574-doctor.nix) | N/A | **Doctor**. Lesender Soll/Ist-Check (`medinix-ops doctor`, JSON), taeglicher Timer, OnFailure-Alarm. |
| **577** | [hygiene](577-hygiene.nix) | N/A | **System-Hygiene**. Ereignisgesteuerte Drift-Detection und Orphan-Cleanup verwaister Daten. |

## 🛡️ Key Architecture Decisions

- **Dynamic Discovery:** Maintenance scripts like `571-sqlite-wal.nix` do not hardcode the directories they maintain. They dynamically read the `framework.nix` registry at evaluation time to find the active `StateDirectory` paths of enabled services, ensuring maintenance automatically scales as new services are added.
| **578** | [admin-triggers](578-admin-triggers.nix) | N/A | **Admin-Trigger**. Manuelle Root-Units fuer Rebuild und GC. |
| **579** | [jellyfin-delete-sync](579-jellyfin-delete-sync.nix) | N/A | **Loesch-Sync**. Jellyfin-Loeschen raeumt Radarr/Sonarr/Seerr auf (opt-in). |

- **Fail-Closed Execution:** Wartung, die ihre eigenen Fehler verdeckt, ist keine Wartung. Nicht stoppbare Writer, gefundener Drift, fehlgeschlagene Restarts und unbekannte Flake-Versionen machen den Lauf rot und alarmieren (`OnFailure`); `|| true` bleibt nur fuer die best-effort ntfy-Notiz vor einem ohnehin roten Exit.
