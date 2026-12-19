# mediNix-core — AGENTS.md

> **Navigation:** `map.md`; `CLAUDE.md`/`GEMINI.md` Symlinks. Budget: 50 Z./500 W./4000 B.
> 🚫 **Ratsche (1-SSoT):** `50-foundation/banned-ratchet.json` (append-only, `banned_allowlist` leer) + `50-foundation/BANNED_TECHNOLOGIES.md`; Nix `592` und `gate banned` lesen beides; `docToken`-Sync.

## 1. Lokal-First & Deploy-Freigabe
- Standard: `bash tools/verify.sh --fast`/`--eval`; `nix flake check` nur bei Flake-/Paket-/VM-Änderung; kein `--impure`/unreine Quellen.
- Remote (`ssh`/`ping`/`nixos-rebuild`) nur auf Auftrag; Push nur mit Freigabe.

## 2. Single Source of Truth
- **Einstieg:** `AGENTS.md` → `SCRATCHBOARD.md` → Verträge → ROADMAP/`docs/archive/todo/tasks.json` → Code; Befunde: `docs/meta/SCRATCHBOARD.md`.
- **Offen:** `docs/archive/todo/tasks.json` (SSoT; `medinix`, `gate tasks`), `source.ref`+`why`/`steps_open`; Ideen nur ins `why`.

## 3. Verifikations-Leiter
- `verify.sh`: `--fast` Format/Gates; `--eval` + stack-eval; `--full` Flake-Checks (no-build; Builds/VM via `nix flake check`).
- Gates: nixfmt, statix, deadnix, `gate banned/manifest/sources/adrs/corridor/idioms`, `negative-*`/`mediNix-*`; kein LLM-Review.
- Rotes Gate: Ursache beheben, nie umgehen. CI: `gh run list --limit 12 --json name,conclusion,headSha`.

## 4. Architektur-Invarianten (ADR-0000/0002/0003)
> **Gesetz (§16):** Dendritisch > Konsolidierung > Splitter.
> **I.** Ein Programm = Datei (`NNN-<programm>.nix`), eigener Lifecycle/StateDir/Security.
> **II.** Keine Splitter (`*-options/-systemd/-firewall.nix`); geteilt = `kind: library`.
> **III.** Ausnahme Arr-Trio `53-acquisition/531-core-arrs.nix`; `gate dendritic`.
- **UPG:** `Port=UID=Primär-GID=ServiceNum×10`; `media` (5000) nur supplementär; Ablagen `2775 root:media`; flach `XX-domain/NNN-dienst.nix`.
- **systemd-first:** journald, timer/tmpfiles/creds/resolved, Socket-Activation, cgroup v2, nftables, oomd, `WatchdogSec`.
- **Zero Docker:** keine Container/netns; VPN via `meta skuid`+Policy-Routing; Backends `127.0.0.1`.
- **Fail-closed:** `throw`-Assertions, keine Warnungen. **Secrets:** nur `LoadCredentialEncrypted`/`EnvironmentFile`.
- **Caddy:** global aktiv → inject, sonst `caddy-media`. **Konten:** `medinix` passwordless sudo, kein Root-SSH, TTY-Autologin; Assertion bricht Build.

### 4.1 Host-Grenze
- `mediNix-core` bleibt host-agnostisch; `mediNix-hosts` parkt nur unvermeidbare Werte (IPs/Geräte/Keys).
- **Flake zuerst:** Logik generisch im Core lösen (keine Hostnamen, LAN-IPs, Geräte, Hardwarepfade, Tastencodes); Optionen/Contracts statt Host-Ausweichen; keine kopierte Fachlogik, Muster als Option/Library/Modul zurückführen.

## 5. Arbeitsdisziplin
- **Record:** `.agent-state.json` nur bei Invarianten/Sackgassen; ADR → `docs/adr/llm-index.json`; Quelle → `docs/UPSTREAM-SOURCES.md`.
- **Entscheidungs-Gate:** Policy-Konflikt (526 vs. ADR-52, 443-only, PCR) → stoppen, Optionen nennen, warten.
- **Wirksamkeit:** Option braucht Leser; NixOS via `nix eval`, Units via `systemctl show`/`busctl`.
- **Lesen:** gezielt, `grep`/`find` nie über `/`; nach 3 Calls stoppen/fragen.
- **Keine Ausnahmen:** „alle Hosts“ = alle; Scope-Lock nur Aufgabe; Begriffe `TERMINOLOGY.md`/`NIXOS-ANCHORS.md`.
- **Stop-on-First-Miss:** 1 Ping/SSH-Miss → Router-Leases/ARP; max. 3 Calls. **Neue `.nix`:** nixmeta-v3-Header (ADR-00); `gate nixmeta`.
- **Issues:** Pflicht-Templates + Rollen/Dedupe → docs/agents/ISSUE-PROTOCOL.md (Freiform verboten).

## 6. Upstream & Code-Verbot
- **Zuerst:** gepinntes `nixpkgs` (`nix eval`/Option), Noogle, Release/Doku; Notizen kein Beleg.
- **VERBOTEN:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder Binär-DBs externer Projekte lesen/analysieren.
- **ERLAUBT:** NixOS-Optionen, `--help`, Konfigdateien, eigener Code.
- **ESKALATION:** Ohne Option steuerbar? Sofort abbrechen.

## 7. Abschluss
`RECHERCHE-CALLS: n | EXTERN: n`; `git diff --stat`, Doku-Drift (`README.md`, `AGENTS.md`, `*-SERVICE.md`, `meta`) fixen, Restrisiken nennen.
