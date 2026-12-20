# tools/ — Prüfwerkzeuge

> **Geltung:** nur innerhalb `tools/`. Zentrale Regeln: [`../AGENTS.md`](../AGENTS.md).
> Repo-Skill: [`../docs/agents/02-medinix-core/medinix-core/SKILL.md`](../docs/agents/02-medinix-core/medinix-core/SKILL.md).

- **`verify.sh`** — die lokale Prüf-Leiter (`--fast`, `--eval`, `--full`, `--secrets-only`).
- **`checks/`** — Python/Nix-Gates (`governance`, `nixmeta`, `graph`, `security`,
  `systemd_hygiene`, `host-hygiene`, `release_policy`, `banned_ratchet`, …).
- **`gesetz/`** — Dezimalrahmen-Prüfer und Kartengenerator (`karte.py`, `pruefer.py`,
  `test_pruefer.py`).
- **`tests/`** — Negativ- und Vertragstests der Gates.
- **`medinix`** / **`medinix-cli.py`** — Haupteingang (`check`, `gate`, `meta`, `audit`,
  `bundle`); **`gate/`** — zentrale Check-Registry, Validierung und lesende
  Prüfplanung (Arbeitspaket 1); **`gate-policy.json`** — versionierte SSoT für
  Ausnahmen/`skills_exclude`; **`metadata-types.json`**; **`setup-dev.sh`**
  (Hooks/Projekt-Skills). Übersicht: [`../docs/GATE-TOOLBOX.md`](../docs/GATE-TOOLBOX.md).

Hier lebt Prüf- und Werkzeuglogik, **keine** Fachlogik der Dienste. Neue Prüfregeln
brauchen einen Negativtest; rote Gates werden durch Beheben der Ursache grün, nie
durch Aufweichen. Generierte Spiegel (`map.md`, `_MANIFEST.tsv`, Ordner-`AGENTS.md`)
nie von Hand editieren.
