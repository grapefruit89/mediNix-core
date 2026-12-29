---
title: CONVENTIONS — mediNix-core Ordnung
sections: [1-ordner-regel-maschinell-geprueft, 2-weitere-ordnungs-regeln, 3-wenn-eine-ausnahme-doch-zu-klein-wirkt, 4-whitelist-kanonische-struktur, 5-nicht-ins-repo-blacklist, 6-arbeitsweise-denken-vor-tippen-methodenwahl-reflexe, adrs-formregel-verbindlich, projekt-skills-sichtbarkeit-per-symlink, die-kette-sechs-knoten-sieben-kanten, die-kette-checks-statt-handarbeit, recherche-verifikations-hierarchie-ground-truth-whitelist]
status: active
id: doc-conventions
ref.code: tools/checks/docs_standards.py
---
# CONVENTIONS — mediNix-core Ordnung

Diese Datei ist die **verbindliche Ordnungs-Regel** des Repos. Ziel: **kein
„ein Ordner pro Datei"-Wildwuchs**, sondern vorhersagbare Struktur.

## 1. Ordner-Regel (maschinell geprüft)

> **Ein Ordner existiert erst ab ≥ 3 Dateien.**

**Ausnahmen** (dürfen 1–2 Dateien, weil strukturell *vorgeschrieben*):

| Ausnahme | Warum |
|---|---|
| `NN-…/` (z. B. `51-access/`) | Domain-Ordner des Decimal-Frameworks (ADR-0000); `default.nix` **auto-importiert** sie. |
| Ordner mit `default.nix` | Nix-Paket-Layout (Einstiegspunkt + Code) |
| Ordner mit `SKILL.md` | Agent-Skill: pro Skill **ein** Ordner mit `SKILL.md` (+ `references/`). |
| `tests` · `scripts` · `references` · `templates` | Konventions-Orte |
| `docs/gesetz/` · `docs/concepts/` | Kanonische Wissensordner mit bewusst 1–2 Dokumenten (Gesetzeskern bzw. thematische Einzelkonzepte), kein Spam-Ordner. |
| alles unter `.agents/` · `.github/` · `.git/` | Tooling-/CI-Struktur |

### Prüfen
```bash
# lokal
bash docs/agents/shared/scripts/folder_lint.sh .
```
Läuft zusätzlich in CI (`.github/workflows/order-lint.yml`) — Verstöße brechen den Build.

## 2. Weitere Ordnungs-Regeln

- **Keine losen Skripte im Repo-Root.** Dauerhafte Werkzeuge → `tools/`
  (bzw. `docs/agents/shared/scripts/`). Wegwerf-Skripte → `scratch/` oder sofort löschen.
- **`*/AGENTS.md` ist generiert.** Nur **oberhalb** von
  `<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->` von Hand editieren.
  Neu erzeugen: `python tools/medinix-cli.py meta generate-docs`
  Prüfen:        `python tools/medinix-cli.py meta check-docs`
- **Dokumentation nach `docs/`**, nicht ins Root (Root = nur Nix-Pflicht
  (`flake.nix`, `default.nix`, `flake.lock`, `statix.toml`), die
  Doku-Build-Konfiguration `mkdocs.yml` (sie muss neben `docs/` liegen, weil
  mkdocs ≥ 1.6 `docs_dir` == Konfig-Verzeichnis verbietet) + wenige Meta-Docs
  wie `README.md`, `CHANGELOG.md`, `LICENSE`).
- **Root-Ausnahmen (bewusst dort, mit Begründung):**

  | Datei | Warum im Root |
  |---|---|
  | `AGENTS.md` | Agenten-Verfassung — jeder Agent liest sie im Projekt-Root |
  | `CLAUDE.md` | Zeiger auf `AGENTS.md` (Claude-Code-Konvention) |
  | `ROADMAP.md` | wird von `AGENTS.md`/`CLAUDE.md` per absolutem Pfad referenziert |
  | `opencode.json` | Projekt-Konfiguration des Werkzeugs (muss im Projekt-Root liegen) |
  | `mkdocs.yml` | Doku-Build-Konfiguration (siehe oben) |

  Alles andere gehört nach `docs/`; Altstände nach `docs/audit/<jahr-monat>/`.
