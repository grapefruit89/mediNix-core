# mediNix-core — AGENTS.md (Verhalten & Invarianten)

> **Navigation:** `map.md`; Verfassungsquelle; `CLAUDE.md`/`GEMINI.md` Symlinks.
> Budget: 70 Z./500 W./4000 B. (`cockpit`).

## 1. Lokal-First & explizite Deploy-Freigabe
- Standard: lokal bauen (`nix flake check`), kein `--impure`/unreine Quellen.
- Remote (`ssh`/`ping`/`nixos-rebuild`) nur auf ausdrücklichen Auftrag („Deploy“, „Go“): sofort ausführen, nicht nachfragen. Push ohne Freigabe tabu.

## 2. Single Source of Truth für Arbeit
- **Scratchboard (R0):** Befunde zuerst in `docs/meta/SCRATCHBOARD.md`; kein Direkt-Patching.
- **Offene Arbeit: `docs/archive/todo/tasks.json` (SSoT)**, Abruf `medinix` CLI; Tasks mit `source.ref`+`why`/`steps_open`, `gate tasks`. Ideen nur ins `why`.

## 3. Verifikations-Leiter (vor jedem Commit)
- `bash tools/verify.sh` — nixfmt, Eval stack+q958, Gates (~5–8 s).
- `--full` = `nix flake check` mit Builds/VM-Tests; nur bei flake-/Paket-Änderungen oder Zuruf. `--rebuild` tabu.
- Rotes Gate: Ursache beheben, nie umgehen.
- CI-Beweis: `gh run list --limit 12 --json name,conclusion,headSha`.

## 4. Architektur-Invarianten (ADR-0000/0002/0003 — verbindlich)
> **ARCHITEKTUR-GESETZ (ADR-0000 §16):** **Dendritisch > Konsolidierung > Splitterdateien.**
> **I.** Ein Programm = eine Datei (`NNN-<programm>.nix`); keine Sammeldatei (eigener Lebenszyklus/StateDir/Security-Profil).
> **II.** Keine Splitter (`*-options.nix`, `*-systemd.nix`, `*-firewall.nix`); geteilte Mechanik = `kind: library`.
> **III.** Ausnahme: Arr-Kern-Trio `53-acquisition/531-core-arrs.nix`; `medinix-cli.py gate dendritic`.
- **Dezimalrahmen (UPG):** `Port=UID=Primär-GID=ServiceNum×10`. `media` (GID 5000) supplementär (`extraGroups`), nie Primärgruppe. Ablagen `2775 root:media` (SetGID). Flach: `XX-domain/NNN-dienst.nix`.
- **systemd-first:** journald, systemd.timer/-tmpfiles/-creds/-resolved, Socket-Activation, cgroup v2, nftables, oomd, `WatchdogSec`. Kein Wrapper wo systemd reicht.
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
- **Keine eigenmächtigen Ausnahmen:** „alle Hosts“ heißt alle — nie still Opt-out-Flags (`enable = false`) je Host einbauen.
- **Stop-on-First-Miss:** nach 1 Ping/SSH-Fehlschlag sofort Router-Leases/ARP prüfen; max. 3 Calls.
- **Scope-Lock:** nur aktuelle Aufgabe; Altlasten ignorieren.
- **Begriffe:** Semantic Anchors aus `docs/TERMINOLOGY.md`/`docs/NIXOS-ANCHORS.md`.
- **Neue `.nix`-Dateien:** nixmeta-v3-Header (ADR-00); `medinix-cli.py gate nixmeta` erzwingt.

## 6. VERBOT: Upstream-Code-Analyse & Reverse-Engineering
- **STRIKT VERBOTEN:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder binäre DBs (LevelDB, SQLite-Interna) externer Projekte (`jellyfin*`, `nixpkgs`) laden/entpacken/lesen/analysieren.
- **ERLAUBT:** NixOS-Optionen, CLI-Flags (`--help`), Konfigdateien (`.nix`,`.json`,`.conf`,`.xml`), eigene Repo-Dateien.
- **ESKALATION:** Ohne dokumentierte Option steuerbar? **Sofort abbrechen**, UI-Einstellung/Workaround vorschlagen – nie Upstream-Code analysieren.

## 7. Abschluss
`RECHERCHE-CALLS: n | EXTERN: n`; fertig = jedes Teilziel belegt, Teillücken nennen.
