---
id: "ADR-556"
title: "ADR 5560 droppedneedle music requests"
domain: 55
status: active
complexity: 4
last_reviewed: 2026-12-01
tags:
  - droppedneedle
  - requests
  - music
links:
  adr: ""
  repo-harvest: ""
---
# ADR-556: DroppedNeedle — Musik-Anfragen (55-core, Dienst 556)

## Status: active
## Date: 2026-12-01
## Source: `github.com/DroppedNeedle/DroppedNeedle` Tag `v3.2.0` (`9be625dd37aa…`), AGPL-3.0-or-later
## Related: ADR-553 (Navidrome, Paar), ADR-554 (Seerr, gleiche Rolle für TV/Film), ADR-517 (Auth-Abgrenzung)

## Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **556** (55-core, _6 Anfrage Musik)
- Port: **5560** | UID: **5560** | GID: **5000**

## Context
Dekade 55 ist der Kern des Systems und paarweise geordnet: zu jeder Wiedergabe
gehört ein Anfrage-Portal. Navidrome (553) spielt Musik ab; DroppedNeedle ist
das Portal, über das ein Nutzer Musik *anfragt* und die Bibliothek verwaltet.

DroppedNeedle ist **nicht** in nixpkgs. Es ist ein Rust/Axum-Server mit SQLite
(`rusqlite`, bundled Feature) und einem SvelteKit-Frontend; FFmpeg wird als
Kindprozess für Transkodierung/Analyse aufgerufen. Bau: `packages/droppedneedle`.

**Toolchain-Zwang:** `server/Cargo.toml` setzt `rust-version = "1.100"` und
`rust-toolchain.toml` `channel = "1.100.0"`; der gepinnte nixpkgs-Rev liefert
`rustc 1.99.1`. Darum `rust-overlay` als Flake-Input, Toolchain **nur für dieses
Paket**. Die verworfene Alternative (Herabsetzen von `rust-version`) steht als
Kommentar im Derivation-Header.

## Decision
- Native systemd-Unit `droppedneedle`, UID/GID nach UPG (`5560`/`5560`), Gruppe
  `media` nur supplementär.
- Zwingend `enable` **und** ein explizit hereingereichtes `package`: es gibt
  keinen nixpkgs-Default. Fehlt es, bricht eine Assertion den Build.
- Backend bindet strikt an `127.0.0.1:5560` (`BIND_HOST`), StateDir ist
  `/var/lib/droppedneedle` (SQLite + Cache), Bibliothek read-only eingehaengt.
- `accessGroup = "public"` mit `allowUnauthenticated = true` — wie Seerr (554):
  eigenes Login, bewusst außerhalb von `forward_auth` (ADR-517).

## Consequences
- ✅ Paar 3 des Kernmodells ist vollständig (553 Wiedergabe, 556 Anfrage).
- ✅ Kein Docker, kein PostgreSQL, kein `--impure`; SQLite bleibt im StateDir.
- ⚠️ `droppedneedle` baut ~5 min (14 Crates, `tract-onnx`, Opus via cmake) und
  ist ~217 MB groß; es wird **nicht** in der Stack-Ratsche aktiviert, weil es
  ohne Host-Paket nicht aktivierbar ist.
- ⚠️ Bibliotheks-Schreibpfade (Import/Organisation) bleiben Host-Entscheidung;
  das Modul gibt heute nur Lesezugriff auf die Musikbibliothek.