- **Keine Build-Artefakte im Repo** (`__pycache__/`, `*.pyc` sind in `.gitignore`).
- **Jedes Dienst-Modul nennt seine Upstream-Quellen** (`sources.upstream` +
  `sources.repo`, `docs/UPSTREAM-SOURCES.md`) — erzwungen von
  `tools/checks/governance.py`; noch offene Faelle stehen in
  `tools/gate-policy.json` (Ratsche, nur schrumpfend, AB-053).

## 3. Wenn eine Ausnahme doch zu klein wirkt

Nicht flachlegen — **füllen** oder bewusst als Ausnahme dokumentieren. Ordner,
die nur wegen fehlenden Inhalts „spam" sind, gehören gefüllt (z. B. `tools/`
ist für mehrere Werkzeuge gedacht) oder entfernt. Ausnahme: reservierte Dekaden
dürfen leer sein, wenn sie als solche gekennzeichnet sind (z. B. `54-processing`).

## 4. Whitelist (kanonische Struktur)

| Pfad | Zweck | Pflicht |
|---|---|---|
| `5-medinix-core/<dekade>/<NNN>-<dienst>.nix` + generierte `AGENTS.md`/`README.md` | Module nach ADR-0000 | ja |
| `5-medinix-core/50-foundation/` (Engine, Factory, Contract, Profiles, Registry, memory-policy, creds, repl.nix, **smoke-test.nix**, **vm-smoke-test.nix**) | geteilte Logik, Foundation & REPL. **Tests liegen hier**, neben dem Vertrag, den sie prüfen (Dezimalrahmen) — es gibt keinen eigenen `tests/`-Ordner mehr. | ja |
| `Batches/B<NN> - <Thema>/` | Review-Scheiben: `prompt.md` + Symlinks je Batch (Methode: `Batches/README.md`); `merged.md` ist Build-Output und ignoriert | ja |
| `packages/<name>/` | Nix-Derivationen und mitgelieferte Python-Pakete (Paket-Layout mit `default.nix`); ein Ordner mit `default.nix` ist von der 4-Dateien-Regel ausgenommen | ja |
| `scripting/{runtime,eval,github}/<tool>/` | ausführbare Werkzeuge und Skripte ohne Dienstidentität, außerhalb des Dezimalbestands (kein `num`, kein Anker); `MANIFEST.tsv` ordnet Eigentümer, Zweck, Aufruf und Status zu | ja |
| `docs/adr/` `arch/` `modules/` `examples/` | Wissensbasis (ADRs, Architektur, Moduldoku, Beispiele) | ja |
| `docs/agents/<kategorie>/<skill>/` (`SKILL.md` + `references/`/`templates/`/`tools/`) | Agenten-Skills | ja |
| `docs/audit/<jahr-monat>/` (+ `repo-cleanup/<original-pfad>/`) | **einziges** Archiv für Ausgemustertes | ja |
| `docs/archive/` | thematische Alt-Doku (z. B. `ARCHIVE-sops-nix-deprecated.md`) | ja |
| `docs/anchors/` | eingelagerte Semantic-Anchor-Definitionen (engl., **Apache-2.0**, © LLM-Coding), referenziert von `docs/TERMINOLOGY.md` | ja (Fremdmaterial) |
| `todo/tasks.json` | Aufgaben-Quelle (SSoT) | ja |
| `docs/MCP-SETUP.md` | MCP-Server + Konvention der Kante Skills -> MCP | ja |
| `docs/NIXOS-ANCHORS.md` | NixOS-Vokabular (Semantic Anchors) mit Quelle + Durchsetzung; Katalog-Lint via `tools/checks/governance.py` | ja |
| `docs/adr/` | Entscheidungen (`ADR-<id>-<slug>.md`), Formregel via `tools/checks/graph.py`; das Architektur-Manifest ist **ADR-0003** (die 5 Prinzipien = AB-047…AB-051) | ja |
| `docs/INDEX.md` | Dokumentations-Übersicht und Service Map | ja |
| `tools/` `.github/workflows/` | Werkzeug, CI | ja |
| `docs/*.md` flach | nur Leit-/Zeigerdokumente (INDEX, CONVENTIONS, AUDIT-LEDGER, HANDOFF-AN-NEXT-AGENT, ADMIN-HANDOFF, UPSTREAM-SOURCES, NIXOS-RESOURCES, RUNBOOK, TERMINOLOGY, TODOs derzeit) | ja |
| Wurzel: `flake.nix` `default.nix` `flake.lock` `statix.toml` `mkdocs.yml` `.gitignore` `LICENSE` `README.md` `AGENTS.md` `map.md` `CLAUDE.md` `GEMINI.md` `ROADMAP.md` `SCRATCHBOARD.md` `skills-lock.json` | Projekt-Interface | ja |
| `opencode.json` | maschinenspezifisch, bewusst gitignoriert | Ausnahme |

