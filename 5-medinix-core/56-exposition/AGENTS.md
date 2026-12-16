# LLM Wiki: `56-exposition`

> **Zweck:** Anfrage- und Frontend-Apps. Sie nehmen Wünsche entgegen und stehen im
> Web, liefern aber selbst keine Medien aus — das tun die Engines in `55-core`.

> **ARCHITEKTUR-GESETZ (DENDRITISCHE STRUKTUR):** Dieses Repository folgt strikt dem dendritischen Prinzip **„Ein Programm = eine eigene Datei“** (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer eigenständiger Dienste in Sammeldateien ist **verboten**. Einzige explizite Ausnahme: das untrennbare Arr-Kern-Trio (Sonarr/Radarr/Prowlarr) in `53-acquisition/531-core-arrs.nix`.

**Semantic Anchors:**
- Role: `Producer` · `Separation of Concerns` (Anfrage getrennt von Wiedergabe)
- Governance: `Single Source of Truth` (Dienste leben in `50-core/500-framework.nix`, nicht in einem Ordnernamen)

**Ein Programm, eine Datei:** `56-exposition` ist eine **leere Reserve-Dekade**; die drei Anfrage-Module
liegen in `55-core/` als `554-seerr.nix`, `555-readmeabook.nix`,
`556-droppedneedle.nix`. Jede Datei hat einen eigenen NIXMETA-Header, eine
eigene `id` und einen eigenen ADR-Link. Nummern, Ports (`5540`/`5550`/`5560`) und
Optionspfade (`medinix.seerr.*` usw.) sind unverändert.

**Nicht verantwortlich für:**
- Medienauslieferung → `55-core` (551–553)
- Beschaffung/Indexer → `53-acquisition`

Ein neuer Dienst hier braucht: eine freie Nummer im Band `56x`, einen Eintrag in
`50-core/500-framework.nix`, ein Modul `55-core/NNN-<dienst>.nix` mit
NIXMETA-Header und eine ADR — keine Sammeldatei.


<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->

> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module (`python3 tools/medinix-cli.py meta generate-docs`).
> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).

## Module Map

Keine Module — `56-exposition` ist eine leere Reserve-Dekade. Die Anfrage-Module liegen in `55-core/`: `554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`.

## Interne Abhaengigkeiten (Requires)

Keine eigenen Module — daher keine Abhaengigkeiten.

## Dependency Graph

```mermaid
graph TD
  %% 56-exposition ist eine leere Reserve-Dekade; Module liegen in 55-core/554-556.
```

---
*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*
