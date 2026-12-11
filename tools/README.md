# tools/ — Prüf- und Hilfswerkzeuge

Ein CLI, fünf Fachmodule, zwei Shell-Einstiege. Kein Bytecode im Repo:
`PYTHONDONTWRITEBYTECODE=1` (flake devShell), Shebangs mit `python3 -B`,
`__pycache__/` und `*.pyc` in `.gitignore`.

## Einstiege

| Datei | Rolle |
|---|---|
| [`medinix-cli.py`](medinix-cli.py) | **Das CLI**: `gate`, `meta`, `audit`, `bundle` (alle mit `--json` außer `bundle`) |
| [`verify.sh`](verify.sh) | Die lokale Leiter (20 Prüfungen); `--fast`, `--secrets-only` |
| [`setup-dev.sh`](setup-dev.sh) | Einmal-Einrichtung nach dem Clone: `--hooks`, `--skills`, `--dry-run` |
| [`medinix-meta.py`](medinix-meta.py) | Kompatibilitäts-Einstieg → `medinix-cli.py meta` (keine eigene Logik) |
| [`agent-state-edit.py`](agent-state-edit.py) | Einmal-Editor für `.agent-state.json` (von einem Skill-Dokument referenziert) |

```bash
python3 -B tools/medinix-cli.py gate                 # alle 17 Python-Checks
python3 -B tools/medinix-cli.py gate nixmeta --json  # einzeln, maschinenlesbar
python3 -B tools/medinix-cli.py meta generate-docs
python3 -B tools/medinix-cli.py audit --json         # Gate + Inventar + Cache-Zähler
bash tools/verify.sh                                 # volle Leiter inkl. nix flake check
```

## Die fünf Fachmodule (`tools/checks/`)

| Modul | Prüfungen | Frühere Dateien |
|---|---|---|
| [`nixmeta.py`](checks/nixmeta.py) | `nixmeta`, `dendritic` | `nixmeta_check.py`, `check_dendritic.py` |
| [`graph.py`](checks/graph.py) | `docs` (generate/check), `manifest`, `adrs`, `links` | `medinix-meta.py`, `check_manifest_edge.py`, `check_adrs.py`, `check_markdown_links.py` |
| [`security.py`](checks/security.py) | `banned`, `polling`, `systemd`, `idioms` | `check_banned_technologies.py`, `check_no_polling.py`, `check_systemd_security.py`, `nixos_idiom_audit.py` |
| [`governance.py`](checks/governance.py) | `skills`, `tasks`, `sources`, `corridor`, `nixmap`, `anchors`, `cockpit` | `check_skills.py`, `check_tasks.py`, `check_sources.py`, `check_corridor.py`, `check-nixmap.py`, `check_nixos_anchors.py`, `check_ai_cockpit.py` |
| [`context.py`](checks/context.py) | `bundle`, `tree` | `llm-bundle.py`, `llm-tree.py` |

Jeder Check läuft als eigener Prozess (`python3 -B tools/checks/<modul>.py <check>`),
damit Exit-Codes und `sys.exit`-Pfade unverändert bleiben. Laufzeit-Ablagen
(SQLite, Logs) liegen unter `$XDG_RUNTIME_DIR/medinix` oder `/tmp/medinix`,
**nicht** im Repo.

## Baselines und Ausnahmen

Diese Dateien sind Daten, keine Programme — sie werden von den Checks gelesen:

| Datei | Gelesen von | Bedeutung |
|---|---|---|
| `nixmeta-baseline.txt` | `nixmeta` | Ratsche: Dateien ohne vollständigen Header (nur schrumpfend) |
| `sources-baseline.txt` | `sources` | Ratsche: Dienste ohne `sources.upstream`/`repo` |
| `adr-refs-allowlist.txt` | `adrs` | Alt-Verweise aus Modul-Headern auf ADR-IDs |
| `banned-allowlist.txt` | `banned` | Register-Dateien, die gebannte Technologien nur dokumentieren |
| `corridor-allowlist.txt` | `corridor` | Muster-Ausnahmen (DynamicUser, Group=media, …) |
| `manifest-edge-allowlist.txt` | `manifest` | Dienste mit Port ohne Manifest-Eintrag |
| `systemd-security-baseline.json` | `systemd` | Erwartete Härtungs-Scores je Unit |
| `skills-exclude.txt` | `setup-dev.sh --skills` | Projekt-Skills, die nicht verlinkt werden |
| `mcp-servers.txt` | `skills` | MCP-Deklarationen der Skill-Ordner |

## Host-Werkzeuge (nicht hier)

Alles, was auf dem Q958 läuft oder ihn anspricht, liegt in
[`../send-to-host/`](../send-to-host/README.md): `deploy.py`, `secrets.sh`,
`host-diag.sh` (`uid-check`, `uid-apply`, `vpn-leak-test`).
