---
id: "runtime-toolbox"
title: "Runtime-Toolbox — medinix-ops, Stream-Guard und Systemkleber"
status: active
complexity: 2
last_reviewed: 2026-12-20
tags:
  - runtime
  - systemd
  - go
links:
  todo: https://github.com/grapefruit89/mediNix-core/issues/20
---

# Runtime-Toolbox (`medinix-ops`)

Umsetzungs-TODO: **[#20](https://github.com/grapefruit89/mediNix-core/issues/20)**.

## Grundstein (2026-12-20)

Das Go-Paket liegt flach unter `packages/medinix-ops/` (`buildGoModule`,
stdlib-only, `CGO_ENABLED=0`, ein statisches Binary, **keine** `internal/`-
oder `cmd/`-Verschachtelung, keine Abhaengigkeiten):

- `main.go` — CLI-Rahmen, `version`, `help`; geplante Subcommands
  (`stream-check`, `gate`, `stream`, `baseline`, `keys`) antworten bewusst mit
  Exit `2` (noch nicht verdrahtet).
- `contract.go` — fester Exit-Vertrag: `0` OK, `10` aktiver Stream,
  `2` Fehler/unbekannt (fail-closed).
- `streams.go` — Probe-Interface, parallele Ausfuehrung mit Kontext-Timeout
  und fail-closed Aggregation (jeder Fehler => `unknown`).
- `gate.go` — reine Gate-Policy (`Idle` erlaubt, `Active` blockiert mit `10`,
  `Unknown` blockiert mit `2`, `--force` als dokumentierter Admin-Pfad).
- Tests in `main_test.go`, `streams_test.go`, `gate_test.go`.

## Phase 0 — Timer-Triage (Stand 2026-12-20)

Grundsatz: **systemd-native bzw. ereignisgesteuerte Mechanismen zuerst.** Ein
periodischer Timer ist nur zulaessig, wenn der Zustand wirklich extern oder
zeitbasiert ist und kein belastbares Ereignis existiert. Jeder verbleibende
Timer ist hier mit Begruendung erfasst.

### Bereits ereignisgesteuert (kein periodischer Timer)

| Mechanismus | Modul | Ausloeser |
| --- | --- | --- |
| `medinix-collector-resolve.service` | `507-observability-baseline.nix` | Boot + `networkd-dispatcher` (`routable`/`configured`) |
| `mediNix-drift-detection` | `577-hygiene.nix` | Boot + `systemd.path` (`PathChanged`) |
| `medinix-orphan-cleanup` | `577-hygiene.nix` | Boot + `systemd.path` (`PathChanged`) |
| On-Demand-HTTP | `503-policies.nix` | `systemd.sockets` / Socket-Activation |
| Backup-Folgeschritte | `576-backup.nix` | `OnSuccess` von `restic-backups-mediNix` |
| `medinix-disk-spindown` | `570-storage.nix` | einmaliger Boot-Service |

Entfernte Polling-Timer: `medinix-collector-resolve` (20 s, `35fab88`),
`mediNix-drift-detection` (30 min, `35fab88`), `medinix-orphan-cleanup` (taeglich,
`35fab88`), `idle-stop` (5 min, `35fab88`), SQLite-`PASSIVE`-Checkpoint (45 min,
`cdc49c9`).

### Verbleibende Timer

| Timer | Modul | Trigger | Klasse | Begruendung / Maßnahme |
| --- | --- | --- | --- | --- |
| `cloudflare-ddns` | `513-cloudflare-dns.nix` | `OnUnitActiveSec = ddns.interval`, `OnBootSec = 5m` | **periodisch, legitim** | Externe WAN-IP und Cloudflare-Zone sind nur durch Abfrage feststellbar; kein lokales Ereignis. |
| `cloudflare-ddns-reconnect` | `513-cloudflare-dns.nix` | `OnCalendar = ddns.reconnect.time` | **geplant, legitim** | Bewusste taegliche Router-Zwangstrennung; externer Batch-Termin. |
| `mediNix-storage-health` | `582-gatus.nix` | `OnBootSec = 2m`, `OnUnitActiveSec = interval` (5m) | **periodisch, legitim** | Push-Heartbeat an Gatus inkl. Mount-/Branch-Pruefung; Mount-Ereignisse allein liefern kein Gatus-TTL-Signal. |
| `medinix-vpn-selftest` | `586-vpn-selftest.nix` | `OnCalendar = interval` (5m) | **periodisch, legitim** | Prueft zeitabhaengige Handshake-Frische (max. 180 s) und Routing-Zustand; externe Netzlage. |
| `mediNix-boot-watchdog` | `584-post-boot-watchdog.nix` | `OnBootSec = 180s`, `RemainAfterElapse = false` | **einmalig (Boot-Ereignis)** | Kein periodischer Timer; genau ein Lauf nach dem Boot. |
| `mediNix-runtime-guard` | `583-runtime-guard.nix` | `OnCalendar = hourly` | **periodisch, legitim** | Laufzeit-Sicherheitsaudit (nftables-Tabellen, Wildcard-Listener, VPN-Interface); Wildcard-Binds erzeugen kein zuverlaessiges systemd-Ereignis. On-Demand-Hook kann in Phase 3 ergaenzt werden. |
| `medinix-disk-power` | `570-storage.nix` | `OnBootSec`/`OnUnitActiveSec = powerCheckInterval` (60s) | **periodisch, begruendete Ausnahme** | ATA-Standby/Active-Wechsel erzeugen kein udev-Ereignis; `hdparm -C` ist der einzige lesende Nachweis. |
| `mediNix-mover` | `570-storage.nix` | `OnUnitInactiveSec`/`OnBootSec = piggybackInterval` (5m) | **periodisch, begruendete Ausnahme** | Bewusster Idle-/Write-Batching-Ticker (ADR-57: ausdruecklich statt `PathChanged`, sonst HDD-Wake/Sturm waehrend SABnzbd-Entpacken). Phase 2 koppelt `medinix-ops gate` davor. |
| `mediNix-sqlite-truncate` | `571-sqlite-wal.nix` | `OnCalendar = cfg.schedule` | **geplant, legitim** | Schwerer `TRUNCATE`/`optimize`/`ANALYZE`-Lauf als Wartungsfenster; PASSIVE-Checkpoints erledigt SQLite selbst. |
| `mediNix-update-notifier` | `575-update-notifier.nix` | `OnCalendar = daily` | **periodisch, legitim** | Externer Flake-Update-Vergleich; kein lokales Ereignis. |
| `restic-backups-mediNix` | `576-backup.nix` | `OnCalendar = bkp.schedule` | **geplant, legitim** | Batch-Backup mit externem Ziel; klassischer Cron-/Timer-Fall. |
| `mediNix-backup-check` | `576-backup.nix` | `OnCalendar = weekly` | **geplant, legitim** | Periodische Integritaetspruefung des Repositories. |
| `mediNix-geoip-allow` | `528-geoip.nix` | `OnCalendar = cfg.refresh`, `OnBootSec = 3min` | **periodisch, legitim** | Externe GeoIP-/ASN-Listen aendern sich ausserhalb des Hosts. |

**Ergebnis der Triage:** Alle derzeitigen periodischen Timer sind entweder
bewusst geplante Batch-Jobs, zeitabhaengige externe Zustaende oder begruendete
Hardware-/Idle-Ausnahmen. Kein weiterer Timer ist heute ohne neue Ereignisquelle
(z. B. echtes Kernel-/udev-/API-Event) sauber ereignisgesteuert ersetzbar.
Neue periodische Timer ohne Eintrag in dieser Tabelle sind unzulaessig; ein
Guard dafuer ist Teil von Phase 5 (Issue #20).

## Noch nicht umgesetzt (siehe #20)

- HTTP-Probes fuer Jellyfin, Navidrome, Audiobookshelf inklusive Credentials
  ueber `LoadCredentialEncrypted`.
- `stream status|lease|release` und optionaler `stream-inhibit`-Listener.
- Einbindung in `576-backup.nix`, `570-storage.nix`, `578-admin-triggers.nix`
  und `packages/hostctl/deploy.py` (`safe-switch`).
- `baseline check`, Key-Lifecycle (`systemd-creds`), SQLite-Online-Backup.
- Phase 0 Rest: vollstaendiges Laufzeitskript-Inventar (alle `writeShell*`-
  Builder und rohen `script =`-Bloecke) in Tabellenform.
- Phase 5: Guard gegen neue unbegruendete `writeShell*`-Skripte und
  Polling-Timer.

## Abgrenzung

Kein Monolith-Daemon, keine UI, keine Backup-Logik (restic), keine
Rebuild-Orchestrierung (`hostctl`). Bestehende Python-Pakete bleiben in ihrer
Sprache; Bash bleibt nur fuer systemd-nahe Einzeiler.
