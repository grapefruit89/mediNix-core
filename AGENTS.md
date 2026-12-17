# mediNix-core — AGENTS.md

> **Navigation:** `map.md`; `CLAUDE.md`/`GEMINI.md` Symlinks.
> Budget: 70 Z./500 W./4000 B. (`cockpit`).

> 🚫 **Ratsche (1-SSoT):** `5-medinix-core/50-core/banned-ratchet.json` (append-only, `banned_allowlist` leer) + `5-medinix-core/50-core/BANNED_TECHNOLOGIES.md` (`docs/LASTEN-PFLICHTENHEFT.md`); Nix `592` und `gate banned` lesen sie. Verworfene Muster/Optionen mit `docToken` nachziehen (`gate banned` prüft Doc-Sync).

## 1. Lokal-First & Deploy-Freigabe
- Standard: `bash tools/verify.sh --fast`/`--eval`; `nix flake check` nur bei Flake-/Paket-/VM-Änderung; kein `--impure`/unreine Quellen.
- Remote (`ssh`/`ping`/`nixos-rebuild`) nur auf Auftrag („Deploy“, „Go“); Push ohne Freigabe tabu.

## 2. Single Source of Truth
- **Einstieg:** `AGENTS.md` → Root-`SCRATCHBOARD.md` → Verträge → ROADMAP/`docs/archive/todo/tasks.json` → Code; Befunde: `docs/meta/SCRATCHBOARD.md` (R0).
- **Offene Arbeit:** `docs/archive/todo/tasks.json` (SSoT; Abruf `medinix`, `gate tasks`); Tasks: `source.ref`+`why`/`steps_open`; Ideen nur ins `why`.

## 3. Verifikations-Leiter (vor jedem Commit)
- `verify.sh`: `--fast` (Format/Gates); `--eval` + stack-eval; `--full` alle Repo-/Flake-Checks (no-build; Builds/VM via `nix flake check`).
- Deterministische Gates: nixfmt, statix, deadnix, `gate banned/manifest/sources/adrs/corridor/idioms`, `negative-*`/`mediNix-*`; kein LLM-Review.
- Rotes Gate: Ursache beheben, nie umgehen. CI-Beweis: `gh run list --limit 12 --json name,conclusion,headSha`.

## 4. Architektur-Invarianten (ADR-0000/0002/0003)
> **Gesetz (ADR-0000 §16):** Dendritisch > Konsolidierung > Splitter.
> **I.** Ein Programm = Datei (`NNN-<programm>.nix`), eigener Lifecycle/StateDir/Security.
> **II.** Keine Splitter (`*-options/-systemd/-firewall.nix`); geteilt = `kind: library`.
> **III.** Ausnahme Arr-Trio `53-acquisition/531-core-arrs.nix`; `gate dendritic`.
- **Dezimalrahmen (UPG):** `Port=UID=Primär-GID=ServiceNum×10`; `media` (5000) nur supplementär; Ablagen `2775 root:media`; flach `XX-domain/NNN-dienst.nix`.
- **systemd-first:** journald, timer/tmpfiles/creds/resolved, Socket-Activation, cgroup v2, nftables, oomd, `WatchdogSec`; kein Wrapper.
- **Zero Docker:** keine Container/netns; VPN via `meta skuid`+Policy-Routing; Backends `127.0.0.1`.
- **Fail-closed:** `throw`-Assertions, keine Warnungen. **Secrets:** nur `LoadCredentialEncrypted`/`EnvironmentFile`.
- **Caddy:** global aktiv → inject, sonst `caddy-media`. **Konten:** `medinix` passwordless sudo, kein Root-SSH, TTY-Autologin; Assertion bricht Build.

### 4.1 Host-Grenze (host-agnostischer Flake)

> **Regel:** `mediNix-core` ist der host-agnostische Flake; `mediNix-hosts` ist nur der schmale Parkplatz für unvermeidbare Host-Werte.

- **Flake zuerst:** Jede Funktion, Policy und wiederverwendbare Logik gehört host-agnostisch nach `mediNix-core` – ohne Hostnamen, LAN-IPs, Gerätenamen, Hardware-Pfade, konkrete Tastencodes oder Host-Sonderkonfiguration. Generisch über Optionen/Defaults/Contracts lösen; Kernmodule müssen ohne konkrete Hostwerte evaluieren.
- **Erst zweimal versuchen:** Immer zuerst fragen: „Geht das host-agnostisch im Flake?“ Wenn ja → dort lösen, auch wenn es Optionen oder Abstraktion kostet. Nicht vorschnell auf den Host ausweichen.
- **Host nur wenn wirklich nötig:** Erst wenn es nachweislich nicht host-agnostisch geht, den **minimalen** Wert in `/home/moritz/repos/mediNix-hosts` parken – keine kopierte Fachlogik, keine ganzen Konfigurationsbäume, keine Host-Ordner als zweites Core-Repo.
- **Parkplatz, keine Endstation:** Wiederkehrende Host-Werte oder -Muster werden als generische Option/Library/Modul in `mediNix-core` zurückgeführt; im Host bleibt nur die konkrete Parametrisierung (IPs, Geräte, Keycodes, Hardware-/Standortwerte, Enable-Schalter, Pfade).

## 5. Arbeitsdisziplin
- **Record:** `.agent-state.json` nur bei Invarianten/Sackgassen; ADR → `docs/adr/llm-index.json`; Quelle → `docs/UPSTREAM-SOURCES.md`.
- **Entscheidungs-Gate:** Zielkonflikt/Policy (526 vs. ADR-52, 443-only, PCR) → stoppen, Optionen nennen, warten.
- **Wirksamkeit:** Option braucht Leser; NixOS via `nix eval`, Units via `systemctl show`/`busctl`.
- **Lesen:** gezielt, `grep`/`find` nie über `/`; nach 3 Calls stoppen/fragen.
- **Keine Ausnahmen:** „alle Hosts“ = alle. **Scope-Lock:** nur Aufgabe; Begriffe `docs/TERMINOLOGY.md`/`docs/NIXOS-ANCHORS.md`.
- **Stop-on-First-Miss:** 1 Ping/SSH-Miss → Router-Leases/ARP; max. 3 Calls.
- **Neue `.nix`:** nixmeta-v3-Header (ADR-00); `gate nixmeta`.

## 6. Upstream & Code-Verbot
- **Zuerst:** gepinntes `nixpkgs` (`nix eval`/Option), Noogle, Release/Changelog/Doku; KB-/NotebookLM-Notizen sind kein Beleg.
- **VERBOTEN:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder Binär-DBs externer Projekte lesen/analysieren.
- **ERLAUBT:** NixOS-Optionen, `--help`, Konfigdateien (`.nix`/`.json`/`.conf`/`.xml`), eigener Repo-Code.
- **ESKALATION:** Ohne Option steuerbar? Sofort abbrechen.

## 7. Abschluss
`RECHERCHE-CALLS: n | EXTERN: n`; `git diff --stat`, Doku-Drift (`README.md`, `AGENTS.md`, `*-SERVICE.md`, `meta generate-docs`) bereinigen, Restrisiken nennen; fertig = alle Teilziele belegt, Lücken nennen.
