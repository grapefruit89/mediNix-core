---
id: 56-exposition
title: Exposition Domain
description: Anfrage- und Frontend-Apps (Seerr, ReadMeABook, DroppedNeedle) als eigene Dekade 56.
aliases: [Exposition, Anfrage, Frontend]
tags: [architecture, medinix, exposition, request]
anchors: [separation-of-concerns, producer, twelve-factor-app, single-source-of-truth]
---

# 56-exposition — Anfrage & Frontend

Domain 56 trägt die **Expositions-Apps**: Dienste, die Wünsche entgegennehmen und
im Web stehen, aber selbst keine Medien ausliefern. Sie sind das Gegenstück zu den
Media-Engines in `55-core/` (Jellyfin, Audiobookshelf, Navidrome).

Seit dem Umbau vom 2026-12-11 liegen die drei Module gebündelt in einer Datei;
`55-core/` enthält nur noch die Engines.

## Zustand

| Was | Wert |
| :--- | :--- |
| Dienste | **554** Seerr · **555** ReadMeABook · **556** DroppedNeedle |
| Modul | `561-exposition-apps.nix` (drei getrennte NixOS-Module in einer Datei) |
| Ports / UIDs | `5540` / `5550` / `5560` (Nummer × 10) |
| Registry-Einträge | `seerr`, `readmeabook`, `droppedneedle` in `50-core/500-framework.nix` |

## Was hier früher lag

| Früher | Heute |
| :--- | :--- |
| `55-core/554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix` | `56-exposition/561-exposition-apps.nix` — dieselben Module, eine Datei. |
| Ordner war Reserve (kein Dienst) | Die Dekade trägt jetzt die Expositions-Apps. |

Die **Optionspfade sind unverändert** (`medinix.seerr.*`, `medinix.readmeabook.*`,
`medinix.droppedneedle.*`). Der Umzug hat nur Ordner und Datei bewegt — nicht den
Vertrag mit der Host-Config.

## Besonderheiten

- **555/556 sind nicht in nixpkgs** und werden aus dem Upstream gebaut
  (`packages/readmeabook`, `packages/droppedneedle`). Beide Module verlangen das
  Flake-Paket **explizit** (`package`-Option) — es gibt keinen nixpkgs-Default.
  ReadMeABook braucht zusätzlich eine `databaseUrlFile` mit `DATABASE_URL`
  (PostgreSQL bleibt Host-Sache).
- **Seerr** ist die Anfrage im Paar zu Jellyfin (`551`): ein Wunsch wird zum
  Acquisition-Job in Domain `53`.

## Einen neuen Dienst hier anlegen

1. Freie Nummer im Band `56x` wählen und in `50-core/500-framework.nix` eintragen (SSoT).
2. Modul `56-exposition/NNN-<dienst>.nix` mit NIXMETA-v3-Header anlegen (ADR-00).
3. ADR `docs/adr/ADR-<nnn>-<slug>.md` schreiben und in `docs/adr/llm-index.json` registrieren.
4. `docs/UPSTREAM-SOURCES.md` um die Upstream-Quelle ergänzen.
5. `python3 tools/medinix-meta.py generate-docs` laufen lassen; `verify.sh` muss grün sein.
