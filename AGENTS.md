# mediNix-core — AGENTS.md

**Mission:** host-agnostic, reusable NixOS flake — separation of concerns, policy-as-code, SSoT, ports-and-adapters, fail-closed; site/hardware specifics injected outside, never committed.

**Anchors:** `host-agnostic-core` · `separation-of-concerns` · `policy-as-code` · `single-source-of-truth` · `ports-and-adapters` · `fail-closed` · `external-instance-inputs`.
**Extern (nie im Flake):** Keys/Logins, eigene Domains, Hardware-/Board-/Site-Spezifika.

> `map.md`; `SCRATCHBOARD.md`; `CLAUDE.md`/`GEMINI.md` → diese Datei. Budget (Decke, Tausch statt Anhängen): 70 Z./650 W./5850 B. Skill: `docs/agents/02-medinix-core/`. 🚫 Ratsche: `50-foundation/banned-ratchet.json` + `BANNED-TECHNOLOGIES.md`; `gate banned`.

## 1. Projektstruktur

| Ort | Inhalt / Einstieg |
|---|---|
| Root, `flake.nix` | `lib.mkHost`/`mkInstallerSystem`, `installer-img`, Checks; `SCRATCHBOARD.md`, `_MANIFEST.tsv`, `release-policy.json`. |
| `5-medinix-core/` | Dekaden `50`…`59` (je generiertes `AGENTS.md`), `lib/` (framework/Ableitung), `tools/`. |
| `packages/` | `hostctl`, `arr-provision`, `medinix-cli` (`packages/AGENTS.md`). |
| `tools/` | `verify.sh`, `checks/`, `gesetz/`, `tests/`, `gate-policy.json` (`tools/AGENTS.md`). |
| `docs/`, `.agents/`, `.github/` | `gesetz/`, `adr/`, `agents/` (`ISSUE-PROTOCOL.md`), `meta/`; Skills; Workflows `order-lint`/`flake-check`/`installer-image`. |

## 2. Single Source of Truth

- **Manifest-SSOT:** `medinix.manifest.<name>` im Dienstmodul (keine Registry-Datei): `num`, `unitName`, `transport`, `stateMode`, `realization`, `hardeningProfile`, Routing/Auth. Abgeleitetes (`port`, `uid`, `ip`, `stateDir`, Pfade) nicht duplizieren.
- **Formel:** ausschließlich `5-medinix-core/lib/framework.nix` (`deriveIdentity` + `deriveService` + `deriveServices`). Kein `num * 10`/Ziffernlogik außerhalb; Konsumenten lesen `port`, `endpoint`, `udsPath`, `stateDir`. `uds|none` → `port = null`; `stateless` → `stateDir = null`.
- **Datei-Metadaten:** nixmeta-v3-Header; `kind: module|library|tool|data|doc`; nur `module` trägt `num`. Helfer `5-medinix-core/lib/`, Werkzeuge `5-medinix-core/tools/`.
- **Doku/Policy:** `docs/gesetz/` normativ; ADRs → `docs/adr/llm-index.json`; Quellen → `docs/UPSTREAM-SOURCES.md`; `map.md`, `_MANIFEST.tsv`, Ordner-`AGENTS.md` sind generierte Spiegel.

## 3. Gestaltungsregeln

