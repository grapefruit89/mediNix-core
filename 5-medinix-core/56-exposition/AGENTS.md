# LLM Wiki: `56-exposition`

> **Zweck:** Anfrage- und Frontend-Apps. Sie nehmen Wünsche entgegen und stehen im
> Web, liefern aber selbst keine Medien aus — das tun die Engines in `55-core`.

> **ARCHITEKTUR-GESETZ (DENDRITISCHE STRUKTUR):** Dieses Repository folgt strikt dem dendritischen Prinzip **„Ein Programm = eine eigene Datei“** (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer eigenständiger Dienste in Sammeldateien ist **verboten**. Einzige explizite Ausnahme: das untrennbare Arr-Kern-Trio (Sonarr/Radarr/Prowlarr) in `53-acquisition/531-core-arrs.nix`.

**Semantic Anchors:**
- Role: `Producer` · `Separation of Concerns` (Anfrage getrennt von Wiedergabe)
- Governance: `Single Source of Truth` (Dienste leben in `50-core/500-framework.nix`, nicht in einem Ordnernamen)

**Ein Programm, eine Datei:** **554** `554-seerr.nix`, **555** `555-readmeabook.nix`,
**556** `556-droppedneedle.nix`. Jede Datei hat einen eigenen NIXMETA-Header, eine
eigene `id` und einen eigenen ADR-Link. Nummern, Ports (`5540`/`5550`/`5560`) und
Optionspfade (`medinix.seerr.*` usw.) sind unverändert.

**Nicht verantwortlich für:**
- Medienauslieferung → `55-core` (551–553)
- Beschaffung/Indexer → `53-acquisition`

Ein neuer Dienst hier braucht: eine freie Nummer im Band `56x`, einen Eintrag in
`50-core/500-framework.nix`, ein Modul `56-exposition/NNN-<dienst>.nix` mit
NIXMETA-Header und eine ADR — keine Sammeldatei.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

| ID | Modul-Datei | Status | Komplexitaet | Ports |
|---|---|---|---|---|
| `554-seerr` | [`554-seerr.nix`](554-seerr.nix) | active | 2/5 |  |
| `555-readmeabook` | [`555-readmeabook.nix`](555-readmeabook.nix) | active | 4/5 |  |
| `556-droppedneedle` | [`556-droppedneedle.nix`](556-droppedneedle.nix) | active | 4/5 |  |

## Interne Abhaengigkeiten (Requires)

Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:

- [`50-core/500-framework`](../50-core/500-framework.nix)
- [`50-core/503-policies`](../50-core/503-policies.nix)
- [`52-security/creds`](../52-security/creds.nix)

## Dependency Graph

```mermaid
graph TD
  554_seerr["554-seerr"] --> 503_policies["50-core/503-policies"]
  555_readmeabook["555-readmeabook"] --> 500_framework["50-core/500-framework"]
  555_readmeabook["555-readmeabook"] --> 503_policies["50-core/503-policies"]
  555_readmeabook["555-readmeabook"] --> creds["52-security/creds"]
  556_droppedneedle["556-droppedneedle"] --> 500_framework["50-core/500-framework"]
  556_droppedneedle["556-droppedneedle"] --> 503_policies["50-core/503-policies"]
  556_droppedneedle["556-droppedneedle"] --> creds["52-security/creds"]
```


---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*
