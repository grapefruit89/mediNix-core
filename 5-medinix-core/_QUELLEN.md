# _QUELLEN.md — Upstream-Quellen des Bestands

<!-- generiert aus den Koepfen · tools/gesetz/karte.py · nicht von Hand bearbeiten -->

[_MAP.md](_MAP.md) · [_MANIFEST.tsv](../_MANIFEST.tsv)

## Inhalt

- [Externe Upstreams (19)](#externe-upstreams)
- [Interne Module (45)](#interne-module)

## Externe Upstreams

| ID | Datei | Versionsquelle | Upstream | Changelog | Paket |
|---|---|---|---|---|---|
| caddy | [511-caddy.nix](51-access/511-caddy.nix) | nixpkgs | [caddyserver/caddy](https://github.com/caddyserver/caddy) | [releases](https://github.com/caddyserver/caddy/releases) | caddy |
| pocket-id | [512-pocket-id.nix](51-access/512-pocket-id.nix) | nixpkgs | [pocket-id/pocket-id](https://github.com/pocket-id/pocket-id) | [releases](https://github.com/pocket-id/pocket-id/releases) | pocket-id |
| blocky | [515-blocky.nix](51-access/515-blocky.nix) | nixpkgs | [0xERR0R/blocky](https://github.com/0xERR0R/blocky) | [releases](https://github.com/0xERR0R/blocky/releases) | blocky |
| crowdsec | [516-crowdsec.nix](51-access/516-crowdsec.nix) | nixpkgs | [crowdsecurity/crowdsec](https://github.com/crowdsecurity/crowdsec) | [releases](https://github.com/crowdsecurity/crowdsec/releases) | crowdsec |
| oauth2-proxy | [517-oauth2-proxy.nix](51-access/517-oauth2-proxy.nix) | nixpkgs | [oauth2-proxy/oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) | [releases](https://github.com/oauth2-proxy/oauth2-proxy/releases) | oauth2-proxy |
| recyclarr | [537-recyclarr.nix](53-ingestion/537-recyclarr.nix) | nixpkgs | [recyclarr/recyclarr](https://github.com/recyclarr/recyclarr) | [releases](https://github.com/recyclarr/recyclarr/releases) | recyclarr |
| sabnzbd | [539-sabnzbd.nix](53-ingestion/539-sabnzbd.nix) | nixpkgs | [sabnzbd/sabnzbd](https://github.com/sabnzbd/sabnzbd) | [releases](https://github.com/sabnzbd/sabnzbd/releases) | sabnzbd |
| jellyfin | [551-jellyfin.nix](55-core/551-jellyfin.nix) | nixpkgs | [jellyfin/jellyfin](https://github.com/jellyfin/jellyfin) | [releases](https://github.com/jellyfin/jellyfin/releases) | jellyfin |
| audiobookshelf | [552-audiobookshelf.nix](55-core/552-audiobookshelf.nix) | nixpkgs | [advplyr/audiobookshelf](https://github.com/advplyr/audiobookshelf) | [releases](https://github.com/advplyr/audiobookshelf/releases) | audiobookshelf |
| navidrome | [553-navidrome.nix](55-core/553-navidrome.nix) | nixpkgs | [navidrome/navidrome](https://github.com/navidrome/navidrome) | [releases](https://github.com/navidrome/navidrome/releases) | navidrome |
| seerr | [554-seerr.nix](55-core/554-seerr.nix) | nixpkgs | [seerr-team/seerr](https://github.com/seerr-team/seerr) | [releases](https://github.com/seerr-team/seerr/releases) | — |
| readmeabook | [555-readmeabook.nix](55-core/555-readmeabook.nix) | github-release | [kikootwo/ReadMeABook](https://github.com/kikootwo/ReadMeABook) | [releases](https://github.com/kikootwo/ReadMeABook/releases) | — |
| droppedneedle | [556-droppedneedle.nix](55-core/556-droppedneedle.nix) | github-release | [DroppedNeedle/DroppedNeedle](https://github.com/DroppedNeedle/DroppedNeedle) | [releases](https://github.com/DroppedNeedle/DroppedNeedle/releases) | — |
| moonlight | [561-moonlight.nix](56-player/561-moonlight.nix) | nixpkgs | [moonlight-stream/moonlight-qt](https://github.com/moonlight-stream/moonlight-qt) | [releases](https://github.com/moonlight-stream/moonlight-qt/releases) | moonlight-qt |
| fladder | [563-fladder.nix](56-player/563-fladder.nix) | nixpkgs | [DonutWare/Fladder](https://github.com/DonutWare/Fladder) | [releases](https://github.com/DonutWare/Fladder/releases) | fladder |
| victoria | [580-victoria.nix](58-observability/580-victoria.nix) | nixpkgs | [VictoriaMetrics/VictoriaMetrics](https://github.com/VictoriaMetrics/VictoriaMetrics) | [releases](https://github.com/VictoriaMetrics/VictoriaMetrics/releases) | — |
| ntfy | [581-ntfy.nix](58-observability/581-ntfy.nix) | nixpkgs | [binwiederhier/ntfy](https://github.com/binwiederhier/ntfy) | [releases](https://github.com/binwiederhier/ntfy/releases) | ntfy-sh |
| gatus | [582-gatus.nix](58-observability/582-gatus.nix) | nixpkgs | [TwiN/gatus](https://github.com/TwiN/gatus) | [releases](https://github.com/TwiN/gatus/releases) | gatus |
| overlook | [589-overlook.nix](58-observability/589-overlook.nix) | github-release | [bnlqn/overlook](https://github.com/bnlqn/overlook) | [releases](https://github.com/bnlqn/overlook/releases) | — |

## Interne Module

| ID | Datei | Titel |
|---|---|---|
| host-baseline | [500-host-baseline.nix](50-foundation/500-host-baseline.nix) | Host Hygiene, Network & Systemd Journald Baseline |
| decimal-engine | [501-decimal-engine.nix](50-foundation/501-decimal-engine.nix) | Decimal Framework All-in-One Engine, Validation & UPG Injection (ADR-0000) |
| host | [502-host.nix](50-foundation/502-host.nix) | Host Settings, Domain Baseline & Chameleon Host Integration |
| policies | [503-policies.nix](50-foundation/503-policies.nix) | Systemd-Policies: Haertung, Speicher/OOM, On-Demand-HTTP (eine Datei) |
| roles | [504-roles.nix](50-foundation/504-roles.nix) | Rollen-Preset: medinix.role (none\|minimal\|server\|player\|observer) |
| network-recovery | [505-network-recovery.nix](50-foundation/505-network-recovery.nix) | Generic WLAN recovery: powersave, wpa_supplicant runtime, reset, S3 resume |
| smoke-tests | [506-smoke-tests.nix](50-foundation/506-smoke-tests.nix) | Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start |
| observability-baseline | [507-observability-baseline.nix](50-foundation/507-observability-baseline.nix) | Generic observability baseline: journal upload and node exporter |
| cluster-contract | [508-cluster-contract.nix](50-foundation/508-cluster-contract.nix) | Cluster-Vertrag: gemeinsame Host-Werte fuer Server-, Player- und Observer-Host |
| installer | [509-installer.nix](50-foundation/509-installer.nix) | Headless WLAN-SSH-USB-Installer |
| cloudflare-dns | [513-cloudflare-dns.nix](51-access/513-cloudflare-dns.nix) | Anchor DDNS — wan A + explicit WAN-only CNAMEs (organ of 511) |
| acme | [514-acme.nix](51-access/514-acme.nix) | Flake-managed ACME (Lego) with Cloudflare DNS-01 |
| landingpage | [518-landingpage.nix](51-access/518-landingpage.nix) | Family icon page — HTML organ of 511 |
| ingress-guardrails | [519-ingress-guardrails.nix](51-access/519-ingress-guardrails.nix) | Ingress guardrails — keep the edge on the mediNix path (advisory, with an escape hatch) |
| core-security | [520-core-security.nix](52-security/520-core-security.nix) | Host baseline: media GID, break-glass user, recommended sysctl, optional LUKS+TPM2 |
| creds | [521-creds.nix](52-security/521-creds.nix) | Sealed-only systemd-creds contract |
| deploy-lockdown | [522-deploy-lockdown.nix](52-security/522-deploy-lockdown.nix) | Signierte Einbahnstrassen-Deploy- und Lockdown-Schicht |
| vpn | [525-vpn.nix](52-security/525-vpn.nix) | WireGuard Interface, Policy Routing & Killswitch (52-security) |
| zonen | [526-zonen.nix](52-security/526-zonen.nix) | Interface-gebundene Zonen-Firewall: Default-Deny im INPUT-Pfad |
| ssh-guard | [527-ssh-guard.nix](52-security/527-ssh-guard.nix) | SSH-Aussperrschutz: Assertions für Port, Key und Policy |
| geoip | [528-geoip.nix](52-security/528-geoip.nix) | GeoIP-Allowlist: nur Privatpersonen aus erlaubten Laendern |
| core-arrs | [531-core-arrs.nix](53-ingestion/531-core-arrs.nix) | Kern-Arr-Trio: Sonarr (532), Radarr (533), Prowlarr (536) |
| extended-arrs | [534-extended-arrs.nix](53-ingestion/534-extended-arrs.nix) | Extended Arr Pair: Readarr (534), Lidarr (535) |
| provisioning | [538-provisioning.nix](53-ingestion/538-provisioning.nix) | Arr API provisioning oneshot |
| player-kiosk | [560-player-kiosk.nix](56-player/560-player-kiosk.nix) | TV-Kiosk-Player (Wayland Labwc, LAN-only) |
| youtube | [562-youtube.nix](56-player/562-youtube.nix) | YouTube — VacuumTube im Wayland-Kiosk |
| moonfin | [564-moonfin.nix](56-player/564-moonfin.nix) | Moonfin — Jellyfin-Client im Wayland-Kiosk |
| storage | [570-storage.nix](57-maintenance/570-storage.nix) | Storage Tiering, Spindown, Power-Logging & Piggyback-Mover (57-maintenance) |
| sqlite-wal | [571-sqlite-wal.nix](57-maintenance/571-sqlite-wal.nix) | SQLite WAL Tuning + batch TRUNCATE/optimize |
| doctor | [574-doctor.nix](57-maintenance/574-doctor.nix) | Doctor-Pilot: medinix-ops Soll/Ist-Check (lesend, JSON) |
| update-notifier | [575-update-notifier.nix](57-maintenance/575-update-notifier.nix) | Update Notifier — checks mediNix-core flake for new version, notifies via ntfy |
| backup | [576-backup.nix](57-maintenance/576-backup.nix) | Backup of class-A2 state (Restic & optional SSH-pull, DB-safe stop) |
| hygiene | [577-hygiene.nix](57-maintenance/577-hygiene.nix) | System Hygiene — State Directory Drift Detection & Orphan Cleanup (57-maintenance) |
| admin-triggers | [578-admin-triggers.nix](57-maintenance/578-admin-triggers.nix) | Admin Trigger Units — CLI-only rebuild / GC (no panel, no NOPASSWD sudo) |
| jellyfin-delete-sync | [579-jellyfin-delete-sync.nix](57-maintenance/579-jellyfin-delete-sync.nix) | Jellyfin Delete Sync — ItemDeleted raeumt Radarr/Sonarr/Seerr auf |
| runtime-guard | [583-runtime-guard.nix](58-observability/583-runtime-guard.nix) | Runtime-Guard - hourly check of the running machine (nftables/0.0.0.0/VPN) |
| post-boot-watchdog | [584-post-boot-watchdog.nix](58-observability/584-post-boot-watchdog.nix) | Post-Boot Watchdog — once 180s after boot: restart failed services |
| exporters | [585-exporters.nix](58-observability/585-exporters.nix) | Exporters — Manifest-driven Prometheus Exporters (Observability-Konsument) |
| vpn-selftest | [586-vpn-selftest.nix](58-observability/586-vpn-selftest.nix) | VPN-Laufzeit-Selftest & Killswitch-Validierung |
| disk-health | [587-disk-health.nix](58-observability/587-disk-health.nix) | SMART Physical Drive Health & Failure Alerts (smartd) |
| audit-policy | [588-audit-policy.nix](58-observability/588-audit-policy.nix) | Linux-Audit (auditd) — Kernel-Ereignisse als Ereignisquelle |
| cross-domain | [591-cross-domain.nix](59-guardrails/591-cross-domain.nix) | Fail-closed assertions across domains |
| architecture-guardrails | [592-architecture-guardrails.nix](59-guardrails/592-architecture-guardrails.nix) | Globale Architektur-Guardrails: Zero-Container, SQLite-Schutz, Netns-Verbot |
| bind-guard | [593-bind-guard.nix](59-guardrails/593-bind-guard.nix) | Opt-in global SocketBindDeny for registry ports (foreign-bind guard) |
| agent-guard | [594-agent-guard.nix](59-guardrails/594-agent-guard.nix) | Repo-Guard: destructive disko actions only with explicit human override |
