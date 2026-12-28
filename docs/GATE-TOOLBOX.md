---
title: Prüfwerkzeugkasten (Gate-Toolbox)
status: active
---
# Prüfwerkzeugkasten (Gate-Toolbox)

> Stand: 2026-12-20, Arbeitspaket 1 (Gate-Core) auf Basis `f9cc801`.
> Zielbild und Migrationsplan: Astra-Architekturreview vom 2026-12-20.
> Kanonische Check-Registry: [`tools/gate/registry.json`](../tools/gate/registry.json).
> Vollständige Bestandsmatrix: [Prüf-Inventar](gate-inventory.md).

## Zweck und Stand

Arbeitspaket 1 legt den **einen lesenden Einstieg** für die Prüflandschaft an:
eine zentrale, selbstvalidierende Check-Registry, feste Check-IDs, Gruppen,
Profile und die vollständige Zuordnung der bisherigen Einstiege.

**In Arbeitspaket 1 wird noch keine Prüfung ausgeführt.** `medinix check …`
ist ausschließlich lesend; `tools/verify.sh`, `tools/medinix-cli.py gate`,
CI-Workflows und Baselines bleiben unverändert. Die Ausführung über den neuen
Runner folgt in Arbeitspaket 2, der Umbau von `verify.sh` zum Wrapper in
Arbeitspaket 3.

## Bedienung

```bash
tools/medinix check --list                 # Übersicht: Profile, Gruppen, Beispiele
tools/medinix check --list --verbose       # zusätzlich Beschreibungen
tools/medinix check --list --json          # maschinenlesbare Übersicht
tools/medinix check fast --list            # konkreter Fast-Prüfplan
tools/medinix check full --list            # konkreter Full-Prüfplan
tools/medinix check security --list        # Fachgruppe
tools/medinix check flake --list           # 80 Flake-Checks
tools/medinix check --explain ratchet.structure
```

Alternativ direkt:

```bash
python3 -B tools/medinix-cli.py check --list
```

`tools/medinix` ist ein dünner Wrapper auf `tools/medinix-cli.py`. Der alte
Einstieg `python3 -B tools/medinix-cli.py gate …` (17 Checks) und
`bash tools/verify.sh --fast|--eval|--full` bleiben unverändert bestehen.

## Profile

| Profil | Checks | Herkunft | Bedeutung |
| :--- | ---: | :--- | :--- |
| `fast` | 22 | `verify.sh --fast` (18 Jobs) | Schnelle tägliche Prüfung; Aggregate wie `security` sind in einzelne Check-IDs aufgelöst. |
| `eval` | 23 | `verify.sh --eval` | Fast plus `nix.stack-eval` (Auswertung von `mediNix-stack-eval`). |
| `full` | 36 | `verify.sh --full` (34 Jobs) | Alle Repository-Gates plus `nix.flake-eval`; **evaluiert** die 80 Flake-Checks, baut sie aber nicht. |
| `flake` | 80 | `flake.nix` / CI `flake-check.yml` | Die 80 Flake-Checks einschließlich Builds (heute in der CI). |
| `all` | 124 | Vereinigung `fast ∪ eval ∪ full ∪ flake` | Zielbild der gesamten regulären Prüfstrecke. |

Profile sind in der Registry explizit definiert (`all` als Vereinigung). Die
Zielbeziehung `fast ⊆ eval ⊆ full ⊆ all` ist noch **nicht** erfüllt; die
Abweichung ist bewusst dokumentiert (siehe unten) und wird in Arbeitspaket 2/3
aufgelöst.

## Gruppen

`security`, `architecture`, `law`, `ratchet`, `docs`, `governance`, `quality`,
`systemd`, `tests`, `nix`. Ein Check darf mehreren Gruppen angehören, zum
Beispiel `ratchet.systemd-security` (`ratchet`, `systemd`, `security`) oder
`security.nixmeta`-nahe Flake-Negativtests (`nix`, `tests`, `security`).

## Fast-/Full-Unterschiede (Ist-Zustand)

- **Gemeinsam in Fast und Full (12):** `governance.scratchboard`,
  `law.legacy-required`, `ratchet.banned-tests`, `ratchet.loss-guard`,
  `security.banned`, `security.corridor`, `security.host-hygiene`,
  `security.polling`, `security.secrets`, `security.systemd`,
  `systemd.hygiene`, `tests.network-contract`.
- **Nur in Fast (7):** `architecture.nixmeta`, `quality.nixfmt.changed`,
  `quality.nix-parse.changed`, `quality.statix`, `quality.deadnix`,
  `quality.ruff`, `quality.shellcheck`.
- **Nur in Full (21):** unter anderem `quality.nixfmt.repository`,
  `architecture.dendritic`, `architecture.manifest`, `architecture.anchors`,
  `architecture.idioms`, `docs.sync`, `docs.links`, `docs.karte`,
  `governance.skills/tasks/adrs/sources/nixmap/cockpit`,
  `ratchet.structure`, `ratchet.systemd-security`, `systemd.verify`,
  `law.selftest`, `law.mutations`, `quality.no-c-sources`, `nix.flake-eval`.
- **Flake-Inventar:** 80 Checks (41 Negativtests, 39 positive/strukturelle
  Checks). Full enthält nur `nix.flake-eval` (Evaluation ohne Build); die
  Einzel-IDs liegen im Profil `flake`.

Die vollständige Job-für-Job-Zuordnung steht im [Prüf-Inventar](gate-inventory.md).

## 18 Gesetzes-Fixtures

Alle 18 Fixture-Fälle aus `tools/gesetz/ratschen/ERWARTUNG.tsv` sind als
Inventar in der Registry erfasst und werden gegen die TSV validiert. Sie
gehören zu `law.mutations` (Full-Profil); der Altprüfer selbst bleibt zunächst
als Legacy bestehen (`law.legacy-required`, `law.selftest`, `law.mutations`).

## Bewusst offene Punkte (aus dem Review, nicht in Arbeitspaket 1 geändert)

| Befund | Stand nach Arbeitspaket 1 |
| :--- | :--- |
| **GATE-01** getrennte Prüfpläne | Check-IDs, Gruppen und Profile sind zentral; `verify.sh`/`gate` werden in AP2/AP3 angebunden. |
| **GATE-02** Fast/Full nicht sauber aufgebaut | Ist-Abweichung inventarisiert und sichtbar; Angleichung in AP2/AP3. |
| **GATE-03** Full baut Flake-Checks nicht | Als `nix.flake-eval` (nur Evaluation) vs. Profil `flake` (Build) explizit getrennt. |
| **GATE-04** Altprüfer-Legacy | Als `legacy: true` markiert; semantische Ablösung in AP4. |
| **GATE-05** doppelte Pflichtartikel-Auswertung | Noch nicht umgebaut; Adapter in AP2/AP4. |
| **GATE-06** fehlende Linter enden mit Exit 0 | In den Beschreibungen der Linter-Checks dokumentiert; Policy-Entscheidung/Statusmodell in AP2. |

## Validierung und Tests

```bash
python3 -B tools/gate/registry.py --check --json
python3 -B tools/tests/test_gate_registry.py
```

Die Registry validiert beim Laden u. a.: eindeutige Check-IDs, bekannte
Gruppen/Profile, keine Vereinigungssprofile an Einzelchecks, gültige
Ausführungsdaten, existierende Quelldateien, vollständige Verify-/CLI-Zuordnung,
Flake-Anzahl, Workflow-Referenzen und die Übereinstimmung der 18 Fixtures mit
`ERWARTUNG.tsv`.
