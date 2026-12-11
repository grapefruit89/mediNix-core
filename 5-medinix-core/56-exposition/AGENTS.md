# LLM Wiki: `56-exposition`

> **Zweck:** Leerer Reserve-Ordner. Hier liegt **kein Dienst** und keine Identität.

**Semantic Anchors:**
- State: `Reserved Slot` · `Empty by Design` (bewusst frei, damit die Dekade später einen Dienst tragen kann)
- Governance: `Single Source of Truth` (Dienste leben in `50-core/500-framework.nix`, nicht in einem Ordnernamen)

Der Ordner existiert weiter, damit die Dekaden-Nummer `56` im Dezimalrahmen (ADR-0000)
nicht verschwindet und später wieder belegt werden kann. Ein neuer Dienst hier braucht:
eine freie Nummer im Band `56x`, einen Eintrag in `50-core/500-framework.nix`, ein Modul
`56-exposition/NNN-<dienst>.nix` mit NIXMETA-Header und eine ADR.

**Was 2026-12-01 hier heraushing:**
- `561-exposition-apps.nix` (ex `55-core/554-seerr.nix`). Seerr ist jetzt die **Anfrage** im Paar zu
  Jellyfin (551) im Kern. Die Optionspfade (`medinix.seerr.*`) blieben unverändert — sie
  sind Vertrag mit der Host-Config, nicht mit dem Ordnernamen.

**Nicht verantwortlich für:** alles. Solange der Ordner leer ist, gibt es keine Unit,
keinen Port, keinen Benutzer und keinen vHost aus dieser Dekade.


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
