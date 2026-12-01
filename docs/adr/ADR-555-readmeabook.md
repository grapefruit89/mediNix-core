---
id: "ADR-555"
title: "ADR 5550 readmeabook audiobook requests"
domain: 55
status: active
complexity: 4
last_reviewed: 2026-12-01
tags:
  - readmeabook
  - requests
  - audiobook
links:
  adr: ""
  repo-harvest: ""
---
# ADR-555: ReadMeABook — Hörbuch-Anfragen (55-core, Dienst 555)

## Status: active
## Date: 2026-12-01
## Source: `github.com/kikootwo/ReadMeABook` Tag `v1.3.0` (`b2bce110a9…`), AGPL-3.0
## Related: ADR-552 (Audiobookshelf, Paar), ADR-554 (Seerr, gleiche Rolle für TV/Film), ADR-517 (Auth-Abgrenzung), ADR-571 (SQLite-Standard — hier bewusst **nicht**)

## Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **555** (55-core, _5 Anfrage Hörbuch)
- Port: **5550** | UID: **5550** | GID: **5000**

## Context
Dekade 55 ist der Kern und paarweise geordnet: zu jeder Wiedergabe gehört ein
Anfrage-Portal. Audiobookshelf (552) spielt Hörbücher ab; ReadMeABook ist das
Portal, über das ein Nutzer Hörbücher anfragt.

ReadMeABook ist **nicht** in nixpkgs. Es ist Next.js 16 (App Router, Turbopack,
`output: 'standalone'`) mit **Prisma 6.19.3 gegen PostgreSQL** — kein SQLite.
Damit ist es der **einzige** Dienst im Repo, der eine externe SQL-Datenbank
voraussetzt (ADR-571 beschreibt SQLite als Standard; hier ist Postgres
Upstream-Vorgabe, keine Repo-Entscheidung).

**Bau-Hürden und ihre Lösungen** (vollständig im Derivation-Header
`packages/readmeabook/default.nix`):
- Prisma-Engines: kein Netzzugriff im Sandbox → `prisma-engines_6` (exakt
  6.19.3) aus nixpkgs, `PRISMA_SCHEMA_ENGINE_BINARY`/`PRISMA_QUERY_ENGINE_LIBRARY`.
- Google-Fonts: `next/font/google` lädt Geist zur Build-Zeit → **verworfen**:
  `NEXT_FONT_GOOGLE_MOCKED_RESPONSES` (greift unter Turbopack nicht; unter
  `--webpack` bricht die Typprüfung der Route-Handler). **Genommen:**
  `next/font/local` + `geist-font` aus nixpkgs, ein 40-zeiliger Patch
  (`packages/readmeabook/layout-local-font.patch`), CSS-Variablen unverändert.

## Decision
- Native systemd-Unit `readmeabook`, UPG `5550`/`5550`, Gruppe `media` nur
  supplementär.
- `enable` verlangt **zwei** explizite Host-Eingaben: `package` (Flake-Paket)
  und `databaseUrlFile` (EnvironmentFile mit `DATABASE_URL`). Fehlt eines,
  bricht eine Assertion den Build.
- Migration als eigener Oneshot `readmeabook-migrate.service`
  (`prisma migrate deploy`) mit `before`/`requires` gegenüber dem Hauptdienst —
  nicht als `ExecStartPre`, damit ein Migrationsfehler den Start verhindert und
  als eigene Unit im journal steht.
- PostgreSQL wird **nicht** aktiviert; `After=postgresql.service` dokumentiert
  die Reihenfolge, die Datenbank bleibt Host-Sache.
- `/app/cache` und `/app/config` sind im App-Code absolut verdrahtet; sie werden
  per `BindPaths` auf `${stateDir}/cache` bzw. `${stateDir}/config` gebunden,
  statt `/app` beschreibbar zu machen.
- `accessGroup = "public"` mit `allowUnauthenticated = true` — eigenes Login
  (ADR-517), wie Seerr (554).

## Consequences
- ✅ Paar 2 des Kernmodells ist vollständig (552 Wiedergabe, 555 Anfrage).
- ⚠️ Das Paket ist ~855 MB (vollständige `node_modules` für die Prisma-CLI);
  Build braucht ~4 GB RAM. Es wird **nicht** in der Stack-Ratsche aktiviert,
  weil es ohne Host-Paket/`DATABASE_URL` nicht aktivierbar ist.
- ⚠️ Postgres-Backup, Retention und Restore sind Host-Verantwortung; das Modul
  sichert nur den StateDir (Cache/Config), nicht die Datenbank.
- ⚠️ `musicDir` heißt historisch so, meint hier aber das Hörbuch-Verzeichnis.
