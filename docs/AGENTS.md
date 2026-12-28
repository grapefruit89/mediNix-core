---
title: docs/ — Einstieg in die Wissensbasis
status: active
---
# docs/ — Einstieg in die Wissensbasis

> **Geltung:** nur innerhalb `docs/`. Zentrale Regeln: [`../AGENTS.md`](../AGENTS.md).
> Repo-Skill: [`agents/02-medinix-core/medinix-core/SKILL.md`](agents/02-medinix-core/medinix-core/SKILL.md)
> (samt `references/`).

**`docs/` IST die Wissensbasis. Es gibt kein separates `wiki/`.**

## Was finde ich wo

| Ort / Datei | Inhalt |
|---|---|
| [`gesetz/00-gesetz.md`](gesetz/00-gesetz.md), [`gesetz/05-profil.md`](gesetz/05-profil.md) | normatives Gesetz + Profil des Dezimalrahmens |
| [`adr/`](adr/), [`adr/llm-index.json`](adr/llm-index.json) | Architekturentscheidungen und ADR-Register (`gate adrs`) |
| [`agents/`](agents/README.md) | Projekt-Skill-Bibliothek (`<kategorie>/<skill>/SKILL.md`), `ISSUE-PROTOCOL.md` |
| [`arch/`](arch/), [`anchors/`](anchors/), [`concepts/`](concepts/) | Architektur, semantische Anker, Konzepte |
| [`meta/ROADMAP.md`](meta/ROADMAP.md), `meta/SCRATCHBOARD.md`, `meta/decisions.json` | Planung, Befunde, Entscheidungen |
| [`archive/todo/tasks.json`](archive/todo/tasks.json) | SSoT offener Arbeit (`gate tasks`) |
| [`RELEASE-POLICY.md`](RELEASE-POLICY.md), [`../release-policy.json`](../release-policy.json) | Release-Gesetz `YY.MM.DD` + maschinenlesbare SSoT |
| [`UPSTREAM-SOURCES.md`](UPSTREAM-SOURCES.md) | Quellen-/Upstream-Register |
| [`INDEX.md`](INDEX.md), [`NAVIGATION.md`](NAVIGATION.md) | Einstieg (Frage → Ort) und Lese-Reihenfolge |
| [`VERFASSUNG.md`](VERFASSUNG.md), [`LANDKARTE.md`](LANDKARTE.md) | generiert (#201): Invarianten bzw. Register-Lebenszyklus/Beweisstufen/Zähler, nie von Hand |
| [`CONVENTIONS.md`](CONVENTIONS.md), [`AUDIT-LEDGER.md`](AUDIT-LEDGER.md) | Ordnungsregeln, Befund-Gedächtnis |
| [`../AGENTS.md`](../AGENTS.md), [`../SCRATCHBOARD.md`](../SCRATCHBOARD.md) | Verfassung/Arbeitsregeln, Projektstand |
| [`../.agent-state.json`](../.agent-state.json) | Entscheidungs-Korridor (Whitelist/Blacklist) |

## Regeln für Doku-Änderungen

- ADR-Index (`adr/llm-index.json`), Quellenregister und `tasks.json` im selben Zug
  mitpflegen; Doku-Drift wird mitgefixt.
- Generierte Spiegel (`map.md`, `_MANIFEST.tsv`, Dekaden-`AGENTS.md`/`_MAP.md`)
  nie von Hand ändern: `tools/gesetz/karte.py --write` bzw.
  `tools/medinix-cli.py meta generate-docs` ausführen. Zaehler in `map.md`
  leiten sich aus `tools/gate/registry.json` ab (`python3 -B tools/checks/map_counts.py --write`);
  Karten/Zaehler erst auf `main` regenerieren, nicht in Feature-Branches pflegen.
- Keine Host-/Site-/Hardware-/Secret-Werte in Doku oder Beispielen (Dummy-Werte
  wie `example.invalid`).
- Normative Änderungen an `gesetz/` nur bewusst und mit den zugehörigen
  Prüfungen/Tests; Details in [`agents/02-medinix-core/medinix-core/references/docs-maintenance.md`](agents/02-medinix-core/medinix-core/references/docs-maintenance.md).
