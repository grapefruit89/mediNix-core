# tools/ — Prüf- und Hilfswerkzeuge

Ein CLI, Fachmodule unter `tools/checks/` (inkl. zentraler Verbotsratsche), eine Policy, zwei Shell-Einstiege. Kein Bytecode im Repo:
`PYTHONDONTWRITEBYTECODE=1` (flake devShell), Shebangs mit `python3 -B`,
`__pycache__/` und `*.pyc` in `.gitignore`.

## Einstiege

| Datei | Rolle |
|---|---|
| [`medinix`](medinix) | Dünner Wrapper auf `medinix-cli.py`; neuer Haupteingang `medinix check --list` (Arbeitspaket 1: lesende Prüfplanung) |
| [`medinix-cli.py`](medinix-cli.py) | **Das CLI**: `check`, `gate`, `meta`, `audit`, `bundle` (alle mit `--json` außer `bundle`) |
| [`verify.sh`](verify.sh) | Die lokale Leiter (`--fast`, `--eval`, `--full`, `--secrets-only`) |
| [`setup-dev.sh`](setup-dev.sh) | Einmal-Einrichtung nach dem Clone: `--hooks`, `--skills`, `--dry-run` |

```bash
tools/medinix check --list                           # Werkzeugkasten: Profile/Gruppen/Checks
tools/medinix check full --list --json               # lesbarer Full-Prüfplan
python3 -B tools/medinix-cli.py gate                 # alle 17 Python-Checks
python3 -B tools/medinix-cli.py gate nixmeta --json  # einzeln, maschinenlesbar
python3 -B tools/medinix-cli.py meta generate-docs
python3 -B tools/medinix-cli.py audit --json         # Gate + Inventar + Cache-Zähler
bash tools/verify.sh                                 # volle Leiter inkl. nix flake check
```

Die zentrale Check-Registry liegt unter [`gate/registry.json`](gate/registry.json);
Übersicht und Bestandsmatrix: [`../docs/GATE-TOOLBOX.md`](../docs/GATE-TOOLBOX.md)
und [`../docs/gate-inventory.md`](../docs/gate-inventory.md). Arbeitspaket 1 ist
ausschließlich lesend; die Ausführung über `medinix check <profil>` folgt in
Arbeitspaket 2.

## Die fünf Fachmodule (`tools/checks/`)

| Modul | Prüfungen | Frühere Dateien |
|---|---|---|
| [`nixmeta.py`](checks/nixmeta.py) | `nixmeta`, `dendritic` | `nixmeta_check.py`, `check_dendritic.py` |
| [`graph.py`](checks/graph.py) | `docs` (generate/check), `manifest`, `adrs`, `links` | `medinix-cli.py meta`, `check_manifest_edge.py`, `check_adrs.py`, `check_markdown_links.py` |
| [`security.py`](checks/security.py) | `banned`, `corridor`, `polling`, `systemd`, `idioms` | `check_banned_technologies.py`, `check_no_polling.py`, `check_systemd_security.py`, `nixos_idiom_audit.py` |
| [`banned_ratchet.py`](checks/banned_ratchet.py) + [`banned-ratchet-eval.nix`](checks/banned-ratchet-eval.nix) | 1-SSoT-Policy, Append-only-Lock, Doc-Sync, Python-/Nix-Paritaet | `banned-ratchet.json` + `BANNED_TECHNOLOGIES.md` |
| [`governance.py`](checks/governance.py) | `skills`, `tasks`, `sources`, `nixmap`, `anchors`, `cockpit` | `check_skills.py`, `check_tasks.py`, `check_sources.py`, `check_corridor.py`, `check-nixmap.py`, `check_nixos_anchors.py`, `check_ai_cockpit.py` |
| [`context.py`](checks/context.py) | `bundle`, `tree` | `llm-bundle.py`, `llm-tree.py` |

Jeder Check läuft als eigener Prozess (`python3 -B tools/checks/<modul>.py <check>`),
damit Exit-Codes und `sys.exit`-Pfade unverändert bleiben. Laufzeit-Ablagen
(SQLite, Logs) liegen unter `$XDG_RUNTIME_DIR/medinix` oder `/tmp/medinix`,
**nicht** im Repo.

## Gate-Policy (eine Datei)

[`gate-policy.json`](gate-policy.json) ist die **einzige** Konfigurationsquelle
der Checks. Keine Sub-KiB-Textdateien mehr; die Schlüssel:

| Schlüssel | Gelesen von | Inhalt |
|---|---|---|
| `systemd_security` | `security` (`systemd`) | 5 Profile (`script`, `python`, `dotnet`, `network`, `dotnet-gpu`) mit `max_allowed` |
| `banned_allowlist` | `security` (`banned`) | Register-Dateien, die gebannte Technologien nur dokumentieren (derzeit leer) |
| `sources_backlog` | `governance` (`sources`) | Ratsche: 4 Dienste ohne `sources.upstream`/`repo` |
| `corridor_allowlist` | `security` (`corridor`) | 8 Muster-Ausnahmen (media-Primärgruppe, DynamicUser) |
| `manifest_edge_allowlist` | `graph` (`manifest`) | `caddy`, `oauth2-proxy` (bewusst ohne Manifest-Key) |
| `adr_refs_allowlist` | `graph` (`adrs`) | Alt-Verweise (leer) |
| `nixmeta_baseline` | `nixmeta` | Header-Ratsche (leer) |
| `mcp_servers` | `governance` (`skills`) | 8 erlaubte MCP-Server |
| `skills_exclude` | `setup-dev.sh --skills` | 9 Projekt-Skills ohne Symlink |

Ratsche-Schreiben: `medinix-cli.py gate <check> --write-baseline` aktualisiert
den jeweiligen Schlüssel, ohne die anderen anzutasten.

## Host-Werkzeuge (nicht hier)

Alles, was auf dem Q958 läuft oder ihn anspricht, wird ueber `lib.mkHostTooling`
bereitgestellt und im Host-Repo per `nix run .#{deploy,secrets,diag,control}`
aufgerufen.
