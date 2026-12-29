# Changelog

Alle nennenswerten Änderungen an mediNix-core, neueste zuerst.
Format: CalVer `YY.MM.DD` nach [`docs/RELEASE-POLICY.md`](docs/RELEASE-POLICY.md)
(SSoT `release-policy.json`), Abschnitte nach
[`.github/RELEASE_NOTES_TEMPLATE.md`](.github/RELEASE_NOTES_TEMPLATE.md).

Regeln (Luigi-Entscheidung 2026-12-27, #70):

- Jeder PR trägt seine Änderung unter **Unreleased** ein (ein, zwei Zeilen,
  Issue-Nummer dazu) — nicht erst beim Release rekonstruieren.
- Beim Release (Tag erst nach Deploy, RELEASE-POLICY §10) wird Unreleased
  zum datierten Abschnitt und in die GitHub-Release-Notes übernommen.
- Ältere Historie vor dieser Datei steht in `git log` und den ADRs; sie wird
  nicht nachträglich erfunden.

## [Unreleased]

### Added

- Lock-Update-Takt, Closure-Diff (`nix store diff-closures`/`nvd`) und
  Rollback-Runbook als Policy + Gate (#157).
- Diese Changelog-Mechanik: `CHANGELOG.md` plus Gate gegen Drift (#70).
- Einstiegspfad mit Lesereihenfolge, Zeitbudget und erstem sicheren PR (#46).

## [26.12.19] - 2026-12-19

Erster CalVer-Tag. Details stehen in den GitHub-Release-Notes zu diesem
Tag; hier wird nichts nachträglich rekonstruiert.
