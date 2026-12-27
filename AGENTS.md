# mediNix-core — AGENTS.md

**Mission (north star):** evolve `medinix` into a strictly host-agnostic, reusable NixOS flake — fusing separation of concerns, policy-as-code, single source of truth, ports-and-adapters, and fail-closed boundaries — so the direction is unmistakable from sentence one: the flake owns reusable architecture, identities, and contracts; everything site- or hardware-specific is injected from outside, never committed or hard-coded.

**Anchors:** `host-agnostic-core` · `separation-of-concerns` · `policy-as-code` · `single-source-of-truth` · `ports-and-adapters` · `fail-closed` · `external-instance-inputs`.
**Extern (nie im Flake):** Keys/Logins, eigene Domains, Hardware-/Board-/Site-Spezifika.

> `map.md`; `SCRATCHBOARD.md`; `CLAUDE.md`/`GEMINI.md` → diese Datei. Budget: 70 Z./650 W./6000 B. Skill (nur hier): `docs/agents/02-medinix-core/medinix-core/SKILL.md`. 🚫 Ratsche (1-SSoT): `5-medinix-core/50-foundation/banned-ratchet.json` + `BANNED-TECHNOLOGIES.md`; `592`/`gate banned`.

## 1. Projektstruktur

| Ort | Inhalt / Einstieg |
|---|---|
| `flake.nix`, `default.nix` | Outputs: `lib.mkHost`/`mkInstallerSystem`, `installer-img`, Checks. |
| `5-medinix-core/` | Core-Dekaden `50-foundation` … `59-guardrails`; Einstieg `5-medinix-core/AGENTS.md`, je Dekade generiertes `AGENTS.md`. |
| `5-medinix-core/lib/` | Bibliotheken ohne Dienstnummer: `framework.nix` (Registry/Ableitung), `service-contract`/`factory`, `gpu.nix`. |
| `5-medinix-core/tools/` | Core-integrierte Werkzeuge und Prüfskripte (eigenes `AGENTS.md`). |
| `packages/` | Host-unabhängige Pakete: `hostctl` (USB/Installer), `arr-provision`, `medinix-cli`; Einstieg `packages/AGENTS.md`. |
| `tools/` | `verify.sh` (Leiter), `checks/` (Gates), `gesetz/` (Prüfer), `tests/`, `gate-policy.json`; Einstieg `tools/AGENTS.md`. |
| `docs/` | `gesetz/`, `adr/`+`llm-index.json`, `agents/` (Skills, `ISSUE-PROTOCOL.md`), `meta/` (SCRATCHBOARD/ROADMAP), `RELEASE-POLICY.md`; `archive/todo/tasks.json` = offene Arbeit; Einstieg `docs/AGENTS.md`. |
| `.agents/skills/` | Projektlokale Skills (`medinix-core` nur hier); `skills-lock.json`. |
| `.github/workflows/` | `order-lint`, `flake-check`, `installer-image`. |
| Root | `SCRATCHBOARD.md`, `_MANIFEST.tsv`, `release-policy.json` (Release-SSoT). |

## 2. Single Source of Truth

- **Manifest-SSOT:** `medinix.manifest.<name>` im Dienstmodul (keine Registry-Datei): `num`, `unitName`, `transport`, `stateMode`, `realization`, `hardeningProfile`, Routing/Auth. Abgeleitetes (`port`, `uid`, `ip`, `stateDir`, Pfade) nicht duplizieren.
- **Formel:** ausschließlich `5-medinix-core/lib/framework.nix` (`deriveIdentity` + `deriveService` + `deriveServices`). Kein `num * 10`/Ziffernlogik außerhalb; Konsumenten lesen `port`, `endpoint`, `udsPath`, `stateDir`. `uds|none` → `port = null`; `stateless` → `stateDir = null`.
- **Datei-Metadaten:** nixmeta-v3-Header; `kind: module|library|tool|data|doc`; nur `module` trägt `num`. Helfer `5-medinix-core/lib/`, Werkzeuge `5-medinix-core/tools/`.
- **Doku/Policy:** `docs/gesetz/` normativ; ADRs → `docs/adr/llm-index.json`; Quellen → `docs/UPSTREAM-SOURCES.md`; `map.md`, `_MANIFEST.tsv`, Ordner-`AGENTS.md` sind generierte Spiegel.

