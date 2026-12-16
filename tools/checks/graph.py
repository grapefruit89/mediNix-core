#!/usr/bin/env -S python3 -B
# tool: graph
# role: gate
# entry: python3 -B tools/checks/graph.py
"""tools/checks/graph.py — Metadaten-Graph: Doku-Generierung, Manifest-Kanten, ADRs, Markdown-Links.

Die Pruefungen sind unveraendert aus den frueheren Einzelwerkzeugen uebernommen
(medinix-meta.py, check_manifest_edge.py, check_adrs.py, check_markdown_links.py); nur der Einstieg ist gebuendelt. Jede Funktion laeuft als eigener
Prozess (``python3 -B tools/checks/graph.py <check>``), damit Exit-Codes und
``sys.exit``-Pfade exakt erhalten bleiben.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

_THIS_FILE = Path(__file__).resolve()


POLICY_FILE = _THIS_FILE.parents[2] / "tools" / "gate-policy.json"


def _policy(key, default):
    """Liest einen Schluessel aus tools/gate-policy.json (einzige Konfigquelle)."""
    try:
        data = json.loads(POLICY_FILE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default
    return data.get(key, default)


def _write_policy(key, value):
    """Schreibt genau einen Schluessel zurueck; andere bleiben unberuehrt."""
    data = {}
    if POLICY_FILE.is_file():
        data = json.loads(POLICY_FILE.read_text(encoding="utf-8"))
    data[key] = value
    POLICY_FILE.write_text(
        json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )


def _runtime_dir() -> Path:
    """Laufzeit-Ablage ausserhalb des Repos (DB, Logs, Caches)."""
    import os

    base = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
    target = base / "medinix"
    target.mkdir(parents=True, exist_ok=True)
    return target


def _with_argv(name, argv, fn):
    """Setzt sys.argv fuer argparse-basierte Checks und stellt es danach zurueck."""
    old = sys.argv
    sys.argv = [name] + list(argv or [])
    try:
        return fn()
    finally:
        sys.argv = old


def run_docs(argv=None):
    import sys
    import json
    import sqlite3
    import os
    import re
    import argparse
    import logging
    import glob
    from pathlib import Path

    # --- GLOBAL SETTINGS ---
    SCRIPT_DIR = _THIS_FILE.parents[1]  # tools/ — repo_root = SCRIPT_DIR.parent
    # Dekadenordner liegen seit 2026-12-11 unter 5-medinix-core/ (ADR-0000
    # Art. 4 Abs. 4). Metadaten bleiben modul-relativ; nur die Pfadaufloesung
    # auf der Platte braucht den Praefix.
    DECADES_DIR = "5-medinix-core"
    _RUNTIME = _runtime_dir()
    DB_PATH = _RUNTIME / "second-brain.sqlite"
    LOG_FILE = _RUNTIME / "mcp_server.log"

    # --- LOGGING SETUP ---
    def setup_logger(is_mcp=False):
        logger = logging.getLogger("medinix-meta")
        logger.setLevel(logging.INFO)
        logger.handlers = []

        # Always log to file
        file_handler = logging.FileHandler(LOG_FILE)
        file_handler.setFormatter(logging.Formatter("%(asctime)s [%(levelname)s] %(message)s"))
        logger.addHandler(file_handler)

        # If MCP, print to stderr. If CLI, print to stdout.
        stream_handler = logging.StreamHandler(sys.stderr if is_mcp else sys.stdout)
        stream_handler.setFormatter(logging.Formatter("%(message)s"))
        logger.addHandler(stream_handler)

        return logger

    logger = logging.getLogger("medinix-meta")

    # --- UTILS ---
    def parse_yaml_array(val):
        if not val: return []
        val = str(val).strip()
        if val.startswith('[') and val.endswith(']'):
            return re.findall(r'"([^"]+)"', val)
        return []

    def get_nix_files(repo_root):
        # Returns all .nix files excluding some directories
        files = []
        for root, _, filenames in os.walk(repo_root):
            if '.gemini' in root or '.git' in root or 'second-brain' in root or 'docs/audit' in root or 'docs/archive' in root:
                continue
            for f in filenames:
                if f.endswith('.nix') and f not in ['default.nix', 'flake.nix']:
                    files.append(Path(root) / f)
        return files

    def extract_metadata(file_path):
        try:
            with open(file_path, "r", encoding="utf-8") as f:
                content = f.read()
        except Exception as e:
            return None, None

        match = re.search(r'^(?:#\s*)?---\s*\n(.*?)\n(?:#\s*)?---\s*\n', content, re.MULTILINE | re.DOTALL)
        if not match:
            return None, content

        header = match.group(1)
        metadata = {}
        for line in header.split('\n'):
            line = line.lstrip('#').strip()
            if ':' in line and not line.startswith(' '):
                k, v = line.split(':', 1)
                metadata[k.strip()] = v.strip().strip('"').strip("'")

        return metadata, content

    # --- CLI: BUILD BRAIN ---
    def build_brain():
        logger.info(f"Building Second Brain SQLite DB at {DB_PATH}")
        if DB_PATH.exists():
            DB_PATH.unlink()

        conn = sqlite3.connect(DB_PATH)
        cur = conn.cursor()

        cur.execute('''CREATE TABLE modules (id TEXT PRIMARY KEY, file_path TEXT, title TEXT, domain TEXT, folder TEXT, status TEXT, raw_metadata TEXT)''')
        cur.execute('''CREATE TABLE edges (source_id TEXT, target_id TEXT, relation_type TEXT, FOREIGN KEY(source_id) REFERENCES modules(id))''')
        cur.execute('''CREATE VIRTUAL TABLE fts_index USING fts5(id UNINDEXED, title, content)''')

        repo_root = SCRIPT_DIR.parent
        files = get_nix_files(repo_root)
        # Also add markdown files
        for root, _, filenames in os.walk(repo_root):
            if '.git' in root or '.gemini' in root or 'docs/audit' in root or 'docs/archive' in root: continue
            for f in filenames:
                if f.endswith('.md'): files.append(Path(root) / f)

        for file_path in files:
            meta, content = extract_metadata(file_path)
            if not meta: continue

            mod_id = meta.get("id", file_path.stem)
            title = meta.get("title", mod_id)

            cur.execute('INSERT OR REPLACE INTO modules (id, file_path, title, domain, folder, status, raw_metadata) VALUES (?, ?, ?, ?, ?, ?, ?)',
                        (mod_id, str(file_path.relative_to(repo_root)), title, meta.get("domain", ""), meta.get("folder", ""), meta.get("status", "unknown"), json.dumps(meta)))

            cur.execute('INSERT INTO fts_index (id, title, content) VALUES (?, ?, ?)', (mod_id, title, content))

            for req in parse_yaml_array(meta.get("requires", "")):
                cur.execute('INSERT INTO edges (source_id, target_id, relation_type) VALUES (?, ?, ?)', (mod_id, req, "requires"))
            for prov in parse_yaml_array(meta.get("provides", "")):
                cur.execute('INSERT INTO edges (source_id, target_id, relation_type) VALUES (?, ?, ?)', (mod_id, prov, "provides"))

        conn.commit()
        conn.close()
        logger.info("Second Brain erfolgreich gebaut!")

    # --- CLI: CHECK & GRAPH ---
    def check_metadata():
        logger.info("Starte Metadaten- & Graph-Check...")
        repo_root = SCRIPT_DIR.parent
        files = get_nix_files(repo_root)

        errors = 0
        all_provides = set()
        all_requires = [] # list of tuples: (module_id, req_name, file_path)

        for file_path in files:
            meta, _ = extract_metadata(file_path)
            if not meta:
                logger.warning(f"[FEHLT] Kein Header in {file_path.relative_to(repo_root)}")
                errors += 1
                continue

            basename = file_path.stem
            mod_id = meta.get("id", "")

            # Check ID
            if mod_id != basename and not mod_id.endswith("-default"):
                logger.error(f"[ID-MISMATCH] {file_path.relative_to(repo_root)}: Dateiname ist '{basename}', aber ID ist '{mod_id}'")
                errors += 1

            # Collect graph info
            mod_provides = parse_yaml_array(meta.get("provides", ""))
            for p in mod_provides: all_provides.add(p)

            mod_requires = parse_yaml_array(meta.get("requires", ""))
            for r in mod_requires: all_requires.append((mod_id, r, file_path))

            # Core modules act as implicit providers for certain things
            all_provides.add(mod_id)

        # Analyze Graph
        logger.info("Validiere Dependency-Graphen...")
        for mod_id, req, file_path in all_requires:
            if req not in all_provides and not req.startswith("options."):
                logger.error(f"[GRAPH-DEADLINK] {file_path.relative_to(repo_root)} benötigt '{req}', aber niemand bietet es an (provides)!")
                errors += 1

        if errors > 0:
            logger.error(f"\n[X] {errors} Fehler gefunden. Build sollte abbrechen!")
            sys.exit(1)
        else:
            logger.info("\n[OK] Alle Metadaten und Graphen sind konsistent!")

    # --- CLI: REPAIR ---
    def repair_metadata():
        logger.info("Starte sanfte Reparatur (nur YAML-Einrckungen)...")
        repo_root = SCRIPT_DIR.parent
        files = get_nix_files(repo_root)

        fixed = 0
        for file_path in files:
            with open(file_path, "r", encoding="utf-8") as f:
                content = f.read()

            match = re.search(r'^(?:#\s*)?---\s*\n(.*?)\n(?:#\s*)?---\s*\n', content, re.MULTILINE | re.DOTALL)
            if not match: continue

            header = match.group(1)
            new_header = []
            needs_fix = False

            for line in header.split('\n'):
                if line.strip() == "":
                    new_header.append("#")
                    needs_fix = True
                elif not line.startswith('# '):
                    clean = line.lstrip('#').strip()
                    new_header.append(f"# {clean}")
                    needs_fix = True
                else:
                    new_header.append(line)

            if needs_fix:
                new_block = "# ---\n" + "\n".join(new_header) + "\n# ---\n"
                new_content = content[:match.start()] + new_block + content[match.end():]
                with open(file_path, "w", encoding="utf-8", newline='\n') as f:
                    f.write(new_content)
                logger.info(f"Repariert: {file_path.relative_to(repo_root)}")
                fixed += 1

        logger.info(f"Reparatur abgeschlossen. {fixed} Dateien angepasst.")


    # --- CLI: SYNC DEPS ---
    def sync_deps():
        logger.info("Starte automatischen Dependency-Sync (requires: [...])...")
        repo_root = SCRIPT_DIR.parent
        files = get_nix_files(repo_root)
        synced = 0

        for file_path in files:
            with open(file_path, "r", encoding="utf-8") as f:
                code = f.read()

            imports = re.findall(r'import\s+[^a-zA-Z0-9]*(?:lib|50-core)/([a-zA-Z0-9_-]+)\.nix', code)
            reqs = list(set([f"50-core/{imp}" for imp in imports]))

            match = re.search(r'^(?:#\\s*)?---\\s*\n(.*?)\n(?:#\\s*)?---\\s*\n', code, re.MULTILINE | re.DOTALL)
            if not match: continue

            header = match.group(1)
            new_header_lines = []
            requires_found = False
            req_str = '["' + '", "'.join(reqs) + '"]' if reqs else '[]'

            for line in header.split('\n'):
                if line.lstrip('#').strip().startswith('requires:'):
                    new_header_lines.append(f"# requires: {req_str}")
                    requires_found = True
                else:
                    new_header_lines.append(line)

            if not requires_found:
                new_header_lines.append(f"# requires: {req_str}")

            new_block = "# ---\n" + "\n".join(new_header_lines) + "\n# ---\n"
            new_content = code[:match.start()] + new_block + code[match.end():]

            if code != new_content:
                with open(file_path, "w", encoding="utf-8", newline='\n') as f:
                    f.write(new_content)
                synced += 1

        logger.info(f"Sync abgeschlossen! {synced} YAML Header wurden korrigiert.")


    # --- CLI: GENERATE DOCS (AGENTS.md) ---
    def generate_docs(check_only=False):
        if check_only:
            logger.info("Pruefe LLM-Wikis (AGENTS.md) auf Aktualitaet (--check)...")
        else:
            logger.info("Generiere LLM-Wiki (AGENTS.md) fuer alle Ordner...")

        repo_root = SCRIPT_DIR.parent

        folders = {}
        files = get_nix_files(repo_root)
        for file_path in files:
            rel_path = file_path.relative_to(repo_root)
            # tools/gesetz/fixture/welt/* sind Pruef-Fixtures, keine Dekadenordner.
            if rel_path.parts[:2] == ("tools", "gesetz"):
                continue
            folder = rel_path.parent
            if str(folder) == ".": continue
            if str(folder) not in folders:
                folders[str(folder)] = []

            meta, _ = extract_metadata(file_path)
            if meta:
                folders[str(folder)].append((file_path.name, meta))

        decades = [name for name in folders if re.match(r"^[0-9]{2}-", Path(name).name)]
        if not decades:
            print(
                "FEHLER: 0 Dekadenordner unter "
                f"{repo_root}/{DECADES_DIR} gefunden - Pfadpruefung fehlgeschlagen, "
                "nichts geschrieben.",
                file=sys.stderr,
            )
            raise SystemExit(1)

        docs_created = 0
        errors = 0

        for folder_name, modules in folders.items():
            # Ordnername = letzte Pfadkomponente (seit dem Umzug `5-medinix-core/50-core`).
            if not re.match(r'^[0-9]{2}-', Path(str(folder_name)).name):
                continue

            agent_md_path = repo_root / folder_name / "AGENTS.md"
            modules.sort(key=lambda x: x[1].get("id", ""))

            # Read existing manual content if available
            manual_content = f"# LLM Wiki: `{folder_name}`\n\n> **Zweck:** [BITTE MANUELL AUSFUELLEN: Wofuer ist dieser Ordner zustaendig?]\n\n"
            if agent_md_path.exists():
                with open(agent_md_path, "r", encoding="utf-8") as f:
                    existing = f.read()
                    if "<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->" in existing:
                        manual_content = existing.split("<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->")[0]

            lines = []
            lines.append(manual_content.rstrip())
            lines.append("\n\n<!-- AUTO-GENERATED, DO NOT EDIT BELOW -->\n")
            lines.append(
                "> ⚙️ **Maschinell erzeugt** aus den NIXMETA-Headern der Module "
                "(`python3 tools/medinix-cli.py meta generate-docs`).\n"
                "> **Nicht von Hand aendern** — handgepflegt ist nur der Teil **ueber** der Markierung; "
                "die Wahrheit steht in den unten verlinkten `.nix`-Dateien (`docs/CONVENTIONS.md` §1).\n"
            )
            lines.append("## Module Map\n")
            lines.append("| ID | Modul-Datei | Status | Komplexitaet | Ports |")
            lines.append("|---|---|---|---|---|")

            for filename, meta in modules:
                mod_id = meta.get("id", filename)
                status = meta.get("status", "unknown")
                complexity = meta.get("complexity", "-")
                ports_raw = meta.get("ports", "[]")
                ports = ", ".join(parse_yaml_array(ports_raw)) if ports_raw != "[]" else "-"
                lines.append(f"| `{mod_id}` | [`{filename}`]({filename}) | {status} | {complexity}/5 | {ports} |")

            lines.append("\n## Interne Abhaengigkeiten (Requires)\n")
            lines.append("Die Module in diesem Ordner benoetigen folgende Bibliotheken/Dateien:\n")

            all_reqs = set()
            for _, meta in modules:
                reqs = parse_yaml_array(meta.get("requires", "[]"))
                for r in reqs: all_reqs.add(r)

            def _source_link(req: str) -> str:
                """Best effort: verlinkt eine Requires-Angabe auf ihre Quelldatei."""
                candidates = []
                if req.startswith("50-core/"):
                    # Existenzpfad mit Dekaden-Praefix, Link relativ zum Modulordner.
                    path = f"{DECADES_DIR}/{req}.nix"
                    candidates.append((path, f"../{req}.nix"))
                # `lib/` gibt es seit dem 2026-11-04 abgeschlossenen Umzug nicht mehr
                # (ADR-0000 §14.7: lib/decimal-framework.nix -> 50-core/501-decimal-engine.nix
                # + 50-core/derive.nix, alle anderen lib/* -> 50-core/*). Der frueher hier
                # stehende lib/-Zweig war damit unerreichbar und deckungsgleich mit dem
                # 50-core/-Zweig darueber. Alte `requires: ["lib/..."]` stehen nur noch in
                # docs/audit/** und werden von nixmeta nicht mehr gegated.
                if re.match(r"^[0-9]{2}-[a-z]+/", req):
                    candidates.append((f"{DECADES_DIR}/{req}.nix", f"../{req}.nix"))
                if re.match(r"^[0-9]{3}-", req):
                    same_folder = f"{folder_name}/{req}.nix"
                    candidates.append((same_folder, f"{req}.nix"))
                    candidates.append((f"{req}.nix", f"../{req}.nix"))
                for path, link in candidates:
                    if (repo_root / path).is_file():
                        return f"[`{req}`]({link})"
                return f"`{req}`"

            for req in sorted(all_reqs):
                lines.append(f"- {_source_link(req)}")

            # Add Mermaid Graph
            lines.append("\n## Dependency Graph\n")
            lines.append("```mermaid")
            lines.append("graph TD")
            for filename, meta in modules:
                mod_id = meta.get("id", filename)
                # Remove extension from filename if used as id fallback to avoid dots in node names
                mod_id_safe = mod_id.replace(".", "_").replace("-", "_")
                reqs = parse_yaml_array(meta.get("requires", "[]"))
                if not reqs:
                    lines.append(f"  {mod_id_safe}[\"{mod_id}\"]")
                for r in reqs:
                    r_safe = r.split("/")[-1].replace(".", "_").replace("-", "_")
                    lines.append(f"  {mod_id_safe}[\"{mod_id}\"] --> {r_safe}[\"{r}\"]")
            lines.append("```\n")

            lines.append(
                "\n---\n*Maschinell erzeugt durch `python3 tools/medinix-cli.py meta generate-docs` "
                "aus den NIXMETA-Headern der oben verlinkten `.nix`-Dateien. "
                "Handgepflegt ist nur der Teil ueber der AUTO-GENERATED-Markierung.*"
            )

            new_text = "\n".join(lines) + "\n"

            if check_only:
                if not agent_md_path.exists():
                    logger.error(f"Fehlende AGENTS.md in {folder_name}")
                    errors += 1
                else:
                    with open(agent_md_path, "r", encoding="utf-8") as f:
                        current = f.read()
                    if current != new_text:
                        logger.error(f"Stale AGENTS.md in {folder_name}. Bitte 'python3 tools/medinix-cli.py meta generate-docs' ausfuehren.")
                        errors += 1
            else:
                with open(agent_md_path, "w", encoding="utf-8", newline='\n') as f:
                    f.write(new_text)
                docs_created += 1

        if check_only:
            if errors > 0:
                logger.error("Doc-Check fehlgeschlagen!")
                sys.exit(1)
            else:
                logger.info("Alle AGENTS.md sind up to date!")
        else:
            logger.info(f"Erfolgreich {docs_created} AGENTS.md Dateien generiert!")

    # --- MCP SERVER (JSON-RPC) ---
    def mcp_server():
        global logger
        logger = setup_logger(is_mcp=True)
        logger.info("Starte MCP Second Brain Server (Universal Mode)...")

        if not DB_PATH.exists():
            logger.info("Datenbank fehlt. Führe automatischen Build aus...")
            build_brain()

        TOOLS_DEF = [
            {
                "name": "search_graph",
                "description": "Durchsucht den gesamten Code und die Dokumentation mittels FTS5 nach einem Stichwort (z.B. 'Killswitch' oder 'Caddy').",
                "inputSchema": {
                    "type": "object",
                    "properties": {"query": {"type": "string", "description": "Der Suchbegriff"}},
                    "required": ["query"]
                }
            },
            {
                "name": "get_dependencies",
                "description": "Zeigt den Dependency Graph für ein Modul.",
                "inputSchema": {
                    "type": "object",
                    "properties": {"module_id": {"type": "string", "description": "Die Modul ID (z.B. '511-caddy')"}},
                    "required": ["module_id"]
                }
            },
            {
                "name": "get_metadata",
                "description": "Liest den YAML-Metadaten-Header eines Moduls aus.",
                "inputSchema": {
                    "type": "object",
                    "properties": {"module_id": {"type": "string", "description": "Die Modul ID (z.B. '511-caddy')"}},
                    "required": ["module_id"]
                }
            },
            {
                "name": "check_metadata",
                "description": "Löst den globalen Check-Lauf aus, der verwaiste Abhängigkeiten und ID-Fehler sucht.",
                "inputSchema": {
                    "type": "object",
                    "properties": {},
                    "required": []
                }
            }
        ]

        def send_response(response_dict):
            out = json.dumps(response_dict)
            sys.stdout.write(out + "\n")
            sys.stdout.flush()

        while True:
            try:
                line = sys.stdin.readline()
                if not line: break

                req = json.loads(line)
                req_id = req.get("id")
                method = req.get("method")

                if method == "initialize":
                    send_response({
                        "jsonrpc": "2.0",
                        "id": req_id,
                        "result": {
                            "protocolVersion": "2024-11-05",
                            "capabilities": {"tools": {}},
                            "serverInfo": {"name": "medinix-meta-brain", "version": "2.0.0"}
                        }
                    })
                elif method == "notifications/initialized":
                    pass
                elif method == "tools/list":
                    send_response({"jsonrpc": "2.0", "id": req_id, "result": {"tools": TOOLS_DEF}})
                elif method == "tools/call":
                    params = req.get("params", {})
                    name = params.get("name")
                    args = params.get("arguments", {})

                    result_text = ""
                    try:
                        conn = sqlite3.connect(DB_PATH)
                        cur = conn.cursor()

                        if name == "search_graph":
                            cur.execute("SELECT id, title FROM fts_index WHERE fts_index MATCH ? LIMIT 10", (args.get("query", ""),))
                            result_text = json.dumps([{"id": r[0], "title": r[1]} for r in cur.fetchall()], indent=2)
                        elif name == "get_dependencies":
                            mod_id = args.get("module_id", "")
                            cur.execute("SELECT source_id, relation_type FROM edges WHERE target_id = ?", (mod_id,))
                            req_by = [{"module": r[0], "rel": r[1]} for r in cur.fetchall()]
                            cur.execute("SELECT target_id, relation_type FROM edges WHERE source_id = ?", (mod_id,))
                            reqs = [{"module": r[0], "rel": r[1]} for r in cur.fetchall()]
                            result_text = json.dumps({"is_required_by": req_by, "requires": reqs}, indent=2)
                        elif name == "get_metadata":
                            cur.execute("SELECT raw_metadata FROM modules WHERE id = ?", (args.get("module_id", ""),))
                            row = cur.fetchone()
                            result_text = row[0] if row else "Not found"
                        elif name == "check_metadata":
                            result_text = "Check muss lokal über die CLI aufgerufen werden, da er sys.exit wirft. Bitte `python3 tools/medinix-cli.py meta check` nutzen."
                        else:
                            result_text = f"Unknown tool: {name}"
                        conn.close()
                    except Exception as e:
                        result_text = f"Error: {e}"

                    send_response({"jsonrpc": "2.0", "id": req_id, "result": {"content": [{"type": "text", "text": result_text}]}})
            except Exception as e:
                logger.error(f"MCP Fehler: {e}")

    # --- MAIN DISPATCHER ---
    def main_docs():
        parser = argparse.ArgumentParser(description="mediNix Meta-Tool & MCP Server")
        parser.add_argument("command", nargs="?", default="mcp", choices=["mcp", "build-brain", "check", "repair", "graph", "sync-deps", "generate-docs", "check-docs"], help="Befehl zum Ausfhren")
        args = parser.parse_args()

        if args.command == "mcp":
            mcp_server()
        else:
            global logger
            logger = setup_logger(is_mcp=False)
            if args.command == "build-brain":
                build_brain()
            elif args.command in ["check", "graph"]:
                check_metadata()
            elif args.command == "repair":
                repair_metadata()
            elif args.command == "sync-deps":
                sync_deps()
            elif args.command == "generate-docs":
                generate_docs()
            elif args.command == "check-docs":
                generate_docs(check_only=True)
    return _with_argv("docs", argv, main_docs)


def run_manifest(argv=None):
    """Kette Registry -> Manifest -> Modul (read-only, CI-tauglich).

    Regel: jeder Registry-Dienst MIT Port muss als `medinix.manifest.<name>` deklariert
    sein (sonst existiert er fuer Engine/Ingress/Docs nicht). Umgekehrt darf kein
    Manifest-Key auf einen Dienst zeigen, den die Registry nicht kennt.
    Ausnahmen stehen mit Begruendung in tools/gate-policy.json.

    Ohne nix-Abhaengigkeit: die Registry wird textuell gelesen (wie gen_service_map.py).
    Exit 1 = Verstoss.
    """

    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    # Dekadenordner liegen seit 2026-12-11 unter 5-medinix-core/.
    DECADES = ROOT / "5-medinix-core"
    REGISTRY = DECADES / "50-core/500-framework.nix"
    ALLOWLIST = ROOT / "tools/gate-policy.json"
    ENTRY = re.compile(r"^\s{2,}([a-z][a-z0-9-]*)\s*=\s*mk([A-Za-z]+)\b", re.M)
    MANIFEST = re.compile(r"medinix\.manifest\.([a-zA-Z0-9_-]+)\s*=")
    COMMENT = re.compile(r"(?m)^\s*#.*$")
    ARR_FACTORY = DECADES / "53-acquisition/arr-factory.nix"
    ARR_FACTORY_MANIFEST = re.compile(r'medinix\.manifest\.(?:\$\{name\}|"\$\{name\}")\s*=')
    ARR_FACTORY_CALL = re.compile(r"\./arr-factory\.nix\b")
    ARR_NAME = re.compile(r'^\s*name\s*=\s*"([a-zA-Z0-9_-]+)"\s*;', re.M)


    def allowlist() -> dict[str, str]:
        return dict(_policy("manifest_edge_allowlist", {}))


    def registry_with_port() -> dict[str, bool]:
        """{dienst: hat_port} aus dem services-Block der Registry."""
        text = REGISTRY.read_text(encoding="utf-8")
        start = text.index("services = {")
        block = text[start:]
        out = {}
        for match in ENTRY.finditer(block):
            name, kind = match.group(1), match.group(2)
            # mkNoPort*/mkNoPortWithUnit = kein Listener -> die Manifest-Pflicht gilt nicht
            out[name] = not kind.startswith("NoPort")
        return out


    def main_manifest() -> int:
        allowed = allowlist()
        registry = registry_with_port()
        # Nur MODULE zaehlen: Pruefkonfigurationen in flake.nix deklarieren bewusst
        # synthetische Dienste (medinix.manifest.probe) - die sind kein Registry-Dienst.
        declared = set()
        candidates = list(DECADES.glob("*/[0-9][0-9][0-9]-*.nix")) + list((DECADES / "lib").glob("**/*.nix"))
        arr_factory_declares = (
            ARR_FACTORY.is_file()
            and ARR_FACTORY_MANIFEST.search(COMMENT.sub("", ARR_FACTORY.read_text(encoding="utf-8"))) is not None
        )
        for nix in sorted(candidates):
            text = COMMENT.sub("", nix.read_text(encoding="utf-8"))
            declared |= set(MANIFEST.findall(text))
            if arr_factory_declares and ARR_FACTORY_CALL.search(text):
                # Ein Bundle (531/534) ruft die Factory mehrfach — ALLE Namen zaehlen.
                declared |= set(ARR_NAME.findall(text))

        errors, hints, stale = [], [], []
        for name, has_port in sorted(registry.items()):
            if not has_port or name in declared:
                continue
            if name in allowed:
                hints.append(f"{name}: kein Manifest-Eintrag (Ausnahme) - {allowed[name]}")
            else:
                errors.append(f"Registry-Dienst '{name}' hat einen Port, aber keinen medinix.manifest.{name}-Eintrag")
        for name in sorted(declared - set(registry)):
            errors.append(f"medinix.manifest.{name} zeigt auf keinen Registry-Dienst")
        for name in sorted(set(allowed) - {n for n, p in registry.items() if p and n not in declared}):
            stale.append(name)

        for hint in hints:
            print(f"AUSNAHME: {hint}")
        for error in errors:
            print(f"FEHLER: {error}")
        if stale:
            print(f"HINWEIS: {len(stale)} Allowlist-Eintrag ohne Wirkung -> entfernen: {', '.join(stale)}")
        print(f"\nRegistry: {sum(1 for v in registry.values() if v)} Dienste mit Port, {len(declared)} Manifest-Keys, "
              f"{len(errors)} Fehler, {len(hints)} Ausnahmen.")
        return 1 if errors else 0
    return _with_argv("manifest", argv, main_manifest)


def run_adrs(argv=None):
    """ADR-Formregel (verbindlich) - CI-Check, fail-closed bei echten Regelverstoessen.

    ID-Schema, konsistent zu /home/moritz/repos/mediNix-core/docs/adr/llm-index.json:
      - Dekaden-ADR:     ADR-5x (2-stellig)             z. B. ADR-51, ADR-57
      - Meta/Thema-ADR:  ADR-<domain><slot> (4-stellig) z. B. ADR-0000, ADR-0010, ADR-5043, ADR-5050
      - Fundament:       ADR-00xx (reserviert)

    Datei:   ADR-<id-ohne-praefix>-<slug>.md
    Inhalt:  Front-Matter `id:` = die ID;  Ueberschrift `# ADR-<id>: <Titel>`
    Index:   jede Datei steht in docs/adr/llm-index.json (canonical | duplicates | reviews)

    FEHLER (Exit 1): fehlende/doppelte `id`, Dateiname passt nicht zur `id`,
    Datei nicht im Index registriert.
    ZUSATZ (Kette Code -> ADR, 2026-10-16): jeder ADR-Verweis aus einem Modul-Header
    (`adr:` / `links.adr`) muss auf eine EXISTIERENDE ADR-ID zeigen. Ein Verweis, der den
    DATEINAMEN statt der ID nennt, ist immer ein Fehler; neue tote Verweise ebenso.
    Der Altbestand steht mit Begruendung in tools/gate-policy.json.

    HINWEIS (Exit 0): Legacy-Slug-ids (Bestand) und allowlistete Alt-Verweise.
    """

    import json
    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    ADR_DIR = ROOT / "docs/adr"
    INDEX = ADR_DIR / "llm-index.json"
    FRONT_MATTER = re.compile(r"^---\n(.*?)\n---\n", re.S)
    HEADING = re.compile(r"^#\s+(.+)$", re.M)
    FM_ID = re.compile(r'^id:\s*"?(.+?)"?\s*$', re.M)
    NIX_REF = re.compile(r'^(?:[ \t]*(?:adr|repo-harvest)\s*:|[ \t]*-[ \t]+)(ADR-[A-Za-z0-9-]+)', re.M)
    NUMERIC_ID = re.compile(r"^ADR-\d{2,4}$")
    ALLOWLIST = ROOT / "tools/gate-policy.json"
    REF = re.compile('^\\s*#?\\s*adr:\\s*"?(.+?)"?\\s*$', re.M)  # Domain-only (ADR-52-*) ist Legacy (siehe llm-index.naming)


    def ref_allowlist() -> dict[str, str]:
        """{ADR-id: Begruendung} aus tools/gate-policy.json -> adr_refs_allowlist."""
        raw = _policy("adr_refs_allowlist", [])
        if isinstance(raw, dict):
            return {str(k): str(v) for k, v in raw.items()}
        return {}


    def module_refs(known, filenames):
        """(Fehler, Hinweise) der Kante Code -> ADR."""
        allowed = ref_allowlist()
        errors = []
        hints = []
        for nix in sorted(ROOT.glob("**/*.nix")):
            if ".git" in nix.parts or "archive" in nix.parts:
                continue
            rel = str(nix.relative_to(ROOT))
            for match in REF.finditer(nix.read_text(encoding="utf-8")):
                for raw in match.group(1).split(","):
                    ref = raw.split("(")[0].strip()
                    if not ref.startswith("ADR-"):
                        continue
                    if ref in filenames and filenames[ref] != ref:
                        errors.append(f"{rel}: nennt den DATEINAMEN '{ref}' statt der ID '{filenames[ref]}'")
                    elif ref not in known:
                        if ref in allowed:
                            hints.append(f"{rel}: Verweis '{ref}' offen - {allowed[ref]}")
                        else:
                            errors.append(f"{rel}: Verweis '{ref}' zeigt auf keine existierende ADR"
                                          " (neu -> ADR anlegen; Altfall -> tools/gate-policy.json)")
        return errors, hints


    def index_registered() -> set[str]:
        if not INDEX.is_file():
            return set()
        raw = INDEX.read_text(encoding="utf-8")
        return set(re.findall(r"ADR-[A-Za-z0-9-]+\.md", raw))


    def main_adrs() -> int:
        errors: list[str] = []
        hints: list[str] = []
        registered = index_registered()
        ids: dict[str, Path] = {}
        numeric_ids: set[str] = set()

        files = sorted(ADR_DIR.glob("ADR-*.md"))
        if not files:
            print("FEHLER: keine ADR-Dateien gefunden - Pfad falsch?")
            return 1

        for adr in files:
            rel = adr.relative_to(ROOT)
            text = adr.read_text(encoding="utf-8")

            fm = FRONT_MATTER.match(text)
            found = FM_ID.search(fm.group(1)) if fm else None
            if not found:
                errors.append(f"{rel}: Front-Matter mit 'id:' fehlt")
                continue
            adr_id = found.group(1).strip()

            if adr_id in ids:
                errors.append(f"{rel}: id '{adr_id}' doppelt (auch in {ids[adr_id].name})")
            ids[adr_id] = adr

            key = adr_id[len("ADR-"):]
            if not adr.name.startswith(f"ADR-{key}"):
                errors.append(f"{rel}: Dateiname passt nicht zur id '{adr_id}'")

            head = HEADING.search(text)
            if head and head.group(1).startswith("ADR-"):
                head_text = head.group(1).strip()
                head_id = head_text.split(":")[0].strip()
                slug_num = re.match(r"^ADR-(\d{2,4})-", str(adr_id))
                if not re.match(r"^ADR-[A-Za-z0-9-]+: \S", head_text):
                    errors.append(
                        f"{rel}: Ueberschrift muss '# ADR-<id>: <Titel>' sein "
                        f"(gefunden: '# {head_text[:48]}')"
                    )
                elif NUMERIC_ID.match(adr_id) and head_id != adr_id:
                    errors.append(f"{rel}: Ueberschrift '{head_id}' != id '{adr_id}'")
                elif re.match(r"^\d{3,4}$", str(adr_id)) and head_id != f"ADR-{adr_id}":
                    errors.append(f"{rel}: Ueberschrift '{head_id}' != id 'ADR-{adr_id}'")
                elif slug_num and head_id != f"ADR-{slug_num.group(1)}":
                    hints.append(f"{rel}: Ueberschrift '{head_id}' != Slug-id-Ziel 'ADR-{slug_num.group(1)}'")
                if head_id.startswith("ADR-") and NUMERIC_ID.match(head_id):
                    numeric_ids.add(head_id)

            if NUMERIC_ID.match(adr_id) or re.match(r"^\d{2,4}$", adr_id):
                numeric_ids.add(adr_id)
            elif re.match(r"^ADR-\d{1,2}-", adr_id):
                hints.append(
                    f"{rel}: Domain-only-id '{adr_id}' (Legacy, llm-index.naming) -> auf die Inhalts-ID umbenennen"
                )
            elif re.match(r"^ADR-\d{2,4}-", adr_id):
                hints.append(f"{rel}: id '{adr_id}' traegt einen Slug -> Ziel: id: ADR-<nummer>")
            else:
                hints.append(f"{rel}: Legacy-Slug-id '{adr_id}' -> Ziel: numerische ID oder Index-Eintrag")

            if adr.name not in registered:
                errors.append(f"{rel}: nicht in docs/adr/llm-index.json registriert")

        # Kante Code -> ADR
        filenames = {}
        known = set(ids)
        for adr in files:
            text = adr.read_text(encoding="utf-8")
            fm = FRONT_MATTER.match(text)
            fm_id = FM_ID.search(fm.group(1)).group(1).strip() if fm else adr.name[:-3]
            filenames[adr.name[:-3]] = fm_id
            known.add(fm_id)
            head = HEADING.search(text)
            if head:
                known.add(head.group(1).split(":")[0].split(" ")[0].strip())
        known |= numeric_ids | {f"ADR-{i}" for i in ids}
        ref_errors, ref_hints = module_refs(known, filenames)
        errors += ref_errors
        hints += ref_hints

        if hints:
            print("HINWEISE (Kurationsliste, CI bleibt gruen):")
            for hint in hints:
                print(f"  - {hint}")
        for error in errors:
            print(f"FEHLER: {error}")

        print(f"\n{len(files)} ADR-Dateien, {len(ids)} ids, {len(errors)} Fehler, {len(hints)} Hinweise.")
        return 1 if errors else 0
    return _with_argv("adrs", argv, main_adrs)


def run_links(argv=None):
    # ---
    # id: "check-markdown-links"
    # title: "Mechanischer Link-Konsistenz-Checker fuer alle Markdown-Dokumente"
    # domain: 50
    # folder: "scripts"
    # status: active
    # kind: tooling
    # complexity: 1
    # last_reviewed: 2026-11-26
    # links:
    #   adr: ADR-0000
    # ---
    """Prueft alle relativen und file:// Links in Markdown-Dateien auf Existenz.

    Verhindert Dokumentations-Verwesung, veraltete Modulnamen und tote Pfade
    (LLM-ordnerstruktur Baustein B).

    Exit: 0 gruen, 1 bei mindestens einem toten Link.
    """

    import re
    import sys
    import urllib.parse
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]

    LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
    WIKI_RE = re.compile(r"\[\[([^\]]+)\]\]")

    EXCLUDED_PARTS = {".git", ".gemini", "result", "_input", "historie", ".system_generated"}


    def main_links() -> int:
        errors: list[tuple[str, str, str]] = []
        total_links = 0

        for md_file in sorted(ROOT.rglob("*.md")):
            rel_md = md_file.relative_to(ROOT)
            if any(p in EXCLUDED_PARTS or p.startswith(".") for p in rel_md.parts):
                continue

            text = md_file.read_text(encoding="utf-8", errors="ignore")

            # Standard Markdown Links: [label](target)
            for m in LINK_RE.finditer(text):
                target = m.group(2).strip()
                if not target or target.startswith(
                    ("http://", "https://", "mailto:", "#", "{")
                ):
                    continue

                path_part = target.split("#")[0]
                if not path_part:
                    continue

                total_links += 1
                if path_part.startswith("file://"):
                    resolved = Path(
                        urllib.parse.unquote(urllib.parse.urlparse(path_part).path)
                    )
                else:
                    resolved = (md_file.parent / path_part).resolve()

                if not resolved.exists():
                    errors.append((str(rel_md), target, str(resolved)))

            # WikiLinks: [[target]]
            for m in WIKI_RE.finditer(text):
                target = m.group(1).strip()
                if not target or target.startswith(
                    ("http://", "https://", "mailto:", "#", "{")
                ):
                    continue

                path_part = target.split("#")[0].split("|")[0].strip()
                if not path_part:
                    continue

                total_links += 1
                resolved_local = (md_file.parent / path_part).resolve()
                resolved_root = (ROOT / path_part).resolve()

                if not resolved_local.exists() and not resolved_root.exists():
                    errors.append((str(rel_md), target, str(resolved_local)))

        if errors:
            print(f"FEHLER: {len(errors)} tote Links in {total_links} geprueften Links:")
            for rel_file, target, resolved in errors:
                print(f"  {rel_file}: '{target}' -> {resolved} nicht gefunden")
            return 1

        print(f"OK    check_markdown_links ({total_links} Links valide)")
        return 0
    return _with_argv("links", argv, main_links)


CHECKS = ("docs", "manifest", "adrs", "links")


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    if not args or args[0] in ("-h", "--help"):
        print(__doc__.strip().splitlines()[0])
        print("Checks: " + ", ".join(CHECKS))
        return 0 if args else 2
    name, rest = args[0], args[1:]
    runner = globals().get(f"run_{name.replace('-', '_')}")
    if runner is None:
        print(f"Unbekannter Check: {name} (erlaubt: {', '.join(CHECKS)})", file=sys.stderr)
        return 2
    return runner(rest) or 0


if __name__ == "__main__":
    sys.exit(main())
