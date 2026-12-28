---
title: nixmap × mediNix-core — Konzept-Abdeckung
status: active
---
# nixmap × mediNix-core — Konzept-Abdeckung

Stand: 2026-11-29 · Quelle: `https://vimjoyer.com/nixmap/` (Graph-JSON inline in der Seite, 131 Knoten)
· Erzeugt mit einer Einmal-Analyse über `50-foundation` … `59-guardrails` + `flake.nix` + `packages/`.

## Wozu das hier ist

Die nixmap ist ein **Begriffsgraph**: jeder Knoten kennt seine `requires` (was er voraussetzt).
Diese Ordnung ist die eigentliche Aussage — *welches Konzept auf welchem aufbaut*.
Sie ist keine Prüfregel über Quelltext. Prüfbar wird sie erst durch eine Brücke:
**Code-Konstrukt → Knoten**. Genau diese Brücke steht in `nixmap-concept-map.tsv`.

Daraus folgen zwei Dinge, die ein Regel-Linter (`statix`) nicht liefert:

1. **Voraussetzungs-Check** — ein Konstrukt wird benutzt, seine `requires`-Kette fehlt.
2. **Review-Reihenfolge** — Ordner werden nach Fundamentnähe geprüft, nicht alphabetisch.

## Die Brücke: 21 detektierbare Konstrukte

`nixmap-concept-map.tsv` enthält Konstrukt, Knoten, Karten-Titel, Regel-ID und Knoten-Tiefe
(0 = Wurzel `Welcome`, 15 = `mkif`). Gemessen in diesem Repo:

| Konstrukt | Knoten | Tiefe | Dateien | Ordner |
|---|---|---|---|---|
| `lib.*` | `lib` | 9 | 54 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability, 59-guardrails, flake.nix, packages/ |
| `let … in` | `let-in` | 6 | 53 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability, 59-guardrails, flake.nix, packages/ |
| `inherit` | `inherit` | 8 | 50 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability, 59-guardrails, flake.nix, packages/ |
| `mkIf` | `mkif` | 15 | 37 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability, 59-guardrails |
| `rohes if … then … else` | `if-then-else` | 6 | 36 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability, flake.nix, packages/ |
| `systemd.services.X` | `nixos-services` | 11 | 31 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability, 59-guardrails, flake.nix |
| `// (Attributset-Merge)` | `merging` | 12 | 22 | 50-foundation, 51-access, 53-ingestion, 54-processing, 55-core, 57-maintenance, 58-observability, flake.nix, packages/ |
| `mkOption` | `mkoption` | 14 | 21 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability |
| `types.*` | `option-types` | 15 | 20 | 50-foundation, 51-access, 52-security, 53-ingestion, 54-processing, 55-core, 56-exposition, 57-maintenance, 58-observability |
| `{ lib, pkgs, … }: (Argument)` | `set-arguments` | 8 | 16 | 50-foundation, 51-access, 52-security, 53-ingestion, 59-guardrails, flake.nix |
| `… (Ellipse)` | `ellipsis` | 9 | 9 | 50-foundation, 51-access, 52-security, 59-guardrails, packages/ |
| `rec { … }` | `rec` | 8 | 7 | 50-foundation, 51-access, 52-security, 53-ingestion |
| `{ config, … }: (Argument)` | `config-argument` | 13 | 6 | 50-foundation, 51-access, 52-security, 59-guardrails |
| `assert … / throw …` | `throw-assert` | 7 | 3 | 50-foundation, flake.nix |
| `imports = [ … ]` | `imports` | 11 | 3 | 50-foundation, flake.nix |
| `with pkgs; / with lib;` | `with` | 8 | 2 | 50-foundation, flake.nix |
| `callPackage` | `callpackage` | 10 | 2 | 53-ingestion, flake.nix |
| `mkDerivation` | `mkderivation` | 10 | 2 | flake.nix, packages/ |
| `overlays` | `overlays` | 13 | 1 | flake.nix |
| `flake / inputs / nixosSystem` | `flakes` | 11 | 1 | flake.nix |
| `imports = lib.optional … cfg.` | `module-recursion` | 16 | 0 | — |

**20 von 21** detektierbaren Knoten sind im Repo belegt.
Die übrigen **110 der 131 Karten-Knoten** sind Sprach- und Ökosystem-Grundlagen
(Strings, Zahlen, Listen, Attribute-Sets, Laziness …). Sie lassen sich nicht an einem
Konstrukt festmachen — sie sind in jedem Modul ohnehin vorhanden. Für sie taugt die Karte
als Lernpfad, nicht als Messgröße.

## Die sechs Entscheidungen (D-15) gegen die Karte