**Zeiger-Regel:** Eine Information existiert **einmal**. Zweitfassungen werden zum Zeiger
(5-Zeilen-Datei mit Verweis + Archivpfad), niemals stillschweigend gelöscht.

## 5. Nicht ins Repo (Blacklist)

- Fremdregelwerke/Fremdmanifeste (`.agents/`, `docs/GEMINI.md`) — Agenten-Regeln stehen **nur** in `/AGENTS.md`.
- Flache Zweitfassungen (`docs/SKILL-*.md` neben `docs/agents/<skill>/`, `docs/CHANGELOG.md` als Kopie).
- Code-Dumps in Markdown (z. B. `59-guardrails-export.md`) — Code lebt in `.nix`.
- Archive außerhalb `docs/audit/<jahr-monat>/` oder `docs/archive/`.
- Artefakte (`*.log`, `__pycache__/`, `*.pyc`, `.directory`) — gitignoriert heißt nicht aufgeräumt.
- Handgepflegte Planungslisten (zweite Roadmap) — alles wird aus den Quellen **abgeleitet**.

Maschinenlesbar stehen die Regeln als `AB-0xx` im Korridor
(`.agent-state.json` → `corridor.blacklist`).

## Leitplanken: Quarantäne und Vorher-Stand

- **Quarantäne statt Löschen.** Inhalte werden nie mit `rm` entfernt. Ausgemustertes wird mit `mv` nach `docs/archive/` verschoben oder als Stub mit `sha256` ersetzt, damit Historie und Belege bleiben.
- **Vorher-Stand prüfen.** Bevor ein Werkzeug in-place schreibt, muss `git status --porcelain` leer sein. Ein schmutziger Arbeitsbaum wird zuerst aufgeräumt und nicht überschrieben.

## 6. Arbeitsweise — Denken vor Tippen (Methodenwahl & Reflexe)

> **Prosa-Quelle:** `AGENTS.md` §Verifikations-Disziplin (Phasen 1–4). Hier die
> **kurze, prüfbare** Fassung. **Korridor-Index:** `AB-037` (Parser), `AB-038`
> (Zwei-Versuche-Stop). Kein zweiter Ort — nur gespiegelt.

**Vor dem ersten Tastendruck — 3 Fragen schriftlich:**
1. Was ist das für eine Sache? (Datei · Daten · Struktur · Zustand)
2. Welches Werkzeug ist für **diese Klasse** das richtige?
3. Woran merke ich, dass die Methode falsch ist?
→ Unbeantwortbar? **Mehr lesen, nicht mehr tippen.**

**Erst die Klasse, dann das Werkzeug:**

| Klasse | Reflex (falsch) | richtig |
|---|---|---|
| JSON/YAML/TOML ändern | `sed` · `index()` · Concat · f-String | `json.load→dump` · `ruamel.yaml` · `tomlkit` |
| mehrzeilige Logik | Inline-Heredoc | Datei unter `tools/` |
| Logik in Nix | Regex/Text in `.nix` | Nix-Expression |
| Zustand ändern | Ad-hoc-Kommando | deklarative `.nix`-Datei |
| Version prüfen | `git log` lesen | `git log --format=…` + Parser |

**Zwei-Versuche-Stop (`AB-038`):** Versuch 1 scheitert → Ursache prüfen (kein
Variante-B-Reflex). Versuch 2 scheitert → die **Methode** ist falsch, nicht die
Details → Wurzel klären oder fragen. **Kein dritter Versuch derselben Methode.**

