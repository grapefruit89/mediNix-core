---
id: 53-ingestion
title: Acquisition Domain (*arr Suite)
description: Manages media acquisition services using the *arr stack.
aliases: [Acquisition, arr-suite]
tags: [architecture, medinix, acquisition, arr]
anchors: [ingestion-pipeline, producer, twelve-factor-app, least-privilege, poka-yoke]
---

# 53-ingestion: Media Acquisition

> **ARCHITEKTUR-GESETZ (DENDRITISCHE STRUKTUR):** Dieses Repository folgt strikt dem dendritischen Prinzip **„Ein Programm = eine eigene Datei“** (`NNN-<programm>.nix`). Das Zusammenlegen mehrerer eigenständiger Dienste in Sammeldateien ist **verboten**. Dokumentierte Ausnahmen: das untrennbare Arr-Kern-Trio (Sonarr/Radarr/Prowlarr) in `53-ingestion/531-core-arrs.nix` und das Extended-Arr-Paar (Readarr/Lidarr) in `53-ingestion/534-extended-arrs.nix` (beide nur dünne Factories-Wrapper).

The **Acquisition Domain** (Domain 53) is the "brain" of media procurement in mediNix-core. It is responsible for searching for, monitoring, and delegating the download of new media (series, movies, music, books) to the appropriate download clients (SABnzbd lives in `539-sabnzbd.nix` in this decade; `54-processing` is reserved and currently empty).

This folder encapsulates the entire **\*arr suite** (Sonarr, Radarr, etc.) in strictly isolated Systemd services.

## ⚓ Semantic Anchors

- **`Ingestion Pipeline` / `Producer`:** Content discovery, RSS monitoring, download order creation.
- **`Twelve-Factor App`:** Strict declarative configuration injection via environment variables.
- **`Principle of Least Privilege`:** Isomorphic UPG isolation per daemon.
- **`Poka-Yoke` / `Design by Contract`:** Kernel-epoll event reactor in `arr-provision` without serial sleep polling.

## 🎯 Core Responsibilities

1. **Monitoring:** Watching configured lists (e.g., Trakt, IMDB) or manual requests for new releases.
2. **Indexing:** Searching for matching releases on Usenet indexers or torrent trackers. This is managed centrally by Prowlarr.
3. **Download Delegation:** Sending the found `.nzb` or `.torrent` files to the appropriate download client (e.g., SABnzbd).
4. **Post-Processing (Organization):** Once the download client finishes, the *arr services take over renaming, moving, and organizing the files into the final media library (Tier C Storage).

## 🧩 Services in the Dezimalrahmen

Each service is strictly configured according to the mediNix Dezimalrahmen convention and runs under its own isomorphic UID/Port combination:

| ID  | Service | UID / Port | Responsibility |
| :--- | :--- | :--- | :--- |
| **532** | [Sonarr](531-core-arrs.nix) <br> [ADR-53](../../docs/adr/ADR-53-ingestion.md) | `5320` | Management and automation of **series** (TV Shows). |
| **533** | [Radarr](531-core-arrs.nix) <br> [ADR-53](../../docs/adr/ADR-53-ingestion.md) | `5330` | Management and automation of **movies**. |
| **534** | [Readarr](534-extended-arrs.nix) | `5340` | Management and automation of **books** and audiobooks. |
| **535** | [Lidarr](534-extended-arrs.nix) | `5350` | Management and automation of **music**. |
| **536** | [Prowlarr](531-core-arrs.nix) | `5360` | **Central Indexer Manager**. It proxies search engines (indexers) to the other *arr services. |
| **537** | [Recyclarr](537-recyclarr.nix) | — | TRaSH-Guides-Sync für Qualitätsprofile und Custom Formats. |
| **538** | [Provisioning](538-provisioning.nix) | — | API-Provisionierung für Download-Clients, Indexer, Kategorien und Profile. |

## 🛡️ Security Architecture & Hardening

The services in this domain process external data (APIs, feeds) and interact with download clients. Therefore, they are heavily secured:

- **Factory-based Hardening:** All services are built using the central `service-factory.nix` and utilize the `dotnet` profile.
- **Network Isolation:** Services use `networkPolicy.internet` plus `SocketBind*` restrictions (bind to their assigned address/port only); there is **no** `RestrictNetworkInterfaces = [ "lo" ]`. Prowlarr deliberately needs WAN access for indexers and has no VPN killswitch. Stricter egress confinement is host-side (`525/526`).
- **Filesystem Protection:** `ProtectSystem = "strict"` and `PrivateTmp = true`. The services only have read/write access to their own `stateDir` (e.g., `/var/lib/sonarr-5320`) and the designated `mediaRoot`.
- **Shared GID 5000 (`media`):** Since the *arr services (Domain 53), the download clients (Domain 54), and the media servers (Domain 55) all need access to the same files, they share the `media` group (GID 5000). The `UMask = "002"` ensures that newly created files can be read and written by the entire group.

## ⚙️ Declarative Configuration (`arr-factory.nix`)

Instead of configuring the *arr services on startup via fragile `curl` scripts, mediNix-core utilizes native `.NET` configuration injection via environment variables.
The `lib/arr-factory.nix` file injects settings like ports, authentication methods (OIDC/Forms), and UI themes directly into the Systemd service upon startup. Service updates (`update.mechanism = "BuiltIn"`) are managed by NixOS, which is why the apps' internal updaters are disabled in the settings.