## 3. Gestaltungsregeln

- **Dendritisch:** Ein Programm = eine Datei (`NNN-<programm>.nix`), eigener Lifecycle/StateDir/Security; keine Splitter (`*-options/-systemd/-firewall.nix`), geteilt = `kind: library`; Ausnahme `53-ingestion/531-core-arrs.nix`.
- **UPG:** `Port = UID = Primär-GID = num × 10` (nur TCP); `media` (GID 5000) nur supplementär; Ablagen `2775 root:media`; flach `XX-domain/NNN-dienst.nix`.
- **Host-Grenze (ports-and-adapters):** Core strikt host-agnostisch: keine Hostnamen, LAN-IPs, Domains, Hardware-/Gerätepfade, Credentials; Instanzwerte über Host-Optionen/Adapter aus `mediNix-hosts` (`lib.mkHost`/`mkInstallerSystem`). Tests nur mit Dummy-Werten (`example.invalid`).
- **systemd-first & Zero Docker:** journald, timer/tmpfiles/creds/resolved, Socket-Activation, nftables, oomd, `WatchdogSec`; keine Container/netns; VPN via `meta skuid` + Policy-Routing; Backends `127.0.0.1`.
- **Fail-closed:** `throw`/Assertions statt Warnungen; fehlender Pflicht-Instanzwert bricht die Eval. Secrets nur `LoadCredentialEncrypted`/`EnvironmentFile`. Caddy: global aktiv → inject, sonst `caddy-media`. Konten: `medinix` sudo-frei, kein Root-SSH, TTY-Autologin; Assertion bricht.
- **Policy-Konflikt:** stoppen, Optionen nennen, warten. Optionen brauchen einen Leser (`nix eval`, `systemctl show`/`busctl`).

## 4. Verifikation & Arbeit

- **Leiter:** `bash tools/verify.sh --fast` (Format/Gates), `--eval` (+stack-eval), `--full` (no-build); Builds/VM nur bei Bedarf: `nix flake check`; kein `--impure`. Rotes Gate: Ursache beheben, nie umgehen. CI: `gh run list --limit 12`.
- **Gates:** nixfmt, statix, deadnix, `gate banned/manifest/sources/adrs/corridor/idioms/dendritic/nixmeta`, `negative-*`/`mediNix-*`; Neue Prüfregel braucht Negativtest; Rename hält Referenz-`drvPath`.
- **Upstream:** Gepinntes `nixpkgs` (`nix eval`/Option), Noogle, Release-Doku. **VERBOTEN:** Upstream-Quellcode (C/C++/C#/JS/TS/QML) oder Binär-DBs lesen/analysieren. **ERLAUBT:** NixOS-Optionen, `--help`, Konfigdateien, eigener Code; sonst abbrechen.
- **Lokal-First:** Remote (`ssh`/`ping`/`nixos-rebuild`) und Push nur mit Freigabe. Releases: Tag `YY.MM.DD`, SSOT `release-policy.json`, Notes-Template `.github/RELEASE_NOTES_TEMPLATE.md`.
- **Disziplin:** Gezielt lesen, nie `/` scannen; nach 3 Fehlversuchen fragen. Scope nur Aufgabe; „alle Hosts“=alle. Neue `.nix`: nixmeta-Header (`gate nixmeta`). ADR→`docs/adr/llm-index.json`; Quelle→`docs/UPSTREAM-SOURCES.md`; Doku-Drift (`README.md`, `AGENTS.md`, `*-SERVICE.md`, `meta`, Ordner-`AGENTS.md`) mitfixen; Issues nur per `docs/agents/ISSUE-PROTOCOL.md`.
- **Entscheidungen:** `docs/agents/entscheidungsregeln.json` (E1–E5 + Register, einzige Quelle): aus Gesetz/Profil/ADRs ableiten, Zulässiges nach Tragfähigkeit selbst entscheiden und begründen, Luigi nur bei neuen Kosten, neuem Datenabfluss, Unumkehrbarkeit, fehlenden Fakten oder Regelwiderspruch fragen, Fragen gebündelt.
- **Abschluss:** `RECHERCHE-CALLS: n | EXTERN: n`; `git diff --stat`; Restrisiken nennen.
