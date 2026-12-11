---
id: "ADR-56"
title: "Exposition: Anfrage-Apps (Seerr, ReadMeABook, DroppedNeedle)"
domain: 56
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-517, ADR-521
supersedes: [ADR-554, ADR-555, ADR-556]
---

# ADR-56: Exposition: Anfrage-Apps (Seerr, ReadMeABook, DroppedNeedle)

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 56
> (`5-medinix-core/56-exposition/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-554 — Seerr: Anfrage-Portal für Filme und Serien](#adr-554)
- [ADR-555 — ReadMeABook: Hörbuch-Anfragen (Next.js + Prisma)](#adr-555)
- [ADR-556 — DroppedNeedle: Musik-Anfragen und Bibliothek](#adr-556)

---

<a id="adr-554"></a>
## ADR-554 — Seerr: Anfrage-Portal für Filme und Serien

**Nummern-Hinweis:** Modul und Port 5540 sind unveraendert, das Modul liegt seit 2026-12-11 in `5-medinix-core/56-exposition/554-seerr.nix` (vorher 55-core).

### Status: active
### Date: 2026-08-11
### Source: Claude gold_final.json (530-acquisition/seerr, 3 chunks) + Grok raw + ADR-0000
### Related: ADR-5320 (Sonarr), ADR-5510 (Jellyfin)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **554** (55-core, _1 Exposition / Request-Management Domain)
- Port: **5540** | UID: **5540** | GID: **5000**

### Context
Seerr handles user requests for media, integrates with Sonarr/Radarr and
notifies Jellyfin. Domain `55-core` is the canonical slot for requests and API gateways.
Seit dem Umbau 2026-12-01 liegt Seerr als `554` im Kern (`55-core`, Paar zu Jellyfin 551);
der Ordner `56-exposition` bleibt als leere Reserve bestehen und traegt keinen Dienst mehr.
Die Optionspfade (`medinix.seerr.*`) bleiben unveraendert — sie sind Vertrag mit der Host-Config.

### Decision
- Seerr native NixOS service, UID 5540, GID 5000
- OIDC via Caddy forward_auth (ADR-5110/5120)
- API keys to Sonarr/Radarr via systemd-credentials (ADR-5000)
- Hardening baseline (ADR-5050)

### Consequences
- ✅ Isolated UID 5540, GID 5000 (shared media)
- ✅ Request flow: Seerr → Sonarr/Radarr → Jellyfin
- ✅ No plaintext API keys

### Gold-Standard (from chat)
> "Seerr = request portal, talks to *arr + Jellyfin via API"
> → Integrates the media pipeline (ADR-5320/5510).

---

<a id="adr-555"></a>
## ADR-555 — ReadMeABook: Hörbuch-Anfragen (Next.js + Prisma)

**Nummern-Hinweis:** Modul und Port 5550 sind unveraendert, das Modul liegt seit 2026-12-11 in `5-medinix-core/56-exposition/555-readmeabook.nix` (vorher 55-core).

### Status: active
### Date: 2026-12-01
### Source: `github.com/kikootwo/ReadMeABook` Tag `v1.3.0` (`b2bce110a9…`), AGPL-3.0
### Related: ADR-552 (Audiobookshelf, Paar), ADR-554 (Seerr, gleiche Rolle für TV/Film), ADR-517 (Auth-Abgrenzung), ADR-571 (SQLite-Standard — hier bewusst **nicht**)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **555** (55-core, _5 Anfrage Hörbuch)
- Port: **5550** | UID: **5550** | GID: **5000**

### Context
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

### Decision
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

### Consequences
- ✅ Paar 2 des Kernmodells ist vollständig (552 Wiedergabe, 555 Anfrage).
- ⚠️ Das Paket ist ~855 MB (vollständige `node_modules` für die Prisma-CLI);
  Build braucht ~4 GB RAM. Es wird **nicht** in der Stack-Ratsche aktiviert,
  weil es ohne Host-Paket/`DATABASE_URL` nicht aktivierbar ist.
- ⚠️ Postgres-Backup, Retention und Restore sind Host-Verantwortung; das Modul
  sichert nur den StateDir (Cache/Config), nicht die Datenbank.
- ⚠️ `musicDir` heißt historisch so, meint hier aber das Hörbuch-Verzeichnis.

---

<a id="adr-556"></a>
## ADR-556 — DroppedNeedle: Musik-Anfragen und Bibliothek

**Nummern-Hinweis:** Modul und Port 5560 sind unveraendert, das Modul liegt seit 2026-12-11 in `5-medinix-core/56-exposition/556-droppedneedle.nix` (vorher 55-core).

### Status: active
### Date: 2026-12-01
### Source: `github.com/DroppedNeedle/DroppedNeedle` Tag `v3.2.0` (`9be625dd37aa…`), AGPL-3.0-or-later
### Related: ADR-553 (Navidrome, Paar), ADR-554 (Seerr, gleiche Rolle für TV/Film), ADR-517 (Auth-Abgrenzung)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **556** (55-core, _6 Anfrage Musik)
- Port: **5560** | UID: **5560** | GID: **5000**

### Context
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

### Decision
- Native systemd-Unit `droppedneedle`, UID/GID nach UPG (`5560`/`5560`), Gruppe
  `media` nur supplementär.
- Zwingend `enable` **und** ein explizit hereingereichtes `package`: es gibt
  keinen nixpkgs-Default. Fehlt es, bricht eine Assertion den Build.
- Backend bindet strikt an `127.0.0.1:5560` (`BIND_HOST`), StateDir ist
  `/var/lib/droppedneedle` (SQLite + Cache), Bibliothek read-only eingehaengt.
- `accessGroup = "public"` mit `allowUnauthenticated = true` — wie Seerr (554):
  eigenes Login, bewusst außerhalb von `forward_auth` (ADR-517).

### Consequences
- ✅ Paar 3 des Kernmodells ist vollständig (553 Wiedergabe, 556 Anfrage).
- ✅ Kein Docker, kein PostgreSQL, kein `--impure`; SQLite bleibt im StateDir.
- ⚠️ `droppedneedle` baut ~5 min (14 Crates, `tract-onnx`, Opus via cmake) und
  ist ~217 MB groß; es wird **nicht** in der Stack-Ratsche aktiviert, weil es
  ohne Host-Paket nicht aktivierbar ist.
- ⚠️ Bibliotheks-Schreibpfade (Import/Organisation) bleiben Host-Entscheidung;
  das Modul gibt heute nur Lesezugriff auf die Musikbibliothek.
