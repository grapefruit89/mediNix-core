---
id: "ADR-56"
title: "Dekade 56: Player (historisch Exposition)"
domain: 56
status: active
complexity: 3
last_reviewed: 2026-12-27
links:
  adr: ADR-0000, ADR-51, ADR-52
supersedes: [ADR-564, ADR-565, ADR-566]
---

# ADR-56: Dekade 56 — Player (historisch Exposition)

> **Dekaden-ADR.** Die Dekade 56 heißt seit 2026-12-27 `56-player` und ist
> **LAN-only**: hier liegt die komplette Player-Maschine (Wayland-Labwc-Kiosk
> mit Fladder, Moonfin, Moonlight und YouTube/VacuumTube, Modus-Umschalter).
> Die frühere Rolle `exposition` ist Geschichte; die Anfrage-Apps
> `554-seerr`, `555-readmeabook`, `556-droppedneedle` leben unverändert in
> `55-core`.
> Die früheren Einzel-ADRs 564–566 sind als historische Abschnitte erhalten;
> ihre IDs bleiben über explizite Anker (`#adr-<nummer>`) auffindbar.

## Inhalt

- [ADR-56-Player — LAN-only TV-Kiosk in 56-player](#adr-56-player)
- [ADR-564 — Seerr: Anfrage-Portal für Filme und Serien](#adr-564)
- [ADR-565 — ReadMeABook: Hörbuch-Anfragen (Next.js + Prisma)](#adr-565)
- [ADR-566 — DroppedNeedle: Musik-Anfragen und Bibliothek](#adr-566)

---

<a id="adr-56-player"></a>
## ADR-56-Player — LAN-only TV-Kiosk in 56-player

### Status: active
### Date: 2026-12-27
### Related: ADR-51 (Ingress/WAN), ADR-50 (Foundation)

### Context
`557-player` und `558-moonlight` lagen in `55-core` und enthielten alte
Jellyfin-Desktop-/Cage-Logik; Player-Apps sind aber Konsumenten und dürfen nie
im WAN stehen. Die WAN-Invariante (#121/#125) verlangt: nur `55-core` mit
explizitem Manifest-`wanAllowed` plus Edge-/IdP-Ausnahmen `511`/`512` dürfen
WAN sein, alle anderen Dekaden sind LAN-only fail-closed.

### Decision
- Dekade 56 wird zu `56-player` (Rolle `player`): gemeinsame Kiosk-Basis
  `560-player-kiosk` (Labwc, Modus-Umschalter, Gamepad-Tastatur-Mapping) plus
  App-Module `561-moonlight`, `562-youtube`, `563-fladder`, `564-moonfin`.
- Die Player-Maschine (Apps, Wrapper, Kiosk-Unit, Fladder-TV-Prefs) liegt im
  Core; der Host setzt nur flache Werte (`modes`, `initialMode`, `environment`,
  `remoteDevice`, `toggleKeyCodes`, `moonlight.*`).
- Kein WAN-Eintrag für `56-player`; `519` erzwingt das zusammen mit #125
  (Homepage-Link, WAN-Allowlist, `is_group_restricted`/`admins`).

### Consequences
- ✅ Player-Logik im Core, Host-Repo dünn.
- ✅ Player-Apps sind strukturell LAN-only; WAN-Mutationen brechen den Build.
- ✅ `55-core` bleibt der Kern (Wiedergabe + Anfrage, 551–556).

---

<a id="adr-564"></a>
## ADR-564 — Seerr: Anfrage-Portal für Filme und Serien

**Nummern-Hinweis:** Modul und Port 5640 sind unveraendert, das Modul liegt seit 2026-12-27 in `5-medinix-core/55-core/554-seerr.nix` (historisch 564/`56-exposition`).

### Status: active
### Date: 2026-08-11
### Source: Claude gold_final.json (530-acquisition/seerr, 3 chunks) + Grok raw + ADR-0000
### Related: ADR-5320 (Sonarr), ADR-5510 (Jellyfin)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **564** (55-core, _1 Exposition / Request-Management Domain)
- Port: **5640** | UID: **5640** | GID: **5000**

### Context
Seerr handles user requests for media, integrates with Sonarr/Radarr and
notifies Jellyfin. Domain `55-core` is the canonical slot for requests and API gateways.
Seit dem Umbau 2026-12-01 liegt Seerr als `554` im Kern (`55-core`, Paar zu Jellyfin 551);
der Ordner `56-player` ist die LAN-only-Player-Dekade und traegt keinen Anfrage-Dienst mehr.
Die Optionspfade (`medinix.seerr.*`) bleiben unveraendert — sie sind Vertrag mit der Host-Config.

### Decision
- Seerr native NixOS service, UID 5640, GID 5000
- OIDC via Caddy forward_auth (ADR-5110/5120)
- API keys to Sonarr/Radarr via systemd-credentials (ADR-5000)
- Hardening baseline (ADR-5050)

### Consequences
- ✅ Isolated UID 5640, GID 5000 (shared media)
- ✅ Request flow: Seerr → Sonarr/Radarr → Jellyfin
- ✅ No plaintext API keys

### Gold-Standard (from chat)
> "Seerr = request portal, talks to *arr + Jellyfin via API"
> → Integrates the media pipeline (ADR-5320/5510).

---

<a id="adr-565"></a>
## ADR-565 — ReadMeABook: Hörbuch-Anfragen (Next.js + Prisma)

**Nummern-Hinweis:** Modul und Port 5550 sind unveraendert, das Modul liegt seit 2026-12-27 in `5-medinix-core/55-core/555-readmeabook.nix` (historisch 565/`56-exposition`).

### Status: active
### Date: 2026-12-01
### Source: `github.com/kikootwo/ReadMeABook` Tag `v1.3.0` (`b2bce110a9…`), AGPL-3.0
### Related: ADR-552 (Audiobookshelf, Paar), ADR-564 (Seerr, gleiche Rolle für TV/Film), ADR-517 (Auth-Abgrenzung), ADR-571 (SQLite-Standard — hier bewusst **nicht**)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **565** (55-core, _5 Anfrage Hörbuch)
- Port: **5650** | UID: **5650** | GID: **5000**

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
- Native systemd-Unit `readmeabook`, UPG `5650`/`5650`, Gruppe `media` nur
  supplementär.
- `enable` verlangt **zwei** explizite Host-Eingaben: `package` (Flake-Paket)
  und `databaseUrlCredential` (sealed systemd-Credential mit `DATABASE_URL`).
  Optional kommt `configEncryptionKeyCredential` für `CONFIG_ENCRYPTION_KEY`
  hinzu. Fehlt eines der Pflichtfelder, bricht eine Assertion den Build.
- Migration als eigener Oneshot `readmeabook-migrate.service`
  (`prisma migrate deploy`) mit `before`/`requires` gegenüber dem Hauptdienst —
  nicht als `ExecStartPre`, damit ein Migrationsfehler den Start verhindert und
  als eigene Unit im journal steht.
- PostgreSQL wird **nicht** aktiviert; `After=postgresql.service` dokumentiert
  die Reihenfolge, die Datenbank bleibt Host-Sache.
- `/app/cache` und `/app/config` sind im App-Code absolut verdrahtet; sie werden
  per `BindPaths` auf `${stateDir}/cache` bzw. `${stateDir}/config` gebunden,
  statt `/app` beschreibbar zu machen.
- **Auth:** `accessGroup = "stream"` mit **nativem OIDC gegen Pocket ID** (kein
  Caddy-`forward_auth`, kein `allowUnauthenticated`). Upstream belegt:
  `documentation/backend/services/auth.md` („OIDC Authentication … Status:
  Implemented“, Keys `oidc.enabled`/`oidc.issuer_url`/`oidc.client_id`/
  `oidc.client_secret`, Callback `{PUBLIC_URL}/api/auth/oidc/callback`).
  Das Modul setzt `PUBLIC_URL` (`https://readmeabook.<domain>` bzw.
  `http://readmeabook.lan`) und verlangt `setupCompleted = true` vor
  WAN-Exposure. Seerr (554) ist die einzige akzeptierte Ausnahme ohne OIDC.

### Consequences
- ✅ Paar 2 des Kernmodells ist vollständig (552 Wiedergabe, 565 Anfrage).
- ⚠️ Das Paket ist ~855 MB (vollständige `node_modules` für die Prisma-CLI);
  Build braucht ~4 GB RAM. Es wird **nicht** in der Stack-Ratsche aktiviert,
  weil es ohne Host-Paket/`DATABASE_URL` nicht aktivierbar ist.
- ⚠️ Postgres-Backup, Retention und Restore sind Host-Verantwortung; das Modul
  sichert nur den StateDir (Cache/Config), nicht die Datenbank.
- ⚠️ `musicDir` heißt historisch so, meint hier aber das Hörbuch-Verzeichnis.

---

<a id="adr-566"></a>
## ADR-566 — DroppedNeedle: Musik-Anfragen und Bibliothek

**Nummern-Hinweis:** Modul und Port 5560 sind unveraendert, das Modul liegt seit 2026-12-27 in `5-medinix-core/55-core/556-droppedneedle.nix` (historisch 566/`56-exposition`).

### Status: active
### Date: 2026-12-01
### Source: `github.com/DroppedNeedle/DroppedNeedle` Tag `v3.2.0` (`9be625dd37aa…`), AGPL-3.0-or-later
### Related: ADR-553 (Navidrome, Paar), ADR-564 (Seerr, gleiche Rolle für TV/Film), ADR-517 (Auth-Abgrenzung)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **566** (55-core, _6 Anfrage Musik)
- Port: **5660** | UID: **5660** | GID: **5000**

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
- Native systemd-Unit `droppedneedle`, UID/GID nach UPG (`5660`/`5660`), Gruppe
  `media` nur supplementär.
- Zwingend `enable` **und** ein explizit hereingereichtes `package`: es gibt
  keinen nixpkgs-Default. Fehlt es, bricht eine Assertion den Build.
- Backend bindet strikt an `127.0.0.1:5660` (`BIND_HOST`), StateDir ist
  `/var/lib/droppedneedle` (SQLite + Cache), Bibliothek read-only eingehaengt.
- **Auth:** `accessGroup = "stream"` mit **nativem OIDC gegen Pocket ID** (kein
  Caddy-`forward_auth`, kein `allowUnauthenticated`). Upstream belegt:
  `docs/accounts-and-sign-in.md` („Any OpenID Connect provider works …
  Pocket ID“; Settings > Sign-in and access > Single sign-on; Callback
  `/api/v3/auth/oidc/callback`). Das Modul setzt `TRUSTED_PROXY_IPS` für den
  Caddy-Loopback-Proxy, `ALLOW_PASSWORD_LOGIN=false` (Break-glass
  `allowPasswordLogin = true`) und verlangt `setupCompleted = true` vor
  WAN-Exposure. Seerr (554) ist die einzige akzeptierte Ausnahme ohne OIDC.

### Consequences
- ✅ Paar 3 des Kernmodells ist vollständig (553 Wiedergabe, 566 Anfrage).
- ✅ Kein Docker, kein PostgreSQL, kein `--impure`; SQLite bleibt im StateDir.
- ⚠️ `droppedneedle` baut ~5 min (14 Crates, `tract-onnx`, Opus via cmake) und
  ist ~217 MB groß; es wird **nicht** in der Stack-Ratsche aktiviert, weil es
  ohne Host-Paket nicht aktivierbar ist.
- ⚠️ Bibliotheks-Schreibpfade (Import/Organisation) bleiben Host-Entscheidung;
  das Modul gibt heute nur Lesezugriff auf die Musikbibliothek.