**Beweis-Last:** Nicht „hoffentlich", sondern „funktioniert, **weil X**" — X
**vor** der Mutation zeigen (Roundtrip · `diff` · `--dry-run`). Kein X → mehr
Info, nicht mehr tippen.

**Anti-Muster (Vorzeichen — eines erkannt = STOPP):** Text-Mutation auf
Struktur · Inline-Skript · derselbe Fix erneut · „nur noch eine Kleinigkeit" ·
Erklärung länger als die Aktion · Grund suchen, es *doch* so zu machen.

**SSoT-Pflicht:** Wer Aufgaben, ADRs oder Dienste ändert, pflegt ausschließlich die SSoT-Quellen (`todo/tasks.json`, `50-foundation/registry.nix`). Das Repo verzichtet auf abgeleitete Markdown-Generatoren. Ordner-`AGENTS.md` werden via `tools/medinix-cli.py meta check-docs` validiert.

**CI-Beweis statt CI-Behauptung:** „grün" nur, wenn **alle** Workflows des
Head-SHA gezählt wurden — nie aus einem einzelnen Lauf verallgemeinern:

```bash
gh run list --limit 12 --json name,conclusion,headSha
```

**Dead-Config (deklariert ≠ wirkt):** Jede Option/jedes Feld braucht einen
**Leser**. Vor jedem „das ist doch konfigurierbar" greppen:

```bash
grep -rn "<name>" --include=*.nix . | grep -v "\.git/"   # Definitionen vs. Leser
```

**Absicht vor Konsistenz:** Ein Review-/Subagent-Befund ist Rohmaterial, kein
Auftrag. Vor der Umsetzung drei Fragen: (1) richtiger Baum/Commit? (2) Befund
messbar bestätigt? (3) **bleibt die Absicht erhalten** — läuft das Feature
danach noch? Ein Fix, der ein laufendes Feature abschaltet (Default umlegen,
ein Paket-Flag überschreiben), ist kein Fix.

## ADRs: Formregel (verbindlich)

ID-Schema (SSoT: `docs/adr/llm-index.json` -> `naming`): Dekaden-ADR `ADR-5x` (51–59,
eine Datei je Dekade, 50–59) · Verfassung/Grundlagen `ADR-00xx` (0000, 0001, 0002,
0003, 0010, 0011, 0019, 0040). Die frueheren Dienst-IDs (5043, 511, 551, 570 …)
leben als Abschnittsanker `#adr-<nummer>` in der Dekaden-Datei weiter.
Datei `ADR-<id-ohne-praefix>-<slug>.md`; Front-Matter `id:`
traegt die ID; Ueberschrift `# ADR-<id>: <Titel>`; jede Datei steht im `llm-index.json`.
Geprueft von `python3 tools/checks/graph.py` (order-lint): Fehler bei fehlender/doppelter id,
Dateiname != id, fehlender Index-Registrierung; Legacy-Domain-Namen (`ADR-52-*`) und
Slug-ids werden als Kurationsliste ausgegeben.

## Projekt-Skills: Sichtbarkeit per Symlink

Projekt-Skills liegen im Repo (`docs/agents/<kategorie>/<skill>/`). Der Agent findet sie ueber
`~/.config/opencode/skills/<name>` - dort liegen **Symlinks** auf die Repo-Ordner
(`bash tools/setup-dev.sh --skills`, idempotent; `--dry-run` zeigt nur an). Die Symlinks sind
maschinenlokal und werden deshalb nicht versioniert; nach einem frischen Clone einmal ausfuehren.
Die formale Seite (`name` == Ordnername, eindeutig; `description` vorhanden) prueft
`python3 tools/checks/governance.py` in `order-lint`.

Nicht jeder Skill wird verlinkt: `tools/gate-policy.json` schaltet die Sichtbarkeit fuer
Skills ab, die zu fremden Workflows oder anderen Projekten gehoeren (Inhalt bleibt im Repo,
versioniert). Der Linker raeumt ausgeschlossene Symlinks selbst weg.

