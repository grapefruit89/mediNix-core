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

Das Go-Paket liegt unter `packages/medinix-ops/` (`buildGoModule`, stdlib-only,
`CGO_ENABLED=0`, ein statisches Binary). Der erste Stand enthaelt:

- `cmd/medinix-ops` — CLI-Rahmen, `version`, `help`; geplante Subcommands
  (`stream-check`, `gate`, `stream`, `baseline`, `keys`) antworten bewusst mit
  Exit `2` (noch nicht verdrahtet).
- `internal/exitcode` — fester Exit-Vertrag: `0` OK, `10` aktiver Stream,
  `2` Fehler/unbekannt (fail-closed).
- `internal/streams` — Probe-Interface, parallele Ausfuehrung mit Kontext-Timeout
  und fail-closed Aggregation (jeder Fehler => `unknown`).
- `internal/gate` — reine Gate-Policy (`Idle` erlaubt, `Active` blockiert mit `10`,
  `Unknown` blockiert mit `2`, `--force` als dokumentierter Admin-Pfad).
- `internal/baseline`, `internal/keys` — reservierte Pakete fuer Phase 3/4.

## Noch nicht umgesetzt (siehe #20)

- HTTP-Probes fuer Jellyfin, Navidrome, Audiobookshelf inklusive Credentials
  ueber `LoadCredentialEncrypted`.
- `stream status|lease|release` und optionaler `stream-inhibit`-Listener.
- Einbindung in `576-backup.nix`, `570-storage.nix`, `578-admin-triggers.nix`
  und `packages/hostctl/deploy.py` (`safe-switch`).
- `baseline check`, Key-Lifecycle (`systemd-creds`), SQLite-Online-Backup.
- Weitere Timer-Rueckbauten: `medinix-collector-resolve` ist seit `35fab88`
  ereignisgesteuert (networkd-dispatcher); `mediNix-drift-detection` und
  `medinix-orphan-cleanup` laufen seit `35fab88` ueber `systemd.path`.
  Weiter offen bzw. bewusst periodisch: `583-runtime-guard` (hourly),
  `570-disk-power`, `570-mover`-Timer, `584-post-boot-watchdog`,
  `586-vpn-selftest`, `582-storage-health`, `528-geoip-allow`,
  `513-cloudflare-ddns`, `571-sqlite-truncate`, `575-update-notifier`,
  `576-backup`, `576-backup-check`.

## Abgrenzung

Kein Monolith-Daemon, keine UI, keine Backup-Logik (restic), keine
Rebuild-Orchestrierung (`hostctl`). Bestehende Python-Pakete bleiben in ihrer
Sprache; Bash bleibt nur fuer systemd-nahe Einzeiler.
