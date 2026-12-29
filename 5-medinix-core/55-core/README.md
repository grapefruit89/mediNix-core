---
id: 55-core
title: Core Domain (Playback & Requests)
description: Der Kern des Systems — drei Wiedergaben und drei Anfragen, paarweise.
aliases: [Core, Playback, Requests, Jellyfin, Navidrome, Audiobookshelf, Seerr, ReadMeABook, DroppedNeedle]
tags: [architecture, medinix, core, playback, requests, jellyfin, navidrome, audiobookshelf, seerr, readmeabook, droppedneedle]
anchors: [core-domain, consumer, stateless-service, separation-of-concerns, least-privilege]
---

# 55-core: Core Domain (Playback & Requests)

The **Core Domain** (Domain 55) is the *purpose* of mediNix-core. Everything else —
ingress, security, acquisition, processing, maintenance, observability, guardrails —
exists to feed, protect, host and maintain this domain. The core stays deliberately
compact: three playback services and the three request portals that feed them, as
three pairs over the three media kinds.

## ⚓ Semantic Anchors

- **`Core Domain`:** The reason the rest of the system exists; other domains are suppliers.
- **`Consumer` / `Read-Heavy Service`:** Playback liest vor allem; Jellyfin darf Medien auf ausdruecklichen Wunsch ueber die Oberflaeche loeschen (Festlegung 2026-12-21).
- **`Stateless Service` / `Ephemeral Cache`:** Transcoding and image caches are disposable.
- **`Separation of Concerns`:** Client rendering is decoupled from acquisition and ingestion.

## 🧩 The 3×2 model (three pairs: playback + request)

> **Ordnung:** Die Playback-Module liegen hier (`55-core/551-553`), die drei
> Request-Module ebenso (`55-core/554-556`) — je Programm eine Datei
> (`554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`).
> `56-player/` ist die LAN-only-Player-Dekade (`560-player-kiosk` plus App-Module `561`–`564`);
> Nummern, Ports und `medinix.*`-Optionen der Anfrage-Module sind unverändert.

| Pair | Playback | Request | Medium |
| :--- | :--- | :--- | :--- |
| 1 | **551** [Jellyfin](551-jellyfin.nix) · [ADR-55](../../docs/adr/ADR-55-core.md) · `5510` | **554** [Seerr](554-seerr.nix) · [ADR-56](../../docs/adr/ADR-56-exposition.md) · `5540` | TV / Film |
| 2 | **552** [Audiobookshelf](552-audiobookshelf.nix) · [ADR-55](../../docs/adr/ADR-55-core.md) · `5520` | **555** [ReadMeABook](555-readmeabook.nix) · [ADR-56](../../docs/adr/ADR-56-exposition.md) · `5550` | Hörbuch |
| 3 | **553** [Navidrome](553-navidrome.nix) · [ADR-55](../../docs/adr/ADR-55-core.md) · `5530` | **556** [DroppedNeedle](556-droppedneedle.nix) · [ADR-56](../../docs/adr/ADR-56-exposition.md) · `5560` | Musik |

