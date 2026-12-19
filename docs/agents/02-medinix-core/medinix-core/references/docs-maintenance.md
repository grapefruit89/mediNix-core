# Doku-Wartung (`docs/`)

## Einstiege

- Root-Regeln: `AGENTS.md`; Doku-Einstieg: `docs/AGENTS.md`.
- Wissensbasis: `docs/INDEX.md`, `docs/NAVIGATION.md`, `docs/CONVENTIONS.md`.
- Projektstand/Befunde: `SCRATCHBOARD.md`, `docs/meta/SCRATCHBOARD.md`,
  `docs/meta/ROADMAP.md`, `docs/meta/decisions.json`.

## Normative Dokumente

- `docs/gesetz/00-gesetz.md` + `docs/gesetz/05-profil.md` sind normativ; das
  Profil traegt Freigabe-Fingerprints (`tools/gesetz/freigeben.py`, Tests
  `tools/gesetz/test_pruefer.py`). Nicht beilaeufig aendern.
- ADRs: `docs/adr/ADR-*.md` + `docs/adr/llm-index.json` (`gate adrs`).
- Quellen: `docs/UPSTREAM-SOURCES.md`.
- Releases: `docs/RELEASE-POLICY.md` + `release-policy.json` (`tools/checks/release_policy.py`).
- Offene Arbeit: `docs/archive/todo/tasks.json` (`gate tasks`; einzige Handquelle).

## Generierte Spiegel (nie von Hand editieren)

- `map.md`, `_MANIFEST.tsv`, `5-medinix-core/*/_MAP.md`, `_QUELLEN.md`:
  `python3 -B tools/gesetz/karte.py --write`, Pruefung `--check`.
- Ordner-`AGENTS.md` unter `5-medinix-core/<dekade>/`:
  `python3 -B tools/medinix-cli.py meta generate-docs`, Pruefung `meta check-docs`.
- Bereichs-`AGENTS.md` (`5-medinix-core/`, `docs/`, `tools/`, `packages/`) sind
  duenne Hand-Zeiger und werden vom Generator nicht ueberschrieben.

## Skills

- Projekt-Skills liegen unter `docs/agents/<kategorie>/<skill>/SKILL.md`
  (Frontmatter `name`, `description`); `gate skills` prueft sie.
- `tools/setup-dev.sh --skills` verlinkt sie global; Ausnahmen stehen in
  `tools/gate-policy.json` -> `skills_exclude` (repo-lokale Skills wie
  `medinix-core` werden nicht global verlinkt).

## Pruefen

```bash
python3 -B tools/medinix-cli.py gate adrs tasks skills cockpit
python3 -B tools/medinix-cli.py meta check-docs
python3 -B tools/gesetz/karte.py --check
bash tools/verify.sh --fast
```