| Entscheidung | Knoten | Tiefe | Messung im Repo |
|---|---|---|---|
| D-15-04 `with` verbieten | `with` | 8 | 2 Datei(en): 50-foundation, flake.nix |
| D-15-03 `assert` → `assertions` | `throw-assert` | 7 | 3 Dateien |
| D-15-05 `rec` nur bei Selbstreferenz | `rec` | 8 | 7 Dateien |
| D-15-01 `//` → `lib.recursiveUpdate` | `merging` | 12 | 22 Dateien |
| D-15-02 rohes `if` → `lib.mkIf` | `mkif` / `if-then-else` | 15 / 6 | `mkIf` in 37 Dateien; rohe `if … then` in 36 Dateien (**Kandidaten, nicht bewertet**) |
| D-15-06 bedingte Imports verbieten | `module-recursion` | 16 | **0 Treffer** — das Muster `imports = … lib.optional cfg.` kommt nicht vor |

Zwei Befunde daraus:

- **D-15-06 ist derzeit nicht nachweisbar**, nicht weil es sauber ist, sondern weil das Muster
  in `check-nixmap.py` zu eng ist (nur `lib.optionals? (cfg|config).` auf einer Zeile).
- **D-15-02 hat eine messbare Kandidatenmenge** (rohe `if … then` in 36 Dateien).
  Der Checker prüft diese Regel gar nicht, obwohl der Docstring sie als „Regel 5" behauptet.

## Knoten ohne Entsprechung

Genau ein detektierbarer Knoten hat **null Treffer**:

- `module-recursion` (Conditional imports and infinite recursion, Tiefe 16) — Muster: `imports = … lib.optional cfg.`

Das ist **kein Beweis**, dass keine bedingten Imports existieren: das Muster ist zu eng
(nur `lib.optionals? (cfg|config).` auf einer Zeile). Ein breiterer Check
(`imports` mit `if`/`optional` in beliebiger Form) ist der nächste Schritt — siehe S-22.

Zusätzlich fehlt in der Karte selbst ein Knoten für **`mkMerge`** — im Graphen gibt es nur
`merging` (Tiefe 12). Wer `mkMerge` prüfen will, hängt den Check an
`merging`, nicht an einen eigenen Knoten.

## Review-Reihenfolge aus der Topologie

Sortiert nach „wie viel Fundamentfläche berührt der Ordner" (Anzahl Knoten mit Tiefe ≤ 9):

1. `50-foundation` — 16 Knoten, davon 9 im Fundamentbereich
2. `51-access` — 13 Knoten, davon 7 im Fundamentbereich
3. `52-security` — 12 Knoten, davon 7 im Fundamentbereich
4. `53-ingestion` — 12 Knoten, davon 6 im Fundamentbereich
5. `59-guardrails` — 8 Knoten, davon 5 im Fundamentbereich
6. `54-processing` — 9 Knoten, davon 4 im Fundamentbereich
7. `55-core` — 9 Knoten, davon 4 im Fundamentbereich
8. `56-exposition` — 8 Knoten, davon 4 im Fundamentbereich
9. `57-maintenance` — 9 Knoten, davon 4 im Fundamentbereich
10. `58-observability` — 9 Knoten, davon 4 im Fundamentbereich

Das ist die Reihenfolge, in der ein Review Fehler *findet* statt sie zu erraten: erst die
Sprachebene (`50-foundation`), dann Modul-/Options-Merge, dann die Dienste.

## Grenzen — was dieser Report nicht ist

- **Keine Normativität.** Ein fehlender Knoten ist kein Defekt; die Karte beschreibt Lernpfade,
  nicht Konformität. `50-foundation` ohne `overlays` ist eine Architekturentscheidung, kein Fehler.
- **Regex, kein AST.** `with` in mehrzeiligen `let`, `assert` verschachtelt, `//` über
  Zeilenumbrüche — all das sieht diese Messung nicht. Der belastbare Schritt wäre
  `nix-instantiate --parse` bzw. `rnix`.
- **Die Karte ist didaktisch, nicht normativ.** Sie stammt aus einem Lernprojekt
  (Vimjoyer), nicht aus nixpkgs. Begriffe und Reihenfolge sind brauchbar; Verbindlichkeit
  entsteht erst durch `docs/archive/todo/decisions.json` (D-15-01 … 06).

## Aktualisieren

1. `https://vimjoyer.com/nixmap/` laden, im Quelltext `<script type="application/json">` extrahieren
   (131 Knoten, enthält `requires`, `x/y`, `kind`).
2. `python3 check-nixmap.py` + diese Tabelle gegen die neue Knotenliste prüfen.
3. `docs/meta/SCRATCHBOARD.md` S-26 fortschreiben.