- **Dendritisch:** Ein Programm = eine Datei (`NNN-<programm>.nix`), eigener Lifecycle/StateDir/Security; keine Splitter (`*-options/-systemd/-firewall.nix`), geteilt = `kind: library`; Ausnahmen `53-ingestion/{531-core-arrs,534-extended-arrs}.nix`.
- **UPG:** `Port = UID = Primär-GID = num × 10` (nur TCP); `media` (GID 5000) nur supplementär; Ablagen `2775 root:media`; flach `XX-domain/NNN-dienst.nix`.
- **Host-Grenze (ports-and-adapters):** Core strikt host-agnostisch: keine Hostnamen, LAN-IPs, Domains, Hardware-/Gerätepfade, Credentials; Instanzwerte über Host-Optionen/Adapter aus `mediNix-hosts` (`lib.mkHost`/`mkInstallerSystem`). Tests nur mit Dummy-Werten (`example.invalid`).
- **systemd-first & Zero Docker:** journald, timer/tmpfiles/creds/resolved, Socket-Activation, nftables, oomd, `WatchdogSec`; keine Container/netns; VPN via `meta skuid` + Policy-Routing; Backends `127.0.0.1`.
- **Fail-closed:** `throw`/Assertions statt Warnungen; fehlender Pflicht-Instanzwert bricht die Eval. Secrets nur `LoadCredentialEncrypted`/`EnvironmentFile`. Caddy: global aktiv → inject, sonst `caddy-media`. Konten: `medinix` sudo-frei, kein Root-SSH, TTY-Autologin; Assertion bricht.
- **Policy-Konflikt:** stoppen, Optionen nennen, warten. Optionen brauchen einen Leser (`nix eval`, `systemctl show`/`busctl`).

## 4. Verifikation & Arbeit

- **Session-Start:** `git fetch origin --prune`; main-SHA, offene PRs, Dirty-Tree melden; Abweichung → stoppen, nichts überschreiben.
- **Grenzen:** Always lesen/messen/Negativtest. Ask first: Merge, Branch löschen, Host/Remote, Push. Never: Secrets lesen, `--no-verify`, Gate schwächen, generierte Spiegel (`map.md`, `_MANIFEST.tsv`, Ordner-`AGENTS.md`) hand-editieren — Generator laufen lassen.
- **Leiter:** `bash tools/verify.sh --fast|--eval|--full`; Builds/VM nur bei Bedarf (`nix flake check`, kein `--impure`). Rotes Gate: Ursache beheben, nie umgehen. Einzeltest: `python3 -B tools/tests/test_<name>.py` / `tools/medinix-cli.py gate <name>`. CI: `gh run list --limit 12`.
- **Gates:** nixfmt, statix, deadnix, `gate banned/manifest/sources/adrs/corridor/idioms/dendritic/nixmeta`, `negative-*`/`mediNix-*`; Neue Prüfregel braucht Negativtest; Rename hält Referenz-`drvPath`.
- **Upstream:** Gepinntes `nixpkgs` (`nix eval`/Option), Noogle, Release-Doku. **VERBOTEN:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder Binär-DBs lesen/analysieren. **ERLAUBT:** NixOS-Optionen, `--help`, Konfigdateien, eigener Code; sonst abbrechen.
- **Lokal-First:** Remote/Push nur mit Freigabe. Release-Tag `YY.MM.DD`, SSOT `release-policy.json`.
- **Disziplin:** Gezielt lesen, nie `/` scannen; nach 3 Fehlversuchen fragen. Scope nur Aufgabe; „alle Hosts“=alle. Neue `.nix`: sofort `git add` (Flake sieht Untracked nicht) + nixmeta-Header (`gate nixmeta`). ADR→`docs/adr/llm-index.json`; Quelle→`docs/UPSTREAM-SOURCES.md`; Doku-Drift mitfixen; Issues nur per `docs/agents/ISSUE-PROTOCOL.md`.
- **Entscheidungen:** `docs/agents/entscheidungsregeln.json` (E1–E5, Register).
- **Nur main:** `main` in `/home/moritz/repos/mediNix-core`, sync mit `origin/main`; keine Branches/Worktrees.
- **Abschluss = Beleg:** Datei:Zeile/Commit/PR, Testzahlen, CI-Link, Reste ausgegliedert; ohne Beleg kein Schließen. `RECHERCHE-CALLS: n | EXTERN: n`. Diese Datei ändern: frische Session, 3 Probes; Zeile streichen, sobald Gate sie erzwingt.