Offene Nacharbeit: 18 der 29 Projekt-Skills haben eine Trigger-Beschreibung unter 80 Zeichen
(der Check listet sie als Hinweis) - die Beschreibung ist der einzige Trigger, den die Session
ohne Laden sieht.

## Die Kette: sechs Knoten, sieben Kanten

Jede Kante hat entweder einen **Check** oder einen **begruendeten Ausnahme-Eintrag** - beides ist
versioniert, Prosa allein genuegt nicht.

| Kante | Was geprueft wird | Check |
|---|---|---|
| Code -> Manifest | Registry-Dienst mit Port braucht `medinix.manifest.<name>`; kein Manifest-Key ohne Registry-Dienst | `tools/checks/graph.py` (order-lint), Ausnahmen: `tools/gate-policy.json` |
| Code -> ADR | jeder `adr:`-Verweis im Modul-Header zeigt auf eine existierende ADR-ID; ein Verweis auf den DATEINAMEN ist immer ein Fehler | `tools/checks/graph.py` (order-lint), Altfaelle: `tools/gate-policy.json` |
| ADR -> Index | Datei steht in `docs/adr/llm-index.json`; id/Dateiname/Ueberschrift passen | `tools/checks/graph.py` |
| Docs -> Synchronisation | Ordner-`AGENTS.md` sind synchron mit Metadaten | `tools/medinix-cli.py meta check-docs` |
| Skills -> Sichtbarkeit | jeder Projekt-Skill hat einen Symlink (bzw. steht bewusst auf der Ausschlussliste) | `tools/setup-dev.sh --skills --dry-run` (lokal), `tools/checks/governance.py` (Form, CI) |
| Skills -> MCP | wer einen Server aufruft (`tools["x"]`/`tools.x.`/`mcp__x`, auch in `references/`), deklariert ihn als `mcp: [x]`; deklarierte Server muessen in `tools/gate-policy.json` stehen | `tools/checks/governance.py` (order-lint) — siehe `docs/MCP-SETUP.md` |
| Korridor -> Checks | Muster der AB-Regeln (DynamicUser, media als Primaergruppe, stateDir-Suffix, hartkodierte uid) sind maschinell geprueft | `tools/checks/governance.py` (order-lint), Ausnahmen: `tools/gate-policy.json` |
| NixOS-Idiome | Klassische-Distro-Reflexe der Schicht 0a (unreine Quellen, Store-Schreibzugriff) | `tools/checks/security.py --p0-only` (order-lint) |

