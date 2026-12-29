---
id: "runtime-toolbox"
title: "Runtime-Toolbox — medinix-ops, Stream-Guard und Systemkleber"
status: active
complexity: 2
last_reviewed: 2026-12-29
tags:
  - runtime
  - systemd
  - go
links:
  todo: https://github.com/grapefruit89/mediNix-core/issues/20
  rest: https://github.com/grapefruit89/mediNix-core/issues/167
  scripting: https://github.com/grapefruit89/mediNix-core/issues/248
  register_audit: https://github.com/grapefruit89/mediNix-core/issues/255
---

# Runtime-Toolbox (`medinix-ops`)

Umsetzungs-Issues: **[#20](https://github.com/grapefruit89/mediNix-core/issues/20)** (Grundstein abgeschlossen), **[#167](https://github.com/grapefruit89/mediNix-core/issues/167)** (Probes/Gate/Timer-Guard), **[#248](https://github.com/grapefruit89/mediNix-core/issues/248)** (3-Welten-Skript-Umbau), **[#255](https://github.com/grapefruit89/mediNix-core/issues/255)** (`programm-register.json` v2 + Live-CVE „Orange Lampe“ & `audit-security`).

Bestandsaufnahme Phase 1: [`audit/script-inventory-2026-12-29.md`](audit/script-inventory-2026-12-29.md) (277 Einträge, davon 101 `runtime`: 31 Paketdateien + 70 eingebettete Nix-Blöcke, davon 53 > 10 Zeilen).

## Grundstein (2026-12-20, aktiv)

Das Go-Paket liegt aktuell flach unter [`../packages/medinix-ops/main.go`](../packages/medinix-ops/main.go) (`buildGoModule`,
stdlib-only, `CGO_ENABLED=0`, ein statisches Binary, **keine** `internal/`-
oder `cmd/`-Verschachtelung, keine Abhaengigkeiten):

- `main.go` — CLI-Rahmen, `version`, `help`, `doctor` (aktiv, #99); geplante
  Subcommands antworten bewusst mit Exit `2` (noch nicht verdrahtet).
- `contract.go` — fester Exit-Vertrag: `0` OK, `10` aktiver Stream,
  `2` Fehler/unbekannt (fail-closed); Erweiterung `11` = Orange-Lampe (`audit-cve`, #255).
- `streams.go` — Probe-Interface, parallele Ausfuehrung mit Kontext-Timeout
  und fail-closed Aggregation (jeder Fehler => `unknown`).
- `gate.go` — reine Gate-Policy (`Idle` erlaubt, `Active` blockiert mit `10`,
  `Unknown` blockiert mit `2`, `--force` als dokumentierter Admin-Pfad).
- Tests in `main_test.go`, `streams_test.go`, `gate_test.go`, `doctor_test.go`.

## Verbindliches Regelwerk (Scripting-Verfassung für ausführende Agenten)

Diese 5 Regeln sind für alle Wellen aus #248, #167 und #255 verbindlich.

### Regel 1 — Flachheits- & 3-Welten-Gesetz (keine Schubladen-Verschachtelung)

Ausführbare Skripte und Werkzeuge ohne eigene Dienstidentität liegen **außerhalb** der NixOS-Dienstdekaden `50`–`59` in genau drei flachen Welten:

```text
scripting/
  README.md              # Verbindliche Regeln, Exit-Code-Vertrag & Sprachleiter
  MANIFEST.tsv           # SSoT-Register aller 277+ Artefakte (nichts löschen: retired|superseded)
  runtime/               # Läuft AUF dem Ziel-NixOS / Live-Installer
    medinix-ops/         # Einziges Unterverzeichnis: DER GO-MOTOR (1 flaches package main, stdlib-only)
    505-wlan-recovery.sh # FLACH! Kein _0/_1/_2-Unterordner — das <NNN>-Präfix sortiert automatisch
    509-install.sh
    513-cloudflare-ddns.sh
  eval/                  # Läuft AUF Nobara / Dev-Maschine (Gates, Prüfer, Fuzzer, Admin-CLIs)
  github/                # Läuft NUR in GitHub Actions (CI-Helfer; Workflows rufen nur eval/ & github/)
```

`54-processing` bleibt für echte NixOS-Dienstmodule reserviert (optional künftig genau **eine** Datei `541-ops.nix`, falls ein dauerhafter Socket-Daemon nötig wird; keine `_1/_2/_3`-Unterordner).

### Regel 2 — 4-stufige KISS-Entscheidungsleiter (Skript-Veto vor jedem Umzug)

Kein eingebetteter Block > 10 Zeilen wird blind 1:1 kopiert. Prüfung von oben nach unten:

1. **Stufe 0 (0 Zeilen Code — NixOS/systemd nativ):** `StateDirectoryMode`, `RuntimeDirectoryMode`, `LoadCredentialEncrypted`, `systemd.tmpfiles`, `systemd.path`, `OnFailure` → Block entfällt (`status: superseded`).
2. **Stufe 1 (0 Zeilen Bash — Go-Motor `medinix-ops`):** Eines der 8 Standard-Subcommands unten → direkter Aufruf via `ExecCondition` / `ExecStartPre` / `ExecStart`.
3. **Stufe 2 (Flaches Plugin `scripting/runtime/<NNN>-<zweck>.sh`, Ziel ≤ 80–100 Z.):** Echte Einzelmodul-Ablauflogik (z. B. `509` Live-Installer oder `513` Cloudflare-Batch-API). Gebaut via `pkgs.writeShellApplication` (`set -euo pipefail` + `shellcheck`), nutzt den Go-Motor für Probes/Alerts/Creds.
4. **Stufe 3 (Bestehende Python-Pakete erhalten):** `arr-provision`, `hostctl`, `jellyfin-delete-sync`, `learn-remote` bleiben in Python (kein Big-Bang-Rewrite, #20).

### Regel 3 — Der Go-Motor (`medinix-ops`): exakt 8 Subcommands, 0 externe Dependencies

Flaches `package main`, reine Go-Stdlib, `CGO_ENABLED=0`, **kein** zentraler Root-Daemon (jede systemd-Unit startet `medinix-ops` unter ihrer eigenen UPG-UID und Sandbox). Keine hartkodierten App-Namen/Ports im Go-Code; Konfiguration kommt per CLI-Flags oder generiertem JSON direkt aus `medinix.manifest` / [`../5-medinix-core/50-foundation/programm-register.json`](../5-medinix-core/50-foundation/programm-register.json).

| # | Subcommand | Zweck | Ersetzt |
| --- | --- | --- | --- |
| 1 | `doctor --soll <json> [--json]` | Read-only Soll/Ist-Abgleich (StateDirs, Modes, Loopback-Ports) | aktiv (#99) |
| 2 | `stream-check --config <json>` / `gate [--force]` | Parallele Stream-Probes mit Timeout; Wartungs-Gate | #167 (`570`/`576`/`578`) |
| 3 | `probe` (`--http` / `--unix` / `--tcp`, `--expect`, `--timeout`, `--retries`) | Health-/Readiness-Probe | ~18 `curl --retry`/`sleep`-Loops |
| 4 | `cred-check <pfad:mode:uid>` | Existenz, Nicht-Leerheit, Oktal-Mode, Owner, kein `/nix/store`, 0 Content-Leak | ~17 Secret-/Rechte-Checks |
| 5 | `fresh-check --file <pfad> --max-age <dur>` | Stale-Guard auf Datei-`mtime` | `516`, `528`, `500` Bash-Guards |
| 6 | `notify --socket <sock> --topic <t> --title <...> --priority <...>` | `ntfy`-Push (Body per `stdin`, kein Secret in `argv`) | ~11 `ntfy`-`curl`-Snippets |
| 7 | `audit-security --ratchet <json> [--json] [--notify]` | Live `systemd-analyze security` (Overall-Exposure-Summary; `--json=short` liefert laut `systemd_security.py` keinen Gesamt-Score) gegen `ratchet.securityScores`, Toleranz +0.1, Drift orange `11`, Verschlechterung rot `2` | aktiv (#255, `574-doctor.nix` Oneshot+Timer) |
| 8 | `audit-cve --ratchet <json> [--json] [--notify]` | Ein-Klick-/Timer-Batch-POST an `https://api.osv.dev/v1/querybatch` plus Detail-GET je Advisory (Batch liefert nur IDs, kein CVSS) (Grün `0` / Orange `11` / Rot `2`) | aktiv (#255, `574-doctor.nix` Oneshot+Timer) |

### Regel 4 — Universeller Plugin- & Exit-Code-Vertrag

- **Exit-Codes:** `0` = OK / erlaubt · `10` = aktiver Stream / bewusst übersprungen (`ExecCondition`) · `11` = Orange-Lampe / Advisory-Warnung (`audit-cve`, Dienst läuft weiter) · `2` = Fehler / unbekannter Zustand / kritischer Verstoß (**fail-closed** → `OnFailure`).
- **Zero-Nix-Interpolation in `.sh`-Dateien:** Keine `${cfg...}`-Platzhalter in Skriptdateien (verhindert Store-/argv-Secret-Leaks wie #252). Nicht-Geheimnisse per `environment`/JSON, Geheimnisse **ausschließlich** via `$CREDENTIALS_DIRECTORY/<name>`.
- **7-Zeilen-Pflichtkopf je Plugin:** `medinix-script: v1`, `id`, `owner`, `world`, `invocation`, `contract`, `status` — maschinenlesbar geprüft gegen `scripting/MANIFEST.tsv`.

### Regel 5 — Mechanische Ratsche (`embedded_scripts_baseline`)

Analog zu `sections_baseline` erhält `tools/gate-policy.json` eine schrumpfende `embedded_scripts_baseline` (Schwellwert: > 10 Zeilen eingebettetes Skript in `.nix`-Dateien). Neue eingebettete Skripte > 10 Zeilen brechen das Fast-Gate sofort.

## 5-Wellen-Ausbauplan (atomare Pakete für ausführende Agenten)

Jede Welle ist ein eigener, abgeschlossener PR bzw. Lauf (strikt 1 Scope pro Lauf, Verifikation vor Merge):

| Welle | Ziel & Scope-Lock | Abnahme |
| --- | --- | --- |
| **Welle 0** | Ordner `scripting/{runtime,eval,github}/`, `scripting/README.md`, `scripting/MANIFEST.tsv` (aus Phase-1-TSV + 6 Muse-Nachzüglern aus `500`/`509`/`576`/`flake.nix`), Gate `scripting_manifest.py` + `embedded_scripts_baseline` in `tools/verify.sh`. Keine Verhaltensänderung am System. | Gate inkl. Negativtest grün; `verify.sh --fast` grün |
| **Welle 1** | Umzug `packages/medinix-ops/` → `scripting/runtime/medinix-ops/` (gleiches Binary); Implementierung von `probe`, `cred-check`, `fresh-check`, `notify` und echten `stream-check`-Probes (#167). | `go test ./...` grün (inkl. `httptest`/Unix-Socket/Exit `0`/`10`/`2`); Nix-Build grün |
| **Welle 2** | **Zuerst #252:** `582-gatus.nix` `storageHealth.token` aus Store/`argv` entfernen (`LoadCredential` + Grep-Gate gegen `Authorization: Bearer ${...}`). Danach kleine Runtime-Blöcke (`500`, `507`, `516`, `528`, `570`/`576`/`578`) auf Go-Motor umstellen (`status: superseded`). | `verify.sh --fast`, `mediNix-stack-eval` & Negativtest #252 grün |
| **Welle 3** | Top-5-Brocken als Zero-Interpolation-Plugins extrahieren: `513-cloudflare-dns.nix` (396 Z.), `551-jellyfin.nix` `preStart` (127 Z.), `570-storage.nix` Mover (140 Z.), `509-installer.nix` (#244, 376 Z.), `505-network-recovery.nix` (#243, 938 Z. → Ziel ~100–150 Z. + `wlan-recovery-contract.sh`). | `shellcheck` + `network-contract` + `mediNix-stack-eval` grün; `embedded_scripts_baseline` deutlich geschrumpft |
| **Welle 4** | `.github/scripts/export-folders.sh` → `scripting/github/`; 2 verwaiste Tool-Tests (`test_network_fetch_gate.py`, `test_registry_ssot.py`) an `verify.sh` anbinden oder begründet auf `status: retired` setzen. | Alle 3 Welten konsistent, `MANIFEST.tsv` 0 offene Waisen |
| **Welle 5** | **#255:** `programm-register.json` v2 (`declared` vs. `ratchet`), `/etc/medinix/register-ratchet.json`, `medinix-ops audit-security` & `audit-cve` (OSV.dev Batch-API, Orange Lampe `11`). Optional `54-processing/541-ops.nix` nur falls ein dauerhafter Socket-Daemon nötig wird. | `go test ./...` + Monotonie-Negativtest + `Beweis: ci` (danach `Beweis: host`) |

## Phase 0 — Timer-Triage (Stand 2026-12-20, unverändert gültig)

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
Guard dafuer ist Teil von [#167](https://github.com/grapefruit89/mediNix-core/issues/167).

## Abgrenzung

Kein Monolith-Daemon, keine UI, keine Backup-Logik (restic), keine
Rebuild-Orchestrierung (`hostctl`). Bestehende Python-Pakete bleiben in ihrer
Sprache; Bash bleibt nur fuer flache, `shellcheck`-geprüfte Plugins (`≤ 80–100 Z.`),
wo systemd oder `medinix-ops` nichts Nativeres bieten.
