---
id: 56-exposition
title: Exposition Domain
description: Anfrage- und Frontend-Apps (Seerr, ReadMeABook, DroppedNeedle), je Programm eine Datei.
aliases: [Exposition, Anfrage, Frontend]
tags: [architecture, medinix, exposition, request]
anchors: [separation-of-concerns, producer, twelve-factor-app, single-source-of-truth]
---

# 56-exposition — Anfrage & Frontend

> **ARCHITEKTUR-GESETZ (DENDRITISCHE STRUKTUR):** Dieses Repository folgt strikt dem dendritischen Prinzip **„Ein Programm = eine eigene Datei“** (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer eigenständiger Dienste in Sammeldateien ist **verboten**. Einzige explizite Ausnahme: das untrennbare Arr-Kern-Trio (Sonarr/Radarr/Prowlarr) in `53-ingestion/531-core-arrs.nix`.

Domain 56 ist eine **leere Reserve-Dekade**. Die früheren Expositions-Apps
(Seerr, ReadMeABook, DroppedNeedle) liegen jetzt als Anfrage-Module in `55-core/`
(`554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`) neben den
Media-Engines (Jellyfin, Audiobookshelf, Navidrome).

## Zustand

| Was | Wert |
| :--- | :--- |
| Dienste | keine — leere Reserve-Dekade |
| Module | keine; die Anfrage-Module liegen in `55-core/` (`554`–`556`) |
| Ports / UIDs | keine in dieser Dekade (Anfrage-Ports `5540`/`5550`/`5560` in `55-core/`) |
| Registry-Einträge | `seerr`, `readmeabook`, `droppedneedle` in `lib/framework.nix` |

Hier liegen bewusst keine NixOS-Module. Jedes Anfrage-Modul ist eine eigenständige
Datei mit eigenem NIXMETA-Header, eigener `id` und eigenem ADR-Link in `55-core/`.

## Historie

| Früher | Heute |
| :--- | :--- |
| Anfrage-Module lagen kurzzeitig in `56-exposition/` | Zurück in `55-core/`: `554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`; `56-exposition/` bleibt leere Reserve-Dekade. |
| `561-exposition-apps.nix` (Bündel vom 2026-12-11) | Aufgelöst: ein Programm, eine Datei. |

Die **Optionspfade sind unverändert** (`medinix.seerr.*`, `medinix.readmeabook.*`,
`medinix.droppedneedle.*`). Die Umzüge haben nur Ordner und Dateinamen bewegt —
nicht den Vertrag mit der Host-Config.

## Besonderheiten

- **555/556 sind nicht in nixpkgs** und werden aus dem Upstream gebaut
  (`packages/readmeabook`, `packages/droppedneedle`). Beide Module verlangen das
  Flake-Paket **explizit** (`package`-Option) — es gibt keinen nixpkgs-Default.
  ReadMeABook braucht zusätzlich ein sealed `databaseUrlCredential` mit `DATABASE_URL`
  (optional `configEncryptionKeyCredential`; PostgreSQL bleibt Host-Sache).
- **Seerr** ist die Anfrage im Paar zu Jellyfin (`551`): ein Wunsch wird zum
  Acquisition-Job in Domain `53`.

## Einen neuen Dienst hier anlegen

1. Freie Nummer im Band `56x` wählen und in `lib/framework.nix` eintragen (SSoT).
2. Modul `55-core/NNN-<dienst>.nix` mit NIXMETA-v3-Header anlegen (ADR-00) —
   eine Datei pro Programm, keine Sammeldatei.
3. ADR `docs/adr/ADR-<nnn>-<slug>.md` schreiben und in `docs/adr/llm-index.json` registrieren.
4. `docs/UPSTREAM-SOURCES.md` um die Upstream-Quelle ergänzen.
5. `python3 tools/medinix-cli.py meta generate-docs` laufen lassen; `verify.sh` muss grün sein.