Regel bei jedem Fund: entweder **fixen** oder eine **Ausnahme mit Begruendung** in die jeweilige
Allowlist/den Korridor eintragen. Allowlist-Eintraege ohne Wirkung melden die Checks selbst
(„stale") - die Listen duerfen nur schrumpfen.

## Die Kette — Checks statt Handarbeit

Qualität ist im Repo nicht Prosa, sondern **CI**. `order-lint` (`.github/workflows/order-lint.yml`) erzwingt:

- `folder_lint.sh` — Ordnerregel ≥ 3 Dateien (Ausnahmen: §1)
- `check_skills.py` — Skill-Form + MCP-Deklaration
- `check_adrs.py` — ADR-Formregel + `docs/adr/llm-index.json`
- `check_manifest_edge.py` — Registry → Manifest
- `check_sources.py` — jedes Modul nennt Upstream-Quellen
- `check_corridor.py` — Korridor-Muster (AB-Regeln)
- `check_nixos_anchors.py`, `check_banned_technologies.py`, `nixos_idiom_audit.py --p0-only`
- Generator-Frische: `gen_todo.py --check`, `gen_service_map.py --check`, `gen_plan.py --check`

Dazu `flake-check.yml` (`nix flake check`) und `docs-index.yml` (INDEX aktuell).

**Fail-closed:** Alle Guardrails sind `config.assertions` — eine Fehlkonfiguration bricht den **Build**, nicht den Betrieb.

**Stand (verifiziert in `flake.nix`):** Die Flake-Inputs sind nur `nixpkgs` und `flake-utils`. Kein FlakeHub, kein Magic-Nix-Cache, kein flake-checker.

## Recherche- & Verifikations-Hierarchie (Ground-Truth-Whitelist)

Um Halluzinationen und veraltete Workarounds bei KI-Recherchen (Meister/Rechercheur-Muster) deterministisch auszuschließen, gilt für alle Analysen und Coding-Aufgaben eine verbindliche Quellen-Hierarchie:

1. **Ebene 1 — Lokale Verfassung (Höchste Priorität):**
   - `ADR-0000` (Dezimalrahmen-Verfassung), `ADR-0010` (Port-Deklaration), `50-foundation/BANNED_TECHNOLOGIES.md`, `50-foundation/hardening-profiles.nix`, `SCRATCHBOARD.md`.
   - Jeder externe Vorschlag, der diesen Regeln widerspricht (z. B. SQLite-Schreibzugriffe, Docker-Container, `time.sleep`-Polling, imperativer State außerhalb von `/var/lib`), ist a priori ungültig und sofort abzuweisen.

2. **Ebene 2 — Offizieller Upstream (Verbindliche Referenzen):**
   - Offizielle NixOS-Optionen: `search.nixos.org` (Version 24.11+ / unstable).
   - Nixpkgs Source Code: `nixos/modules/*` und `pkgs/*` im offiziellen Nixpkgs-Repository.
   - Offizielle Dokumentation: NixOS Manual (`nixos.org/manual/nixos`), nix.dev, offizielle systemd-Manpages (`man systemd.exec`, `man systemd.service`).

3. **Ebene 3 — Strikte Blacklist (Unzulässige Quellen):**
   - Veraltete Medium-Blogs, Dev.to-Artikel oder Tutorials vor 2024.
   - Ungeprüfte Reddit-Snippets (`r/NixOS`), GitHub-Gists ohne Flake-Kontext oder Chat-Zusammenfassungen.
   - Drittanbieter-Flake-Generatoren oder Wrapper, die nicht im Projekt sanktioniert sind.

## Doku-Zielgrößen und Metadaten (#72/#56, maschinell geprüft)

Ein Dokument, eine Leserfrage: „Warum entschieden" = ADR, „Wie bediene ich
das" = README, „Was tue ich um 3 Uhr nachts" = Runbook. Zielgrößen sind
Decken in Zeilen, keine Füllziele:

| Typ | Decke | Regel |
|---|---|---|
| ADR (`docs/adr/`) | 160 | Eine Entscheidung; länger = zwei ADRs |
| Modul-/Dienst-README | 300 | Bedienung + Grenzen; mehr gehört in Code/Runbook |
| Runbook | 500 | Checklisten statt Prosa |
| Architektur (`docs/arch/`) | 600 | Diagramm + Links nach unten |
| Sonstige Doku (`docs/`) | 400 | Teilen statt wachsen lassen |
| Gesetz/Verfassung, Archiv, Audit, generiert | — | Ausnahme bzw. Beleg/Spiegel, keine Leser-Doku |

Geprüft von `tools/checks/docs_standards.py` (über das Spiderweb-Gate in
`verify.sh --fast`): Bestand über der Decke ist in
`tools/checks/docs-size-baseline.json` eingefroren. Rot wird nur
Verschlechterung — neues Dokument über Decke, Wachstum eines
eingefrorenen, veralteter Baseline-Eintrag. Schrumpfen ist freiwillig;
fällt eine Datei unter ihre Decke, wird ihr Eintrag gestrichen (Ratsche).
Benennung/Gruppierung bleiben wie gewachsen (Dezimalrahmen bzw.
Leserfrage); eine Umbenennungs-Welle ohne Leser wäre Massen-Edit ohne
Nutzen und findet nicht statt.

Metadaten bleiben schlank (#56): Pflicht ist nur, was ein Gate liest —
`title` + `status` (Spiderweb-Minimum). `id` und `ref.code` werden
geprüft, **wenn sie dastehen** (Eindeutigkeit bzw. Ziel existiert;
diese Datei ist der Pilot), sind aber keine neue Pflicht für alle
Dokumente: kein Leser, kein Nutzen, nur Massen-Edit. ADR-IDs prüft
bereits `tools/checks/graph.py`, `provides`/`requires` leben in den
nixmeta-Headern der Module, Audit-Daten ersetzt die Git-Historie.
Bekannte ID-Dubletten sind in der Baseline eingefroren; neue werden rot.