- **Playback** = Jellyfin/Audiobookshelf `stream` (native OIDC via Pocket ID / app login); Navidrome is `public` behind Caddy `forward_auth` + ExtAuth header (Pocket ID).
- **Request** = the only way *into* the core: a user wish becomes an acquisition job in Domain 53. **ReadMeABook (555) and DroppedNeedle (556) have native OIDC and run as `stream` against Pocket ID**; only Seerr (554) remains the accepted `public` + `allowUnauthenticated` exception with its own login (no OIDC).
  - ReadMeABook: Admin > Settings > Auth (OIDC) — issuer `https://pocket-id.<domain>` (canonical 512 `APP_URL`; no http `.lan` issuer, #225 K-03/K-04), client ID/secret, callback `${PUBLIC_URL}/api/auth/oidc/callback`, scopes `openid profile email groups`. 555 sets `PUBLIC_URL`; `CONFIG_ENCRYPTION_KEY` belongs in `databaseUrlFile`.
  - DroppedNeedle: Settings > Sign-in and access > Single sign-on — issuer `https://pocket-id.<domain>`, client ID/secret, callback `https://droppedneedle.<domain>/api/v3/auth/oidc/callback`, scopes `openid email profile groups`; `ALLOW_PASSWORD_LOGIN=false` by default (`allowPasswordLogin = true` is break-glass).
- **555/556 sind nicht in nixpkgs** und werden aus dem Upstream gebaut
  (`packages/readmeabook`, `packages/droppedneedle`). Beide Module verlangen das
  Flake-Paket **explizit** (`package`-Option) — es gibt keinen nixpkgs-Default.
  ReadMeABook braucht zusätzlich eine `databaseUrlFile` mit `DATABASE_URL`
  (PostgreSQL bleibt Host-Sache).

## 🎯 Core Responsibilities

1. **Media Streaming:** Serving video, audio and books to clients.
2. **Hardware Transcoding:** GPU acceleration (VA-API/QuickSync) for unsupported client formats.
3. **Library Presentation:** Polished Web UIs and API endpoints for dedicated apps.
4. **Request Lifecycle:** Turning a user's discovery into a tracked request against the acquisition stack.
5. **Data Safety:** Jellyfin bekommt `mediaRoot` schreibbar (Gruppe `media`, `2775`), damit Admin Medien loeschen kann; Schreibzugriffe bleiben auf diese Gruppe und die Unit-Sandbox begrenzt. Die *arr-Stack-Pfade und `media`-Rechte bleiben die Grenze gegen Fremdzugriffe.

## 🛡️ Key Architecture Decisions

- **Decimal Alignment (ADR-0000):** `num` is the identity; `Port = UID = num × 10`.
- **Seerr moved 561 → 554, options unchanged:** `medinix.seerr.*` stays as-is — it is a
  contract with the host config. Only the module number, folder and registry entry changed.
- **Request modules live in `55-core`:** they live next to the playback engines as
  `55-core/554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`.
  `56-player` is the LAN-only player decade (`560-player-kiosk` plus app modules `561`–`564`).
- **WAN invariant:** only `55-core` services with explicit manifest approval
  (`wanAllowed = true` and a WAN `accessGroup`) plus the central edge/IdP
  exceptions `511` Caddy and `512` Pocket ID may be WAN-exposed; every other
  decade (including `56-player`) is LAN-only fail-closed (`519`).
- **555 / 556 are not in nixpkgs:** they are built from source under `packages/`
  (ReadMeABook: Next.js + Prisma, **PostgreSQL**; DroppedNeedle: Rust/Axum + **SQLite**, SvelteKit, FFmpeg).
  PostgreSQL itself is a host decision — the module only requires a `databaseUrlFile` with `DATABASE_URL`.
  Both modules take the flake package explicitly (`package`); there is no nixpkgs default.
- **Transcode RAM Disk:** Jellyfin writes transcode chunks to tmpfs, sparing SSD write endurance.
- **Media Write Access (Entscheidung 2026-12-21):** Jellyfin bindet `storage.mediaRoot` in `ReadWritePaths` (kein `BindReadOnlyPaths`), damit der Admin Medien ueber die Jellyfin-Oberflaeche loeschen kann; die Rechte kommen weiterhin aus der Gruppe `media` und den `2775`-Verzeichnissen.
- **Declarative Jellyfin Libraries:** `medinix.jellyfin.libraries` derives `Filme`/`Serien`/`Bücher`/`Musik` from active Radarr/Sonarr/Readarr/Lidarr `rootFolder` values and keeps `Hörbücher` as a separate library on `mediaRoot/audiobooks`; explicit entries override defaults per field or add new libraries (e.g. `Anime`). `538` exports the effective list as JSON (`JELLYFIN_LIBRARIES_FILE`); `jellyfin_setup.py` reconciles it via `GET /Library/VirtualFolders` → pure diff → selective `POST` → `GET` verification. It never deletes/prunes libraries or paths, fails closed on `collectionType` drift and path collisions, and Readarr/Lidarr root folders are provisioned over their v1 APIs.

## 📚 Guides & Specifications

- [551-Jellyfin Tuning & Spindown Guide](551-jellyfin-tuning-and-spindown.md): 3-tier storage, FUSE/inotify bypass, Intel QSV transcode, 04:00 maintenance window.
