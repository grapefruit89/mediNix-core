# Contributing

Dieses Repository ist ein host-agnostischer NixOS-Core. Änderungen sollen klein,
belegt und reversibel sein.

## Einstieg

- [`README.md`](README.md) — Überblick und Schnellstart
- [`AGENTS.md`](AGENTS.md) — verbindliche Arbeitsregeln
- [`docs/ONBOARDING.md`](docs/ONBOARDING.md) §0 — Lesereihenfolge mit Zeitbudget (5 Min / 30 Min / 2 Std), erster sicherer PR, Komplexitätsbudget (#46)
- [`docs/agents/ISSUE-PROTOCOL.md`](docs/agents/ISSUE-PROTOCOL.md) — Issue-Typen und Labels
- [`docs/meta/NIX-DATEI-REZEPT.md`](docs/meta/NIX-DATEI-REZEPT.md) — Aufbau und Sektionierung von Nix-Dateien

## Ablauf

1. Issue nach `docs/agents/ISSUE-PROTOCOL.md` anlegen oder zuordnen (Scratch, TODO,
   Pattern, Learning). Größere Änderungen vorher als TODO mit Abnahmekriterium schneiden.
2. Änderung in einem kleinen PR mit genau einem Thema umsetzen. Keine Secrets,
   Host-Domains oder echten Host-Pfade im Core.
3. Vor dem Merge die Gates laufen lassen: `order-lint`, `flake-check` (mindestens die
   betroffenen Checks), bei Sektionierung `sektionen --check --links` und `nixfmt --check`.
4. `CHANGELOG.md` unter `## [Unreleased]` eintragen (#70).
5. Risiko und Rücknahme im PR nennen. Bei Norm- oder Architekturentscheidungen auf
   ADR/Issue verweisen. Neue Norm/Module nur mit Falsifikator (roter Test bei
   Bruch) und Einstiegs-Doku — Komplexitätsbudget, ONBOARDING §0.

## Sicherheit

Sicherheitslücken nicht öffentlich melden — siehe [`SECURITY.md`](SECURITY.md).
