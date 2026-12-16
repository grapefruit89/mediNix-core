# mediNix-core — AGENTS.md (Verhalten & Invarianten)

> **Navigation:** `map.md`; Verfassung; `CLAUDE.md`/`GEMINI.md` Symlinks.
> Budget: 70 Z./500 W./4000 B. (`cockpit`).

> 🚫 **Verworfen bleibt verworfen (1-SSoT-Ratsche):** SSoT ist
> `5-medinix-core/50-core/banned-ratchet.json` (append-only, `banned_allowlist` ler).
> Doku: `5-medinix-core/50-core/BANNED_TECHNOLOGIES.md` + `docs/LASTEN-PFLICHTENHEFT.md`;
> Nix `592` und `gate banned` lesen dieselbe JSON.

## 1. Lokal-First & explizite Deploy-Freigabe
- Standard: lokal bauen (`nix flake check`), kein `--impure`/unreine Quellen.
- Remote (`ssh`/`ping`/`nixos-rebuild`) nur auf Auftrag („Deploy“, „Go“): sofort ausführen; Push ohne Freigabe tabu.

## 2. Single Source of Truth für Arbeit
- **Einstieg:** `AGENTS.md` → Root-`SCRATCHBOARD.md` → Verträge → `docs/meta/ROADMAP.md`/`docs/archive/todo/tasks.json` → Code. Befunde: `docs/meta/SCRATCHBOARD.md` (R0).
- **Offene Arbeit: `docs/archive/todo/tasks.json` (SSoT)**, Abruf `medinix`; Tasks mit `source.ref`+`why`/`steps_open`, `gate tasks`. Ideen nur ins `why`.

## 3. Verifikations-Leiter (vor jedem Commit)
- `bash tools/verify.sh` — nixfmt, Eval stack+q958, Gates (~5–8 s).
- `--full` = `nix flake check` mit Builds/VM-Tests; nur bei Flake-/Paket-Änderung oder Zuruf. `--rebuild` tabu.
- Rotes Gate: Ursache beheben, nie umgehen.
- CI-Beweis: `gh run list --limit 12 --json name,conclusion,headSha`.

## 4. Architektur-Invarianten (ADR-0000/0002/0003 — verbindlich)
> **ARCHITEKTUR-GESETZ (ADR-0000 §16):** **Dendritisch > Konsolidierung > Splitterdateien.**
> **I.** Ein Programm = eine Datei (`NNN-<programm>.nix`), eigener Lifecycle/StateDir/Security.
> **II.** Keine Splitter (`*-options.nix`, `*-systemd.nix`, `*-firewall.nix`); geteilt = `kind: library`.
> **III.** Ausnahme: Arr-Trio `53-acquisition/531-core-arrs.nix`; `medinix-cli.py gate dendritic`.
- **Dezimalrahmen (UPG):** `Port=UID=Primär-GID=ServiceNum×10`. `media` (GID 5000) supplementär, nie Primärgruppe. Ablagen `2775 root:media` (SetGID). Flach: `XX-domain/NNN-dienst.nix`.
- **systemd-first:** journald, timer/tmpfiles/creds/resolved, Socket-Activation, cgroup v2, nftables, oomd, `WatchdogSec`; kein Wrapper wo systemd reicht.
- **Zero Docker:** keine Container, kein `netns`. VPN-Confinement via `meta skuid` + Policy-Routing. Backends an `127.0.0.1`.
- **Fail-closed:** Assertions brechen Build ab (`throw`), nie stille Warnungen.
- **Keine Inline-Secrets:** nur `LoadCredentialEncrypted` oder `EnvironmentFile`.
- **Chameleon Caddy:** globales Caddy aktiv → inject; sonst `caddy-media`.
- **Zugangsmodell:** Hauptbenutzer `medinix`: passwordless sudo, kein Root-SSH, TTY-Autologin. Konten-Assertion bricht Build ab.

## 5. Arbeitsdisziplin
- **Pre-Check/Post-Record:** `.agent-state.json`, `docs/adr/llm-index.json`; Post: `.agent-state.json`, `docs/UPSTREAM-SOURCES.md`.
- **Deklariert ≠ wirkt:** jede Option braucht einen Leser.
- **Maschinenlesbar:** NixOS-Optionen via `nix eval`, Units via `systemctl show`/`busctl`.
- **Finden statt Suchen:** gezielt lesen; `grep`/`find` nie ungerichtet über `/`, nach 3 Calls stoppen/fragen.
- **Keine eigenmächtigen Ausnahmen:** „alle Hosts“ heißt alle — keine stillen Opt-out-Flags je Host.
- **Stop-on-First-Miss:** nach 1 Ping/SSH-Miss sofort Router-Leases/ARP prüfen; max. 3 Calls.
- **Scope-Lock:** nur aktuelle Aufgabe. **Begriffe:** `docs/TERMINOLOGY.md`/`docs/NIXOS-ANCHORS.md`.
- **Neue `.nix`-Dateien:** nixmeta-v3-Header (ADR-00); `gate nixmeta`.

## 6. Upstream-Code-Verbot
- **VERBOTEN:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder binäre DBs externer Projekte laden/lesen/analysieren.
- **ERLAUBT:** NixOS-Optionen, `--help`, Konfigdateien (`.nix`/`.json`/`.conf`/`.xml`), eigene Repo-Dateien.
- **ESKALATION:** Ohne Option steuerbar? **Sofort abbrechen**, nie Upstream-Code analysieren.

## 7. Abschluss
`RECHERCHE-CALLS: n | EXTERN: n`; fertig = jedes Teilziel belegt, Teillücken nennen.
