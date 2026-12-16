# _MAP.md — Karte des Bestands

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

**Zahlen:** 56 Dateien · 0 Identitaeten · Dekaden 0, 1, 2, 3, 4, 5, 7, 8, 9

Quellen und Changelogs: [_QUELLEN.md](_QUELLEN.md)

## Inhalt

- [50-core](#50-core) — 9 Datei(en)
- [51-ingress](#51-ingress) — 10 Datei(en)
- [52-security](#52-security) — 6 Datei(en)
- [53-acquisition](#53-acquisition) — 5 Datei(en)
- [54-processing](#54-processing) — 1 Datei(en)
- [55-core](#55-core) — 7 Datei(en)
- [56-exposition](#56-exposition) — leer
- [57-maintenance](#57-maintenance) — 6 Datei(en)
- [58-observability](#58-observability) — 10 Datei(en)
- [59-guardrails](#59-guardrails) — 2 Datei(en)

## 50-core

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 500 | — | Dezimalrahmen + Registry + Manifest-Schema (eine Datei) | active | — | 2026-12-16 | intern | — | — |
| 500 | — | Host Hygiene & Systemd Journald Baseline | active | — | 2026-12-16 | intern | — | — |
| 501 | — | Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000) | active | — | 2026-12-16 | intern | — | — |
| 502 | — | Host Settings, Domain Baseline & Chameleon Host Integration (50-core) | active | — | 2026-12-16 | intern | — | — |
| 503 | — | Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei) | active | — | 2026-12-16 | intern | — | — |
| 504 | — | Rollen-Preset: medinix.role (none\|minimal\|server\|player) | active | — | 2026-12-16 | intern | — | — |
| 506 | — | Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start | active | — | 2026-12-16 | intern | — | — |
| 508 | — | Cluster-Vertrag: gemeinsame Host-Werte fuer Server- und Player-Host | active | — | 2026-12-16 | intern | — | — |
| 509 | — | Headless WLAN-SSH-USB-Installer | active | — | 2026-12-16 | intern | — | — |

## 51-ingress

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 511 | — | Caddy Chameleon Ingress — Manifest-driven Reverse Proxy (Dual-Mode & Split-Horizon) | active | — | 2026-12-16 | [caddyserver/caddy](https://github.com/caddyserver/caddy) | caddy | framework, ingress-access, service-factory |
| 512 | — | Pocket ID — self-hosted OIDC IdP (native systemd) | active | — | 2026-12-16 | [pocket-id/pocket-id](https://github.com/pocket-id/pocket-id) | pocket-id | ingress-access, framework, service-factory |
| 513 | — | Anchor DDNS — wan + lan A, wildcard/apex CNAME to wan (organ of 511) | active | — | 2026-12-16 | intern | ddns | service-factory, ingress-access |
| 513 | — | Speedport Smart 4 — Router-Adapter für 513-ddns | active | — | 2026-12-16 | intern | router-adapter-speedport | ddns |
| 514 | — | Flake-managed ACME (Lego) with Cloudflare DNS-01 | active | — | 2026-12-16 | intern | acme | — |
| 515 | — | Blocky — Split-DNS für LAN (ersetzt mDNS/Avahi) | active | — | 2026-12-16 | [0xERR0R/blocky](https://github.com/0xERR0R/blocky) | blocky | framework, service-factory |
| 516 | — | CrowdSec — Edge-IPS (Engine + Firewall-Bouncer) | active | — | 2026-12-16 | [crowdsecurity/crowdsec](https://github.com/crowdsecurity/crowdsec) | crowdsec | framework, ingress-access, service-factory, caddy |
| 517 | — | oauth2-proxy — forward-auth bridge to the IdP (ADR-51) | active | — | 2026-12-16 | [oauth2-proxy/oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) | oauth2-proxy | framework |
| 518 | — | Family icon page — HTML organ of 511 | active | — | 2026-12-16 | intern | landingpage | caddy, ingress-access |
| 519 | — | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) | active | — | 2026-12-16 | intern | ingress-guardrails | caddy |

## 52-security

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 520 | — | Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2 | active | — | 2026-12-16 | intern | — | — |
| 521 | — | Sealed-only systemd-creds contract | active | — | 2026-12-16 | intern | creds | — |
| 525 | — | WireGuard Interface, Policy Routing & Killswitch (52-security) | active | — | 2026-12-16 | intern | vpn | — |
| 526 | — | Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad | draft | — | 2026-12-16 | intern | zonen | — |
| 527 | — | SSH-Aussperrschutz: Assertions für Port, Key und Policy | active | — | 2026-12-16 | intern | ssh-guard | — |
| 528 | — | GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern | active | — | 2026-12-16 | intern | geoip | — |

## 53-acquisition

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 531 | — | Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536) | active | — | 2026-12-16 | intern | core-arrs | arr-factory |
| 534 | — | Readarr — Book Management (53-acquisition, Service 534) | active | — | 2026-12-16 | [Readarr/Readarr](https://github.com/Readarr/Readarr) | readarr | arr-factory |
| 535 | — | Lidarr — Music Download Manager (53-acquisition, Service 535) | active | — | 2026-12-16 | [Lidarr/Lidarr](https://github.com/Lidarr/Lidarr) | lidarr | arr-factory |
| 537 | — | Recyclarr - TRaSH-Guides Sync (Declarative) | active | — | 2026-12-16 | [recyclarr/recyclarr](https://github.com/recyclarr/recyclarr) | recyclarr | framework |
| 538 | — | Arr API provisioning oneshot | active | — | 2026-12-16 | intern | provisioning | — |

## 54-processing

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 541 | — | SABnzbd — Usenet Downloader (Optimized with RestrictNetworkInterfaces) | active | — | 2026-12-15 | [sabnzbd/sabnzbd](https://github.com/sabnzbd/sabnzbd) | sabnzbd | — |

## 55-core

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 551 | — | Jellyfin — Media Playback | active | — | 2026-12-16 | [jellyfin/jellyfin](https://github.com/jellyfin/jellyfin) | jellyfin | — |
| 552 | — | Audiobookshelf | active | — | 2026-12-16 | [advplyr/audiobookshelf](https://github.com/advplyr/audiobookshelf) | audiobookshelf | — |
| 553 | — | Navidrome — Music Server | active | — | 2026-12-16 | [navidrome/navidrome](https://github.com/navidrome/navidrome) | navidrome | — |
| 554 | — | Seerr — Request Management (55-core, Service 554) | active | — | 2026-12-16 | [seerr-team/seerr](https://github.com/seerr-team/seerr) | seerr | — |
| 555 | — | ReadMeABook — Audiobook Requests (Next.js + Prisma) | active | — | 2026-12-16 | [kikootwo/ReadMeABook](https://github.com/kikootwo/ReadMeABook) | readmeabook | — |
| 556 | — | DroppedNeedle — Music Requests & Library | active | — | 2026-12-16 | [DroppedNeedle/DroppedNeedle](https://github.com/DroppedNeedle/DroppedNeedle) | droppedneedle | — |
| 557 | — | Jellyfin TV-Kiosk-Player (Wayland cage + jellyfin-desktop) | active | — | 2026-12-16 | intern | player | — |

## 56-exposition

_leer_

## 57-maintenance

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 570 | — | Storage Tiering, Spindown, Power-Logging & Piggyback-Mover (57-maintenance) | active | — | 2026-12-16 | intern | — | — |
| 571 | — | SQLite WAL High-Performance Tuning + periodic Checkpoints | active | — | 2026-12-16 | intern | sqlite-wal | — |
| 575 | — | Update Notifier — checks mediNix-core flake for new version, notifies via ntfy | active | — | 2026-12-16 | intern | update-notifier | — |
| 576 | — | Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop) | active | — | 2026-12-16 | intern | backup | — |
| 577 | — | System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance) | active | — | 2026-12-16 | intern | hygiene | — |
| 578 | — | Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo) | active | — | 2026-12-16 | intern | admin-triggers | — |

## 58-observability

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 580 | — | VictoriaLogs & VictoriaMetrics — Zentrales Log- & Metrik-Backend (Slot 580) | active | — | 2026-12-16 | [VictoriaMetrics/VictoriaMetrics](https://github.com/VictoriaMetrics/VictoriaMetrics) | — | — |
| 581 | — | ntfy — internal notification backend | active | — | 2026-12-16 | [binwiederhier/ntfy](https://github.com/binwiederhier/ntfy) | ntfy | — |
| 582 | — | Gatus — Health Dashboard (Manifest-Konsument, Service 582) | active | — | 2026-12-16 | [TwiN/gatus](https://github.com/TwiN/gatus) | gatus | — |
| 583 | — | Runtime-Guard - hourly check of the running machine (nftables/0.0.0.0/VPN) | active | — | 2026-12-16 | intern | runtime-guard | — |
| 584 | — | Post-Boot Watchdog — once 180s after boot: restart failed services | active | — | 2026-12-16 | intern | post-boot-watchdog | — |
| 585 | — | Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument) | active | — | 2026-12-16 | intern | exporters | — |
| 586 | — | VPN-Laufzeit-Selftest & Killswitch-Validierung | active | — | 2026-12-16 | intern | vpn-selftest | — |
| 587 | — | SMART Physical Drive Health & Failure Alerts (smartd) | active | — | 2026-12-16 | intern | disk-health | — |
| 588 | — | Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle | active | — | 2026-12-16 | intern | audit-policy | — |
| 589 | — | Overlook — Homelab-Dashboard (read-only Aggregator) | active | — | 2026-12-16 | [bnlqn/overlook](https://github.com/bnlqn/overlook) | overlook | — |

## 59-guardrails

| Nr | Identitaet | Titel | Status | Sektionen | Geaendert (mtime) | Upstream | provides | requires |
|---:|---|---|---|---|---|---|---|---|
| 591 | — | Fail-closed assertions across domains | active | — | 2026-12-15 | intern | — | — |
| 592 | — | Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot | active | — | 2026-12-15 | intern | — | — |

## Pakete (callPackage)

Abgeleitet aus `callPackage`-Treffern in `flake.nix` und `5-medinix-core/`.

| Paket | Referenziert von |
|---|---|
| `packages/arr-provision` | `5-medinix-core/53-acquisition/538-provisioning.nix`, `flake.nix` |
| `packages/droppedneedle` | `flake.nix` |
| `packages/geoip-allow` | `5-medinix-core/52-security/528-geoip.nix` |
| `packages/learn-remote` | — |
| `packages/medinix-cli` | `5-medinix-core/default.nix`, `flake.nix` |
| `packages/medinix-hostctl` | — |
| `packages/overlook` | `5-medinix-core/58-observability/589-overlook.nix`, `flake.nix` |
| `packages/readmeabook` | `flake.nix` |
