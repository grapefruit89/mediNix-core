# mediNix-core — AGENTS.md (Verhalten & Invarianten)

> **Navigation:** Inventar, Matrix und O(1)-Einstieg in `map.md`. Diese Datei ist
> die Verfassungsquelle; `CLAUDE.md` und `GEMINI.md` sind relative Symlinks.
> Budget: ≤ 70 Z. / ≤ 500 W. / ≤ 4000 B. (Gate `cockpit`).

## 1. Reine lokale Entwicklung (absolut)
- **Kein Remote:** Zugriff auf Q958 oder externe Hosts ist verboten (kein SSH/rsync/ping).
  Builds, `nix flake check`, Tests und AST-Checks laufen ausschließlich lokal.
- Kein `--impure`, keine unreinen Quellen. Kein Push/Deploy ohne Freigabe.

## 2. Single Source of Truth für Arbeit
- **Scratchboard-Pflicht (R0):** Befunde immer zuerst in `docs/meta/SCRATCHBOARD.md` erfassen – kein ungefragtes Direkt-Patching.
- **Offene Arbeit lebt in `docs/archive/todo/tasks.json` (SSoT).**
- Befunde als Task erfassen (`id`, `title`, `kind`, `status`, `priority`, `effort`, `wave`, `source.ref` + `why`/`steps_open`), danach `medinix-cli.py gate tasks`.
- Aufgaben abrufen via `medinix` CLI oder direkt in `docs/archive/todo/tasks.json`.
- Ideen/Erweiterungen gehören ins Feld `why` — nie spekulativ in den Code.

## 3. Verifikations-Leiter (vor jedem Commit)
- Standard: `bash tools/verify.sh` — nixfmt, Eval von `mediNix-stack-eval` + `mediNix-example-q958`, 17 Gates; ~5–8 s.
- `--full` = kompletter `nix flake check` mit Builds/VM-Tests; nur bei flake-/Paket-Änderungen oder auf Zuruf. `--rebuild` im Alltag tabu.
- Rotes Gate = Ursache beheben, nie umgehen.
- CI-Beweis: `gh run list --limit 12 --json name,conclusion,headSha`.

## 4. Architektur-Invarianten (ADR-0000/0002/0003 — nicht verhandelbar)
> **ARCHITEKTUR-GESETZ — ADR-0000 §16:** **Dendritisch > Konsolidierung > Splitterdateien.**
> **I.** Ein Programm = eine Datei (`NNN-<programm>.nix`), keine Sammeldatei für Dienste
> mit eigenem Lebenszyklus, StateDir oder Security-Profil.
> **II.** Keine Splitter (`*-options.nix`, `*-systemd.nix`, `*-firewall.nix`); geteilte
> Mechanik ist eine `kind: library`-Datei.
> **III.** Ausnahme: das Arr-Kern-Trio in `53-acquisition/531-core-arrs.nix`.
> Gate: `medinix-cli.py gate dendritic`.
- **Dezimalrahmen (UPG):** `Port = UID = Primär-GID = ServiceNum × 10`. Gruppe `media`
  (GID 5000) nur supplementär (`extraGroups`), nie Primärgruppe. Geteilte Ablagen:
  `2775 root:media` (SetGID). Flache Struktur: `XX-domain/NNN-dienst.nix`.
- **systemd-first:** journald, systemd.timer/-tmpfiles/-creds/-resolved, Socket-Activation,
  cgroup v2, nftables, oomd, `WatchdogSec`. Kein Wrapper, wo systemd reicht.
- **Zero Docker:** keine Container-Engine, kein `netns`. VPN-Confinement über
  `meta skuid` + Policy-Routing. Backends binden strikt an `127.0.0.1`.
- **Fail-closed:** Assertions brechen Build ab (`throw`), nie stille Warnungen.
- **Keine Inline-Secrets:** nur `LoadCredentialEncrypted` oder `EnvironmentFile`.
- **Chameleon Caddy:** globales Caddy aktiv → inject; sonst dedizierter `caddy-media`.
- **Zugangsmodell:** Hauptbenutzer strikt `medinix` — passwordless sudo, kein Root-SSH,
  TTY-Autologin. Konten-Assertion bricht Build ohne Konto ab (kein Lockout).

## 5. Arbeitsdisziplin
- **Pre-Check:** `.agent-state.json` und `docs/adr/llm-index.json` lesen.
  **Post-Record:** Fix/Refactor in `.agent-state.json` und `docs/UPSTREAM-SOURCES.md`.
- **Deklariert ≠ wirkt:** jede Option braucht einen Leser.
- **Maschinenlesbar:** NixOS-Optionen via `nix eval`, Units via `systemctl show`/`busctl` prüfen.
- **Finden statt Suchen:** bekannten Pfad gezielt lesen; `grep`/`find` nie ungerichtet über `/`.
  Nach 3 Calls ohne Ergebnis: stoppen und fragen.
- **Etablierte Begriffe:** Semantic Anchors aus `docs/TERMINOLOGY.md` / `docs/NIXOS-ANCHORS.md`.
- **Neue `.nix`-Dateien:** nixmeta-v3-Header (ADR-00); `medinix-cli.py gate nixmeta` erzwingt ihn.

## 6. Abschluss
- Antwort nennt am Ende: `RECHERCHE-CALLS: n | EXTERN: n`.
- Ein Auftrag ist fertig, wenn jedes Teilziel einzeln belegt ist — Teillücken nennen.
