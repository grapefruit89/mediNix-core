---
id: 54-processing
title: "Processing (reserviert, derzeit leer)"
description: "Reservierte Processing-Dekade; derzeit keine eigenen Module. SABnzbd liegt in 53-ingestion, der Mover in 57-maintenance."
aliases: [Processing]
tags: [architecture, medinix, reserved]
anchors: [separation-of-concerns]
---

# 54-processing: Processing (reserviert, derzeit leer)

**Status:** reserviert — diese Dekade enthält derzeit **keine eigenen Nix-Module,
Dienste oder Programme**.

Die Rolle `processing` (Dekade 4, Anker `_4 processing`, Namensraum
`medinix.processing.*`) bleibt im Profil für künftige Verarbeitungs- und
Logistikmodule reserviert. Die früher hier geführten Aufgaben leben heute in
anderen Dekaden:

| Aufgabe | Aktueller Ort | Entscheidung |
|---|---|---|
| Usenet-Download (SABnzbd) | [`53-ingestion/539-sabnzbd.nix`](../53-ingestion/539-sabnzbd.nix) | [ADR-53](../../docs/adr/ADR-53-ingestion.md) |
| Storage-Tiering / Mover (Tier B → Tier C) | [`57-maintenance/570-storage.nix`](../57-maintenance/570-storage.nix) | [ADR-57](../../docs/adr/ADR-57-maintenance.md) |

## Abgrenzung

- **Keine Skript- oder Werkzeugablage.** Ausführbare Werkzeuge ohne eigene
  Dienstidentität (Skripte, CLIs, Runtime-Tools) sind keine Dekadenmodule; sie
  liegen außerhalb des Dezimalbestands unter `scripting/{runtime,eval,github}/`
  mit Manifest-Eigentümerbezug.
- **Keine Dienstidentität.** Eine künftige Nummer in `541`–`549` braucht eine
  eigene fachliche Verantwortung; vorhandene Dienste werden nicht zurückgeholt.
- **Zuständig für Änderungen an Download/Tiering:** die oben genannten Module in
  Dekade 53 bzw. 57.
