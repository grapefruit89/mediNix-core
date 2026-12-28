# mediNix-core — map.md (Navigation)

> Regeln: [AGENTS.md](AGENTS.md) · ≤ 100 Z./700 W./5500 B. (`gate cockpit`).

## 1. O(1)-Einstieg (keine Suche)

1. [5-medinix-core/_MAP.md](5-medinix-core/_MAP.md) — 2-Ebenen-Architekturkarte (Dekaden, Module, `A ↔ B`, Pakete).
2. [5-medinix-core/_QUELLEN.md](5-medinix-core/_QUELLEN.md) & [_MANIFEST.tsv](_MANIFEST.tsv) — Upstream-Quellen & Modul-Inventar.
3. [.agent-state.json](.agent-state.json) — Korridor (`locked_invariants`, `dead_ends_and_failures`).
4. [docs/gesetz/00-gesetz.md](docs/gesetz/00-gesetz.md) & [docs/gesetz/05-profil.md](docs/gesetz/05-profil.md) — Regelwerk & Header-Schema (`pruefer.py`).
5. [docs/adr/llm-index.json](docs/adr/llm-index.json) — ADRs; Verfassung: [ADR-0000](docs/adr/ADR-0000-dezimalrahmen-verfassung.md).
6. [docs/agents/entscheidungsregeln.json](docs/agents/entscheidungsregeln.json) — Regeln + Register (vor Rückfragen).
<<<<<<< HEAD
7. [tools/verify.sh](tools/verify.sh) — 3-Stufen-Leiter (`--fast` 44 / `--eval` 45 / `--full` 60).
=======
7. [tools/verify.sh](tools/verify.sh) — 3-Stufen-Leiter (`--fast` 44 / `--eval` 45 / `--full` 60).
>>>>>>> 2767318 (feat(register): Programmregister als einzige SSOT mit Nix-Abgleich und Bloat-Trennung)
> **Pflicht-Einstieg vor TODO/ROADMAP:** [SCRATCHBOARD.md](SCRATCHBOARD.md).

## 2. Dekaden-Inventar (`5-medinix-core/`)

| Bereich | Rolle | Kerninhalt |
|---|---|---|
| [50-foundation](5-medinix-core/50-foundation/_MAP.md) | Foundation | 500 Framework/Baseline · 501 Engine · 502–504 · 506 Smoke · 508 Cluster · 509 Installer · `service-factory` · `banned-ratchet.json` |
| [51-access](5-medinix-core/51-access/_MAP.md) | Ingress | 511 Caddy · 512 Pocket-ID · 513 DDNS/Speedport · 514 ACME · 515 Blocky · 516 CrowdSec · 517 OAuth2 · 518 Landing · 519 Guardrails |
| [52-security](5-medinix-core/52-security/_MAP.md) | Security | 520 Baseline/nftables · 521 Creds · 525 VPN · 526 Zonen · 527 SSH-Guard · 528 GeoIP · `creds.nix` |
| [53-ingestion](5-medinix-core/53-ingestion/_MAP.md) | Acquisition | 531 Kern-Trio · 534 Readarr · 535 Lidarr · 537 Recyclarr · 538 Provisioning · `arr-factory.nix` |
| [53-ingestion](5-medinix-core/53-ingestion/_MAP.md) | Ingestion | 539 SABnzbd |
| [55-core](5-medinix-core/55-core/_MAP.md) | Kern | 551 Jellyfin · 552 ABS · 553 Navidrome · 554 Seerr · 555 ReadMeABook · 556 DroppedNeedle |
| [56-player](5-medinix-core/56-player/_MAP.md) | Player (LAN-only) | 561 Labwc-Kiosk (Fladder/Moonfin/Moonlight/YouTube) · 562 Modus-Umschalter/Moonlight/Keymap |
| [57-maintenance](5-medinix-core/57-maintenance/_MAP.md) | Maintenance | 570 Storage · 571 WAL · 575 Updates · 576 Backup · 577 Hygiene · 578 Admin-Triggers |
| [58-observability](5-medinix-core/58-observability/_MAP.md) | Observability | 580 Victoria · 581 ntfy · 582 Gatus · 583 Guard · 584 Watchdog · 585 Exporters · 586 VPN · 587 Disk · 588 Audit · 589 Overlook |
| [59-guardrails](5-medinix-core/59-guardrails/_MAP.md) | Guardrails | 591 Cross-Domain · 592 Architektur-Guardrails & Ratsche |
| `packages/` | Pakete | `hostctl`, `arr-provision`, `droppedneedle`, `overlook`, `readmeabook`, `learn-remote` |
| `tools/` | Werkzeuge | `verify.sh` · `medinix-cli.py` · `gesetz/` (`karte.py`, `pruefer.py`, `freigeben.py`) · `checks/` |
| `docs/` | Wissen | [NAVIGATION.md](docs/NAVIGATION.md) · [RUNBOOK.md](docs/RUNBOOK.md) · [CONVENTIONS.md](docs/CONVENTIONS.md) · [TERMINOLOGY.md](docs/TERMINOLOGY.md) |
| [flake.nix](flake.nix) | Outputs | Modul-/Paket-Exports, `lib.mkHostTooling`, Checks & Negativtests |

