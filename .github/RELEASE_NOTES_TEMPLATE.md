# Release-Notes-Vorlage (GitHub Releases)

Diese Vorlage orientiert sich an den Release Notes von Caddy: kuratierte,
menschenlesbare Abschnitte statt einer automatisch generierten Commit-Liste.
Die Release Notes werden beim Anlegen eines GitHub Releases als Text
verwendet. Quelle ist der Abschnitt `## [Unreleased]` in `CHANGELOG.md`
(Luigi-Entscheidung 2026-12-27, #70): Jeder PR trägt dort ein, beim Release
wird der Abschnitt datiert hierher übernommen — keine zweite Historie
pflegen, nichts aus Commits rekonstruieren.

## Highlights

- Was ist die wichtigste Änderung in zwei bis fünf Sätzen?
- Welchen Nutzen hat sie für Host-Betreiber oder Mitwirkende?

## Breaking Changes

- Geänderte Pfade, Optionen, IDs oder Verhaltensweisen.
- Jeweils mit kurzer Migrationsanweisung.

## Added

- Neue Module, Werkzeuge, Verträge, Installer-Funktionen oder Prüfungen.

## Changed

- Umbauten, Zusammenführungen, verschobene Dateien und neue Defaults.

## Fixed

- Behobene Fehler, Drift oder widersprüchliche Prüfregeln.

## Verification

- Welche Parser-, Eval-, Build- und Laufzeitnachweise wurden geführt?
- Welche Prüfungen liefen nicht oder nur als Auswertung?

## Upgrade Notes

- Konkrete Schritte für bestehende Host-Repositories.
- Beispiel: `nix flake update mediNix-core` nach einem Core-Commit.

## Arbeitsweise

- Kurz festhalten, welche Arbeitsregeln diesen Release geprägt haben:
  Evidenz vor Hypothese, Plan und ausdrückliches Go, kleine verifizierbare
  Schritte, Host-Werte außerhalb des Cores, generierte Dokumentation im selben
  Commit, keine Deployments ohne Freigabe.
