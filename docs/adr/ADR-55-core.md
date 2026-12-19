---
id: "ADR-55"
title: "Core: Media-Engines (Jellyfin, Audiobookshelf, Navidrome)"
domain: 55
status: active
complexity: 3
last_reviewed: 2026-12-11
links:
  adr: ADR-0000, ADR-50, ADR-52
supersedes: [ADR-551, ADR-552, ADR-553]
---

# ADR-55: Core: Media-Engines (Jellyfin, Audiobookshelf, Navidrome)

> **Dekaden-ADR.** Diese Datei buendelt alle Entscheidungen der Dekade 55
> (`5-medinix-core/55-core/`). Die frueheren Einzel-ADRs sind als Abschnitte
> erhalten; ihre IDs bleiben ueber explizite Anker (`#adr-<nummer>`) auffindbar.
> Inhaltlich unveraendert — nur eine Gliederungsebene tiefer eingeordnet.

## Inhalt

- [ADR-551 — Jellyfin: Media-Playback und Transcoding](#adr-551)
- [ADR-552 — Audiobookshelf: Hörbücher](#adr-552)
- [ADR-553 — Navidrome: Musik-Streaming](#adr-553)

---

<a id="adr-551"></a>
## ADR-551 — Jellyfin: Media-Playback und Transcoding

- **Status:** active
- **Service:** 551 · port **5510** · UID **5510** · GID **5000**
- **Module:** `55-core/551-jellyfin.nix`
- **Related:** ADR-5110 (Caddy templates), ADR-5120 (Pocket ID is host-wide), ADR-5050 (hardening profiles)

### Context

Jellyfin is the primary video player. First-run state lives in `jellyfin.db`, not in a config file. The process must bind loopback only; 511 publishes `https://jellyfin.{domain}` and `http://jellyfin.local`.

### Decision

1. Native systemd unit, not the nixpkgs `services.jellyfin` module. UID 5510, group `media` (5000), extra groups `video` + `render`.
2. Bind `127.0.0.1:5510` (`JELLYFIN_NetworkConfiguration__LocalNetworkAddresses`). Never `0.0.0.0`.
3. **Ingress & OIDC:** `accessGroup = "stream"`, `landing = true`, SVG on the vhost. Stream means no Caddy compression and **no forward-auth** (Pocket ID does not wrap the vhost with oauth2-proxy, preventing double-login and broken mobile apps). Instead, native OIDC integration is provided inside Jellyfin via the modern `k0lin/jellyfin-plugin-sso` plugin (`medinix.jellyfin.sso.enable = true`), which authenticates against Pocket-ID via standard OpenID Discovery and RBAC claims.
4. Admin bootstrap password via `LoadCredentialEncrypted` (`medinix.jellyfin.adminPasswordFile` or `medinix.secrets.jellyfinAdminPasswordFile`). Must exist before first start; Jellyfin records setup in the DB.
5. Transcode scratch: `TemporaryFileSystem=/transcode:size=4G`. VA-API via `profiles.dotnet-gpu` (`PrivateDevices=false`, `MemoryDenyWriteExecute=false`).
6. Cache/data separation: `--datadir /var/lib/jellyfin`, `--cachedir {storage.metadataDir}/jellyfin`.

### Storage & Backup Architecture: State ≠ Cache

Jellyfin is split strictly into three functional tiers to maintain small, fast backups while preventing disk-thrashing:

```text
Jellyfin Storage Tiers
│
├── 1. CONFIG / STATE (Backup: /var/lib/jellyfin)
│   ├── config/             (System & network configurations)
│   ├── data/jellyfin.db*   (Critical: users, play states, watched history, bookmarks)
│   └── plugins/            (Installed plugins & configurations)
│
├── 2. CACHE / REGENERABLE (Non-Backup: {storage.metadataDir}/jellyfin on Tier B)
│   ├── metadata/           (Provider artwork, People headshots, library XMLs/JSONs)
│   ├── cache/              (HTTP cache, web client assets via --cachedir)
│   └── /transcode          (Temporary transcode chunks on RAM tmpfs)
│
└── 3. MEDIA (MergerFS: /data)
    ├── /data/movies        (Unified view across SSD hot and HDD cold backends)
    └── /data/series
```

#### Critical Gotcha: `--cachedir` is NOT complete metadata separation
- `--cachedir` only relocates Jellyfin's internal HTTP cache and temporary client buffers.
- The heavy artwork collection (especially actor headshots under `metadata/People/` and series banners) defaults to `<datadir>/metadata/`.
- **Precaution:** Blindly moving or bind-mounting all of `/var/lib/jellyfin/data` is forbidden: `jellyfin.db` lives inside `data/` and is essential state. If `jellyfin.db` is moved to a non-backed-up cache tier, database loss on disaster recovery is catastrophic.
- **Implementation Strategy:**
  1. Do not introduce premature, fragile bind-mounts before inspecting the exact version's directory layout on hardware.
  2. Use Jellyfin's native `system.xml` configuration (`<MetadataPath>{storage.metadataDir}/jellyfin/metadata</MetadataPath>`) or an isolated mount for `metadata/` alone.
  3. Validate on target deployment via:
     ```bash
     du -sh /var/lib/jellyfin/*
     du -sh {storage.metadataDir}/jellyfin/*
     ```
     ensuring `/var/lib/jellyfin` remains compact (< 500 MB) with `jellyfin.db` intact.

### Host-Voraussetzung: Intel-GPU (GuC/HuC & Power-Management)

Für Hardware-beschleunigtes QuickSync-Transcoding auf Intel-CPUs der 9. Generation (Coffee Lake / UHD Graphics 630) sollte der Host die GuC- und HuC-Firmware via Kernel-Parameter `boot.kernelParams = [ "i915.enable_guc=3" ]` laden. Dies entlastet die Host-CPU bei Video-Decoding/Encoding und schaltet erweiterte GPU-Energiesparmodi frei. Display-spezifische Energiesparparameter wie Panel Self Refresh (PSR) oder Framebuffer Compression (FBC) dürfen auf dem Headless-Server nicht manuell erzwungen werden, da sie ohne aktives Display zu Instabilitäten führen können. Die Zuordnung des `video`- und `render`-Gruppenzugriffs erfolgt über das `profiles.dotnet-gpu`-Hardeningprofil. (Quelle: `50-foundation/hardening-profiles.nix`, Chat 1 Block 10 D-10-02, Intel i915 Kernel-Doku).

### Not decided here

- Intro-skipper and other plugins stay out of 551 until they have their own id.
- `SystemCallErrorNumber=EPERM` lives in `50-foundation/hardening-profiles.nix` (dotnet-gpu), not copied into 551.

### Consequences

- Jellyfin appears on the 518 family page only because the module sets `landing` + `iconSvg`.
- Opening `:5510` on the host firewall fails 591 (loopback-only).
- Changing Jellyfin to `public` would put Pocket ID in front and break most apps. Do not.
- Backup scope for Restic covers `/var/lib/jellyfin`, safeguarding user accounts and history without backing up gigabytes of redownloadable images.

---

<a id="adr-552"></a>
## ADR-552 — Audiobookshelf: Hörbücher

### Status: active
### Date: 2026-08-11
### Source: Claude gold_final.json (550-playback/audiobookshelf, 11 chunks)

### Context
Audiobookshelf had conflicting ports: Port 2001 in `apps/audiobookshelf.nix` vs 8000
in `media/audiobookshelf.nix`. User flagged port-chaos as a recurring pain.

### Decision
- Audiobookshelf port = **5520** (decimal framework: 55-core × 10 + service offset)
- Single source of truth in `55-core/552-audiobookshelf.nix`
- No duplicate module definitions (apps/ vs media/ conflict resolved)

### Consequences
- ✅ Port chaos eliminated (isomorphism ADR-5043)
- ✅ One module per service
- ✅ Fits 55-core layer

### Gold-Standard (from CLAUDE.md + chat)
> "Audiobookshelf hat Port 2001 in apps/ aber Port 8000 in media/ — welcher ist
> richtig? Ich hasse Port-Chaos." → Decimal framework fixes this (ADR-5043).

> **seccomp-Fehler, der wortlos tötet:** `SystemCallFilter` killt per SIGSYS ohne
> Log. Fix: `SystemCallErrorNumber = "EPERM"` → Kernel gibt EPERM zurück statt zu
> töten. **Diese Zeile gehört in jede seccomp-Härtung** (ADR-5050).

### Operational Notes (migrated from CLAUDE.md, ports corrected 5520)
- **HTTP-Code 200 erwartbar:** ABS liefert SPA direkt aus, ohne Login-Redirect.
  Bei *arr wäre 200 verdächtig, bei ABS ist es korrekt.
- **RW-Pfade:** metadata + media (ABS schreibt Cover/Metadata) müssen rw sein,
  StateDir ebenfalls. `PORT=5520` via Environment (Docker-Port 8080 → 5520).

---

<a id="adr-553"></a>
## ADR-553 — Navidrome: Musik-Streaming

### Status: active
### Date: 2026-08-11
### Source: Claude gold_final.json + Grok raw "Nix-Grok Review" + ADR-0000
### Related: ADR-5510 (Jellyfin), ADR-5520 (Audiobookshelf)

### Decimalrahmen (ADR-0000 §4)
- Dienstnummer: **553** (55-core, _3 Mitte)
- Port: **5530** | UID: **5530** | GID: **5000**

### Context
Navidrome streams music. Needs `extraGroups` (mkAfter `["media"]`) for library
access — CLACDE.md gold-standard for *arr-like services.

### Decision
- Navidrome native NixOS service, UID 5530, GID 5000
- `extraGroups = mkAfter ["media"]` (not before, to avoid override conflicts)
- OIDC via Caddy forward_auth (ADR-5110/5120)
- SQLite WAL (ADR-5700): `cache_size=-20000`, `temp_store=MEMORY`

### Consequences
- ✅ Isolated UID 5530, GID 5000 (music library)
- ✅ extraGroups mkAfter prevents media group loss
- ✅ WAL tuning for metadata performance

### Gold-Standard (from CLAUDE.md)
> "Navidrome extraGroups mkAfter[\"media\"]" — ordering matters, mkAfter wins.

> **Stiller Fehler:** Ohne media-Gruppe läuft Navidrome, findet aber **keine
> Musik** — keine Fehlermeldung, nur leere Bibliothek. Bewiesen per Gegentest
> (`chmod o-rx` auf Musikverzeichnis bricht Zugriff, mit Gruppe nicht).
> → Ein Dienst, der läuft, beweist nicht, dass deine Änderung ihn zum Laufen
> gebracht hat. Nimm die Bedingung weg und prüfe, ob es bricht.

### Operational Notes (migrated from CLAUDE.md, ports corrected 5530)
- **OIDC:** via EnvironmentFile `ND_OIDC_CLIENT_ID_FILE` (ADR-5000: keine inline secrets).
- **Music read-only:** BindReadOnlyPaths für mediaRoot/music reicht (Navidrome schreibt
  nur Metadata in StateDir).
