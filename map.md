# mediNix-core — map.md (Navigation)

> Verhalten/Invarianten: `AGENTS.md`.
> Diese Datei beantwortet nur **wo liegt was** und **welche Datei zuerst**.
> Budget: ≤ 100 Zeilen / ≤ 700 Wörter / ≤ 5.500 Bytes (`tools/check_ai_cockpit.py`).

## 1. O(1)-Einstieg (4 Schritte, keine Suche)

1. `.agent-state.json` — Korridor: `locked_invariants`, `dead_ends_and_failures`,
   `recent_refactorings`, `corridor` (Whitelist/Blacklist).
2. `docs/archive/todo/tasks.json` — einzige Handquelle offener Arbeit (`status`, `priority`, `wave`, `source.ref`).
   Aufgaben liegen direkt in `docs/archive/todo/tasks.json` (SSoT), Abruf via `medinix`.
3. `docs/adr/llm-index.json` — aktive ADRs, `start_here`, Namensregeln;
   Verfassung: `docs/adr/ADR-0000-dezimalrahmen-verfassung.md`.
4. `tools/verify.sh` — lokale Leiter; ausführen mit `bash tools/verify.sh`.

## 2. Dekaden-Inventar (Dezimalrahmen, ADR-0000)

Alle Dekadenordner liegen unter `5-medinix-core/`; Pfade hier relativ dazu.

| Ordner / Datei | Rolle | Kerninhalt |
|---|---|---|
| `50-core/` | Foundation | `501-decimal-engine.nix`, `500-framework.nix` (Dezimalrahmen+Registry+Manifest, SSoT), `502-host.nix`, `503-policies.nix`, `504/505` Host-Profile, `service-factory.nix`, `service-contract.nix`, `BANNED_TECHNOLOGIES.md` |
| `51-ingress/` | Access | 511 Caddy · 512 Pocket-ID · 513 DDNS/Speedport · 514 ACME · 515 Blocky · 516 CrowdSec · 517 OAuth2-Proxy · 518 Landingpage · 519 Guardrails |
| `52-security/` | Security | 520 Baseline/nftables · 521 sealed Credentials · 525 WireGuard/Killswitch |
| `53-acquisition/` | Ingestion | 531 Kern-Trio (Sonarr/Radarr/Prowlarr) · 534 optionale Arrs (Readarr/Lidarr) · 537 Recyclarr · 538 Provisioning · `arr-factory.nix` |
| `54-processing/` | Processing | 541 SABnzbd |
| `55-core/` | Kern (Wiedergabe) | 551 Jellyfin · 552 Audiobookshelf · 553 Navidrome |
| `56-exposition/` | Exposition | 561 Expositions-Apps: 554 Seerr · 555 ReadMeABook · 556 DroppedNeedle |
| `57-maintenance/` | Maintenance | 570 Storage/Tiering/Mover · 571 SQLite-WAL · 575 Update-Notifier · 576 Backup/SSH · 577 Hygiene |
| `58-observability/` | Observability | 581 ntfy · 582 Gatus · 583 Runtime-Guard · 584 Boot-Watchdog · 585 Exporter · 586 VPN-Selftest · 587 Disk-Health |
| `59-guardrails/` | Guardrails | 591 Cross-Domain · 592 Architektur-Guardrails |
| `tools/` | Werkzeuge | `medinix-cli.py` (gate/meta/audit/bundle) · `checks/` (5 Module) · `gate-policy.json` · `verify.sh` · `setup-dev.sh` |
| `docs/adr/` | Entscheidungen | `ADR-0000` (Verfassung) · `ADR-00-nixmeta-v3` (Header) · Manifest `ADR-0003` · Index `llm-index.json` |
| `docs/` | Wissensbasis | `NAVIGATION.md`, `RUNBOOK.md`, `CONVENTIONS.md`, `TERMINOLOGY.md`, `NIXOS-ANCHORS.md`, `modules/<id>-<dienst>.md`, `AUDIT-LEDGER.md` |
| `docs/archive/todo/` | Arbeit | `tasks.json` (Handquelle) · Altstände in Obsidian |
| `flake.nix` | Outputs | Modul-/Paket-Exports + Checks (Port-Riegel, Negativtests, Unit-/VM-Skripte) |

