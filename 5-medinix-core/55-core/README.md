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
- **`Consumer` / `Read-Heavy Service`:** Playback serves data strictly read-only.
- **`Stateless Service` / `Ephemeral Cache`:** Transcoding and image caches are disposable.
- **`Separation of Concerns`:** Client rendering is decoupled from acquisition and ingestion.

## 🧩 The 3×2 model (three pairs: playback + request)

> **Ordnung:** Die Playback-Module liegen hier (`55-core/551-553`). Die drei
> Request-Module liegen in `56-exposition/` — je Programm eine Datei
> (`554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`); Nummern, Ports
> und `medinix.*`-Optionen sind unverändert.

| Pair | Playback | Request | Medium |
| :--- | :--- | :--- | :--- |
| 1 | **551** [Jellyfin](551-jellyfin.nix) · [ADR-551](../../docs/adr/ADR-551-jellyfin-media-playback.md) · `5510` | **554** [Seerr](../56-exposition/554-seerr.nix) · [ADR-554](../../docs/adr/ADR-554-seerr.md) · `5540` | TV / Film |
| 2 | **552** [Audiobookshelf](552-audiobookshelf.nix) · [ADR-552](../../docs/adr/ADR-552-audiobookshelf.md) · `5520` | **555** [ReadMeABook](../56-exposition/555-readmeabook.nix) · [ADR-555](../../docs/adr/ADR-555-readmeabook.md) · `5550` | Hörbuch |
| 3 | **553** [Navidrome](553-navidrome.nix) · [ADR-553](../../docs/adr/ADR-553-navidrome.md) · `5530` | **556** [DroppedNeedle](../56-exposition/556-droppedneedle.nix) · [ADR-556](../../docs/adr/ADR-556-droppedneedle.md) · `5560` | Musik |

- **Playback** = Registry-Rolle `stream`: WAN-visible without `forward_auth`; the app authenticates itself.
- **Request** = the only way *into* the core: a user wish becomes an acquisition job in Domain 53.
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
5. **Data Safety:** Strict "Read-Only" policy for the library (`BindReadOnlyPaths`); the core never deletes media.

## 🛡️ Key Architecture Decisions

- **Decimal Alignment (ADR-0000):** `num` is the identity; `Port = UID = num × 10`.
- **Seerr moved 561 → 554, options unchanged:** `medinix.seerr.*` stays as-is — it is a
  contract with the host config. Only the module number, folder and registry entry changed.
- **Request modules live in `56-exposition`:** since 2026-12-11 they are bundled in
  `56-exposition/554-seerr.nix`, `555-readmeabook.nix`, `556-droppedneedle.nix`;
  `55-core` keeps the playback engines only.
- **555 / 556 are not in nixpkgs:** they are built from source under `packages/`
  (ReadMeABook: Next.js + Prisma, **PostgreSQL**; DroppedNeedle: Rust/Axum + **SQLite**, SvelteKit, FFmpeg).
  PostgreSQL itself is a host decision — the module only requires a `databaseUrlFile` with `DATABASE_URL`.
  Both modules take the flake package explicitly (`package`); there is no nixpkgs default.
- **Transcode RAM Disk:** Jellyfin writes transcode chunks to tmpfs, sparing SSD write endurance.
- **Strict Read-Only Mounts:** `BindReadOnlyPaths` blocks deletion at the kernel/systemd level.

## 📚 Guides & Specifications

- [551-Jellyfin Tuning & Spindown Guide](551-jellyfin-tuning-and-spindown.md): 3-tier storage, FUSE/inotify bypass, Intel QSV transcode, 04:00 maintenance window.
