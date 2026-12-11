# LLM Wiki: `56-exposition`

> **Zweck:** Anfrage- und Frontend-Apps. Sie nehmen Wünsche entgegen und stehen im
> Web, liefern aber selbst keine Medien aus — das tun die Engines in `55-core`.

**Semantic Anchors:**
- Role: `Producer` · `Separation of Concerns` (Anfrage getrennt von Wiedergabe)
- Governance: `Single Source of Truth` (Dienste leben in `50-core/500-framework.nix`, nicht in einem Ordnernamen)

Hier liegen **554 Seerr**, **555 ReadMeABook** und **556 DroppedNeedle**, gebündelt in
`561-exposition-apps.nix` (drei getrennte NixOS-Module in einer Datei). Nummern, Ports
(`5540`/`5550`/`5560`) und Optionspfade (`medinix.seerr.*` usw.) sind unverändert.

**Nicht verantwortlich für:**
- Medienauslieferung → `55-core` (551–553)
- Beschaffung/Indexer → `53-acquisition`

Ein neuer Dienst hier braucht: eine freie Nummer im Band `56x`, einen Eintrag in
`50-core/500-framework.nix`, ein Modul `56-exposition/NNN-<dienst>.nix` mit
NIXMETA-Header und eine ADR.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-meta.py generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `561-exposition-apps` | [`561-exposition-apps.nix`](561-exposition-apps.nix) | active | 3/5 | - |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- [`50-core/500-framework`](../50-core/500-framework.nix)
- [`50-core/503-policies`](../50-core/503-policies.nix)
- [`50-core/service-factory`](../50-core/service-factory.nix)

## Dependency Graph

```mermaid
graph TD
  561_exposition_apps["561-exposition-apps"] --> 500_framework["50-core/500-framework"]
  561_exposition_apps["561-exposition-apps"] --> 503_policies["50-core/503-policies"]
  561_exposition_apps["561-exposition-apps"] --> service_factory["50-core/service-factory"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-meta.py generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*