## 3. Task-to-File-Matrix (Task → Datei zuerst)

| Aufgabe | Zuerst lesen | Dann / Aktion |
|---|---|---|
| Neuen Dienst aufnehmen | `docs/NAVIGATION.md` | `50-core/500-framework.nix`, `50-core/service-factory.nix` |
| UID/Port/GID ableiten | `50-core/501-decimal-engine.nix`, `50-core/500-framework.nix` | `docs/adr/ADR-0000-…md` (UPG) |
| Hardening ändern | `50-core/503-policies.nix` | `docs/adr/ADR-5050-…md`, `systemd-analyze security` |
| Ingress/Route/SSO | `51-ingress/511-caddy.nix` bzw. `517-oauth2-proxy.nix` | `docs/ingress-security-matrix.md`, 519-Guardrails |
| Firewall/Secrets | `52-security/520-core-security.nix`, `521-creds.nix` | `docs/adr/ADR-521-secret-management.md` |
| *arr-Stack | `53-acquisition/531-core-arrs.nix`, `534-optional-arrs.nix` | `53-acquisition/arr-factory.nix` |
| Download/Mover | `54-processing/541-sabnzbd.nix`, `57-maintenance/570-storage.nix` | `docs/adr/ADR-570-storage-tiering-mergerfs.md` |
| Kern: Wiedergabe | `55-core/551-553-*.nix` | `docs/modules/`-Seite des Dienstes |
| Kern: Anfragen | `56-exposition/561-exposition-apps.nix` | `docs/adr/ADR-554-seerr.md`, `ADR-555`, `ADR-556` |
| Backup/Restore | `57-maintenance/576-backup.nix` | `docs/adr/ADR-576-backup.md` |
| Monitoring/Health | `58-observability/582-gatus.nix` | `581-ntfy.nix`, `583-runtime-guard.nix` |
| Domain-übergreifend prüfen | `59-guardrails/591-cross-domain.nix` | `docs/adr/ADR-0003-architektur-manifest.md` |
| Offene Arbeit / Befund | `docs/archive/todo/tasks.json` | `tools/check_tasks.py`, `medinix` |
| Architektur-Entscheidung | `docs/adr/llm-index.json` | passende `ADR-*.md`, `check_adrs.py` |
| Konvention / Begriff | `docs/CONVENTIONS.md`, `docs/TERMINOLOGY.md` | `docs/NIXOS-ANCHORS.md`, `docs/anchors/` |
| Betrieb / Triage | `docs/RUNBOOK.md` | `docs/AGENT-READINESS.md` |
| Verifikation / CI | `tools/verify.sh` | `flake.nix` (Checks), `.github/workflows/` |
| Neue `.nix`-Datei | `docs/adr/ADR-00-nixmeta-v3-header.md` | Header + `tools/nixmeta_check.py` |

## 4. Gates & Budgets

- Verifikation: `bash tools/verify.sh` (14 Prüfungen, mit Builds); `--fast` ist **nicht** commit-fähig.
- Generierte Sichten: `*/AGENTS.md` (via medinix-cli meta) — nie von Hand editieren.
- Cockpit-Budget: `AGENTS.md` ≤ 70 Z. / ≤ 500 W. / ≤ 4000 B., `map.md` ≤ 100 Z. / ≤ 700 W. / ≤ 5500 B. (`tools/check_ai_cockpit.py`).
- Verbindlich: reine lokale Entwicklung, Dezimalrahmen/UPG, systemd-first, Zero Docker, fail-closed.
