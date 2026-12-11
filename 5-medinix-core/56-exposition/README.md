---
id: 56-exposition
title: Exposition Domain (Reserve)
description: Leerer Reserve-Ordner der Dekade 56 — kein Dienst, keine Identität.
aliases: [Exposition, Reserve]
tags: [architecture, medinix, exposition, reserve]
anchors: [reserved-slot, empty-by-design, single-source-of-truth]
---

# 56-exposition: Reserve (leer)

Domain 56 ist seit dem Umbau vom 2026-12-01 **leer**. Der Ordner bleibt bestehen, damit
die Dekade im Dezimalrahmen (ADR-0000) nicht verschwindet und später wieder einen Dienst
tragen kann.

## Zustand

| Was | Wert |
| :--- | :--- |
| Dienste | **keine** |
| Module | **keine** (`.nix`-Dateien gibt es hier nicht) |
| Ports / UIDs | **keine** |
| Registry-Einträge | **keine** (Band `56x` ist frei) |

## Was hier früher lag

| Früher | Heute |
| :--- | :--- |
| `561-exposition-apps.nix` (Seerr `5540`, ReadMeABook `5550`, DroppedNeedle `5560`) | Sammeldatei der drei Expositions-Apps; die Panels bleiben getrennte NixOS-Module. |

Die **Optionspfade von Seerr sind unverändert** (`medinix.seerr.*`). Der Umzug hat nur
Modulnummer, Ordner und Registry-Eintrag bewegt — nicht den Vertrag mit der Host-Config.

## Einen neuen Dienst hier anlegen

1. Freie Nummer im Band `56x` wählen und in `50-core/500-framework.nix` eintragen (SSoT).
2. Modul `56-exposition/NNN-<dienst>.nix` mit NIXMETA-v3-Header anlegen (ADR-00).
3. ADR `docs/adr/ADR-<nnn>-<slug>.md` schreiben und in `docs/adr/llm-index.json` registrieren.
4. `docs/UPSTREAM-SOURCES.md` um die Upstream-Quelle ergänzen.
5. `python3 tools/medinix-meta.py generate-docs` laufen lassen; `verify.sh` muss grün sein.
