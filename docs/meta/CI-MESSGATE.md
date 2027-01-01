# CI-Messgate (Issue #151)

Wiederholbare Messung der Standard-Lane gegen Luigis Ziel:
**5 Minuten Ziel, 10 Minuten harte Obergrenze.** Keine Workflow-Datei
wird hierfuer angefasst; gemessen wird aus GitHub-Check-Runs.

## Baseline (gemessen 2027-01-01)

Zwei gruene Standard-Laeufe identischer Abdeckung (15 Jobs:
`standard (eval-0)`, `standard (checks-0..11)`, `standard (packages-0)`,
Sammel-Job `flake-check`), Quelle `docs/meta/ci-baseline.json`:

| Lauf | Wandzeit | laengster Job |
|---|---|---|
| PR #290, Head `34af432` | 499 s | checks-6, 185 s |
| PR #291, Head `9382ab8` | 485 s | checks-3, 183 s |

Median 492 s: **Obergrenze eingehalten, 5-Min-Ziel verfehlt.**
Die Wandzeit enthaelt Runner-Warteschlange (Jobs starten gestaffelt);
kein Einzeljob reisst auch nur 200 s. Stufe-1-Referenz aus #151:
vorher 33-43 min, nach PR #152 3m41s.

Ehrlich fehlend: Schrittdauern, Cache-Groesse sowie Upload- und
Eviction-Zeit gibt die Check-Runs-API nicht her. Sie stehen in der
Baseline als `null` mit Begruendung, werden nie geschaetzt. Es gibt
keinen Store-Cache (D8), also sind Upload/Eviction heute nicht
anwendbar; sie werden erst mit einem Stufe-2-Cache messbar.

## Gate

```bash
python3 tools/ci-messgate.py            # liest docs/meta/ci-baseline.json
python3 -m unittest tools/tests/test_ci_messgate.py
```

Fail-closed: Abdeckung nicht identisch, roter Job oder weniger als
zwei Laeufe = Exit 2, kein Urteil. Median ueber 600 s = Exit 1.

## Stufe-2-Schwelle

Stufe 2 (Store-Cache, D8-Ausnahme, Luigis Regel-4-Entscheidung) erst,
wenn der Median aus mindestens drei gruenen Laeufen identischer
Abdeckung ueber 600 s liegt. Darunter reicht Stufe 1; das verfehlte
5-Min-Ziel ist dann ein Warteschlangen-/Shard-Thema, kein Cache-Kauf.
