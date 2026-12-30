# LLM Wiki: `57-maintenance`

> **Zweck:** Wartung — Provisionierung, Backup, Drift-/Müll-Erkennung, Updates, Speicher-Tiering.

**Semantic Anchors:**
- Operational Pattern: `Lifecycle Management` · `Garbage Collection` (Drift detection, orphan cleanup, automated pruning)
- Reliability: `Defensive Programming` · `Poka-Yoke` (SQLite WAL checkpointing before shutdown, fail-closed storage bounds)
- Disaster Recovery: `Single Source of Truth` · `Least Privilege` (Restricted SSH pull keys, structured restic backups)

Alles **unterhalb der AUTO-GENERATED-Markierung** stammt aus den NIXMETA-Headern
(`python3 tools/medinix-cli.py meta generate-docs`) — **nie** von Hand ändern, sonst
wird `check-docs` rot. Dieser manuelle Teil bleibt erhalten (den Marker-String
nicht wörtlich im Text nennen, sonst schneidet der Generator dort ab).

**Rolle:** Wartungs-/Betriebsdomäne (57x).

**Verantwortung:**
- Storage-Tiering (MergerFS + Verzeichnisstruktur), SQLite-WAL-Tuning
- `574` Doctor — lesender Soll/Ist-Check (`medinix-ops doctor`, JSON), taeglicher Timer, Fehler alarmieren
- Update-Notifier (ntfy), Restic-Backup des A2-State inkl. monatlichem Restore-Drill, Drift-Detection, Orphan-Cleanup, SSH-Pull-User
- Provisioning (*arr-Kategorien/Indexer) liegt in `53-ingestion/538-provisioning.nix`, nicht hier

**Nicht verantwortlich für:**
- die Dienste selbst → jeweilige Domäne
- Ingress/Auth → `51-access`; Monitoring → `58-observability`

**Source of truth:**
- Provisioning-Vertrag → `manifest` (Dienste) + `53-ingestion/538-provisioning.nix`
- zu schützender Zustand → `lib/framework.nix` (`stateDir`)
- Ignorier-Listen (z. B. Orphan-Cleanup) leben im jeweiligen Modul

**Bekannte Klemmen:**
- Wartung ist fail-closed: gefundener Drift, nicht stoppbare Writer oder fehlgeschlagene Restarts machen den Lauf rot und alarmieren — kein `|| true` ueber Fehlern (Ausnahme: best-effort ntfy-Notiz vor einem ohnehin roten Exit).
- Backup und Drift-Detection arbeiten auf `stateDir`-Pfaden aus der Registry — Änderungen daran sind Betriebseingriffe.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `admin-triggers` | [`578-admin-triggers.nix`](578-admin-triggers.nix) | active | -/5 | - |
| `backup` | [`576-backup.nix`](576-backup.nix) | active | -/5 | - |
| `doctor` | [`574-doctor.nix`](574-doctor.nix) | active | -/5 | - |
| `hygiene` | [`577-hygiene.nix`](577-hygiene.nix) | active | -/5 | - |
| `jellyfin-delete-sync` | [`579-jellyfin-delete-sync.nix`](579-jellyfin-delete-sync.nix) | active | -/5 | - |
| `sqlite-wal` | [`571-sqlite-wal.nix`](571-sqlite-wal.nix) | active | -/5 | - |
| `storage` | [`570-storage.nix`](570-storage.nix) | active | -/5 | - |
| `update-notifier` | [`575-update-notifier.nix`](575-update-notifier.nix) | active | -/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:


## Dependency Graph

```mermaid
graph TD
  admin_triggers["admin-triggers"]
  backup["backup"]
  doctor["doctor"]
  hygiene["hygiene"]
  jellyfin_delete_sync["jellyfin-delete-sync"]
  sqlite_wal["sqlite-wal"]
  storage["storage"]
  update_notifier["update-notifier"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*