## 3. Task-to-File-Matrix

| Aufgabe | Zuerst lesen | Dann / Aktion |
|---|---|---|
| Modul/Dienst finden | [5-medinix-core/_MAP.md](5-medinix-core/_MAP.md) | Dekaden-`_MAP.md` (`Nutzt →` / `Genutzt von ←`) |
| Neuen Dienst anlegen | [docs/NAVIGATION.md](docs/NAVIGATION.md) | `lib/framework.nix`, `service-factory.nix` |
| UID/Port/GID ableiten | `50-foundation/501-decimal-engine.nix` | [ADR-0000](docs/adr/ADR-0000-dezimalrahmen-verfassung.md) (UPG) |
| Hardening | `50-foundation/503-policies.nix` | `50-foundation/banned-ratchet.json`, `592-architecture-guardrails.nix` |
| Ingress | `51-access/_MAP.md` | [docs/ingress-security-matrix.md](docs/ingress-security-matrix.md), `519-ingress-guardrails.nix` |
| Firewall / Secrets | `52-security/_MAP.md` | `520-core-security.nix`, `521-creds.nix` |
| `*arr` | `53-ingestion/_MAP.md` | `531-core-arrs.nix`, `538-provisioning.nix`, `arr-factory.nix` |
| Core | `55-core/_MAP.md` | `551-553` (Wiedergabe), `554-556` (Requests) |
| Player | `56-player/_MAP.md` | `561-player.nix`, `562-moonlight.nix` |
| Backup / Storage | `57-maintenance/_MAP.md` | `570-storage.nix`, `576-backup.nix` |
| Monitoring / Alerts | `58-observability/_MAP.md` | `580-victoria.nix`, `581-ntfy.nix`, `582-gatus.nix`, `589-overlook.nix` |
| Neue `.nix`-Datei | [docs/gesetz/05-profil.md](docs/gesetz/05-profil.md) | `python3 tools/gesetz/pruefer.py` + `karte.py --write` |
| Aufgaben / ADRs | [docs/archive/todo/tasks.json](docs/archive/todo/tasks.json) | [docs/adr/llm-index.json](docs/adr/llm-index.json) |
| Betrieb / Verify | [docs/RUNBOOK.md](docs/RUNBOOK.md) | `bash tools/verify.sh --fast` / `--eval` / `--full` |

## 4. Gates & Budgets

<<<<<<< HEAD
- Verify: `bash tools/verify.sh --fast` (44) / `--eval` (45) / `--full` (60).
=======
- Verify: `bash tools/verify.sh --fast` (44) / `--eval` (45) / `--full` (60).
>>>>>>> 2767318 (feat(register): Programmregister als einzige SSOT mit Nix-Abgleich und Bloat-Trennung)
- Karten (`tools/gesetz/karte.py --write`): `5-medinix-core/**/_MAP.md`, `_QUELLEN.md`, `_MANIFEST.tsv`; `*/AGENTS.md` via `medinix-cli.py meta generate-docs` — generiert.
- Cockpit: `AGENTS.md` ≤ 70 Z./650 W./6000 B.; `map.md` ≤ 100 Z./700 W./5500 B.
- Verbindlich: lokal-only, UPG, systemd-first, Zero Docker, Zero Password, fail-closed.
