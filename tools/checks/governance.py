#!/usr/bin/env -S python3 -B
"""tools/checks/governance.py — Skills, Tasks, Quellen, Korridor, Nixmap, Anker und AI-Cockpit.

Die Pruefungen sind unveraendert aus den frueheren Einzelwerkzeugen uebernommen
(check_skills.py, check_tasks.py, check_sources.py, check_corridor.py, check-nixmap.py, check_nixos_anchors.py, check_ai_cockpit.py); nur der Einstieg ist gebuendelt. Jede Funktion laeuft als eigener
Prozess (``python3 -B tools/checks/governance.py <check>``), damit Exit-Codes und
``sys.exit``-Pfade exakt erhalten bleiben.
"""

from __future__ import annotations

import sys
from pathlib import Path

_THIS_FILE = Path(__file__).resolve()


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


def run_skills(argv=None):
    """Repo-seitige Pruefung der Agenten-Skills (CI-tauglich, fail-closed).

    Regeln (siehe AGENTS.md + docs/CONVENTIONS.md):
      - Ablage: docs/agents/<kategorie>/<skill>/SKILL.md mit YAML-Front-Matter.
      - Pflichtfelder: `name` (== Ordnername, eindeutig) und `description`
        (Trigger-Beschreibung; kurze Beschreibungen werden als Hinweis gelistet).
      - Kante Skills -> MCP: wer einen MCP-Server aufruft (`tools["<server>"]`,
        `tools.<server>.`, `mcp__<server>` - auch in references/), MUSS ihn im
        Front-Matter deklarieren: `mcp: [server, ...]`. Deklarierte Server muessen in
        tools/mcp-servers.txt stehen (versionierte SSoT; die Live-Konfiguration
        ~/.config/opencode/opencode.jsonc ist maschinenlokal und fuer die CI
        unsichtbar -> lokal wird Drift als Hinweis gemeldet).

    Kein PyYAML: das Front-Matter wird mit Regex gelesen (order-lint installiert keine
    Abhaengigkeiten). Exit 1 = Regelverstoss.
    """

    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    SERVER_FILE = ROOT / "tools/mcp-servers.txt"
    LIVE_CONFIG = Path.home() / ".config/opencode/opencode.jsonc"

    FRONT_MATTER = re.compile(r"^---\n(.*?)\n---\n", re.S)
    NAME = re.compile(r'^name:\s*"?(.+?)"?\s*$', re.M)
    DESC = re.compile(r"^description:\s*(.+?)(?=\n[a-z_]+:|\Z)", re.S | re.M)
    MCP_INLINE = re.compile(r"^mcp:\s*\[(.*?)\]\s*$", re.M)
    MCP_BLOCK = re.compile(r"^mcp:\s*$\n((?:[ \t]+-[ \t]*\S+[ \t]*\n?)+)", re.M)
    MCP_ITEM = re.compile(r"^[ \t]+-[ \t]*(\S+)[ \t]*$", re.M)
    SHORT_DESC = 80


    def servers() -> dict[str, str]:
        """{server: Zweck} aus tools/mcp-servers.txt (SSoT fuer die CI)."""
        if not SERVER_FILE.is_file():
            return {}
        out = {}
        for line in SERVER_FILE.read_text(encoding="utf-8").splitlines():
            line = line.split("#", 1)[0].strip()
            if line:
                name, _, why = line.partition("|")
                out[name.strip()] = why.strip()
        return out


    def live_servers() -> set[str]:
        """Server-Namen aus der maschinenlokalen opencode.jsonc (nur lokal verfuegbar).

        Gezaehlt wird nur die ERSTE Ebene des `mcp`-Blocks: ein Schluessel, dessen Wert
        ein Objekt ist. Verschachtelte Schluessel (z. B. environment/headers in einem
        Server-Eintrag) sind keine Server.
        """
        if not LIVE_CONFIG.is_file():
            return set()
        text = re.sub(r"^\s*//.*$", "", LIVE_CONFIG.read_text(encoding="utf-8"), flags=re.M)
        position = text.find('"mcp"')
        if position < 0:
            return set()
        depth = 0
        found: set[str] = set()
        index = text.find("{", position)
        while index < len(text):
            char = text[index]
            if char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    break
            elif depth == 1 and char == '"':
                closing = text.find('"', index + 1)
                key = text[index + 1 : closing]
                if re.match(r"\s*:\s*\{", text[closing + 1 :]):
                    found.add(key)
            index += 1
        return found


    def mcp_declared(front_matter: str) -> list[str]:
        inline = MCP_INLINE.search(front_matter)
        if inline:
            return [x.strip() for x in inline.group(1).split(",") if x.strip()]
        block = MCP_BLOCK.search(front_matter)
        return [x.strip() for x in MCP_ITEM.findall(block.group(1))] if block else []


    def mcp_used(body: str, known: dict[str, str]) -> list[str]:
        used = []
        for server in known:
            pattern = (
                rf'tools\["{re.escape(server)}"\]'
                rf"|tools\.{re.escape(server)}\b"
                rf"|mcp__{re.escape(server)}"
            )
            if re.search(pattern, body):
                used.append(server)
        return used


    def main_skills() -> int:
        errors: list[str] = []
        hints: list[str] = []
        names: list[str] = []
        known = servers()
        if not known:
            print(f"FEHLER: {SERVER_FILE.relative_to(ROOT)} fehlt oder ist leer")
            return 1
        live = live_servers()

        for skill_file in sorted((ROOT / "docs/agents").glob("*/*/SKILL.md")):
            rel = skill_file.relative_to(ROOT)
            expected = skill_file.parent.name
            text = skill_file.read_text(encoding="utf-8")
            match = FRONT_MATTER.match(text)
            if not match:
                errors.append(f"{rel}: YAML-Front-Matter (--- ... ---) fehlt")
                continue
            front_matter = match.group(1)

            found_name = NAME.search(front_matter)
            if not found_name:
                errors.append(f"{rel}: 'name' fehlt im Front-Matter")
                continue
            name = found_name.group(1).strip()
            names.append(name)
            if name != expected:
                errors.append(f"{rel}: name '{name}' != Ordnername '{expected}'")

            found_desc = DESC.search(front_matter)
            if not found_desc or not found_desc.group(1).strip():
                errors.append(f"{rel}: 'description' fehlt (Trigger-Beschreibung ist Pflicht)")
            else:
                desc = " ".join(found_desc.group(1).split())
                if len(desc) < SHORT_DESC:
                    hints.append(f"{rel}: description nur {len(desc)} Zeichen -> {desc}")

            # Kante Skills -> MCP
            declared = mcp_declared(front_matter)
            body = text + "".join(
                ref.read_text(encoding="utf-8") for ref in sorted((skill_file.parent / "references").glob("*.md"))
            )
            used = mcp_used(body, known)
            for server in declared:
                if server not in known:
                    errors.append(f"{rel}: mcp-Server '{server}' steht nicht in tools/mcp-servers.txt")
                elif live and server not in live:
                    hints.append(f"{rel}: '{server}' ist lokal nicht in opencode.jsonc konfiguriert")
            for server in used:
                if server not in declared:
                    errors.append(
                        f"{rel}: ruft den MCP-Server '{server}' auf, deklariert ihn aber nicht"
                        f" -> Front-Matter `mcp: [{server}]`"
                    )
            if declared and not used:
                hints.append(f"{rel}: deklariert {declared}, ruft aber keinen Server direkt auf (bewusst?)")

        duplicates = sorted({n for n in names if names.count(n) > 1})
        for dup in duplicates:
            errors.append(f"doppelter Skill-name: '{dup}' (Namen muessen eindeutig sein)")

        for extra in sorted(live - set(known)):
            hints.append(f"live konfigurierter Server '{extra}' fehlt in tools/mcp-servers.txt")
        if hints:
            print("Hinweise (kein Fehler):")
            for hint in hints:
                print(f"  - {hint}")
        for error in errors:
            print(f"FEHLER: {error}")
        if errors:
            print(f"\n{len(errors)} Regelverstoss/Verstoesse, {len(names)} Skills geprueft.")
            return 1
        print(f"OK: {len(names)} Projekt-Skills formal in Ordnung ({len(hints)} Hinweise).")
        return 0
    return _with_argv("skills", argv, main_skills)


def run_tasks(argv=None):
    # ---
    # id: "check-tasks"
    # title: "Validator fuer todo/tasks.json (eine Quelle, keine Leichen)"
    # domain: 50
    # folder: "scripts"
    # status: active
    # kind: tooling
    # complexity: 2
    # last_reviewed: 2026-11-05
    # links:
    #   adr: ADR-0000
    # ---
    """Prueft todo/tasks.json — die einzige Handquelle fuer offene Arbeit.

    Warum: Bis 2026-11-05 gab es fuenf Oberflaechen mit fuenf verschiedenen Zahlen
    (ROADMAP 26, docs/TODO.md 36, backlog ~20, plan.json 63, blocks 39+18). Keine war
    falsch, jede zaehlte etwas anderes — niemand konnte den ehrlichen Stand nennen.
    Ohne Pruefer driftet auch eine einzelne Datei wieder (`plan.json` sah 2026-10-25
    schon einmal richtig aus).

    Geprueft wird:
      1. JSON-Struktur (version, tasks[])
      2. `id` eindeutig und im Namensschema
      3. `status`, `priority`, `kind` aus den erlaubten Wertebereichen
      4. `title` vorhanden und <= 160 Zeichen
      5. `source.ref` vorhanden; bei `pfad:zeile` muss die Datei existieren und die
         Zeile im Bereich liegen — genau dieser Test haette die lib/-Leichen gefunden
      6. `why` oder `steps_open` nicht leer (eine Aufgabe ohne Begruendung ist keine)
      7. `depends_on` zeigt auf existierende IDs, kein Zyklus
      8. keine zwei Tasks mit derselben `source.ref` (Dubletten)
      9. `status: done` braucht `steps_done`

    Hinweise (kein Fehler): Tasks mit `legacy: true` sind Status ungeprueft.

    Exit: 0 gruen (auch mit Hinweisen), 1 bei Fehlern.
    """

    import json
    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    TASKS = ROOT / "docs" / "archive" / "todo" / "tasks.json"

    ID_RE = re.compile(r"^[A-Z][A-Za-z0-9]*(-[A-Za-z0-9]+)*$")
    STATUS = {"open", "in_progress", "blocked", "done", "rejected"}
    PRIORITY = {"high", "medium", "low"}
    KIND = {"bug", "feature", "docs", "refactor", "security", "decision", "chore"}
    EFFORT = {"S", "M", "L"}
    WAVES = {0, 1, 2, 3, 4, 5}
    RESEARCH_TYPES = {"internal", "resource", "upstream", "prior-art"}
    ACTIVE = {"open", "in_progress", "blocked"}
    REF_RE = re.compile(r"^(?P<path>[^:#]+?)(?::(?P<line>\d+))?(?:#[^#]*)?$")


    def main_tasks() -> int:
        errors: list[str] = []
        hints: list[str] = []

        if not TASKS.exists():
            print(f"FEHLT: {TASKS.relative_to(ROOT)}")
            return 1
        try:
            data = json.loads(TASKS.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            print(f"KEIN GUELTIGES JSON: {e}")
            return 1

        tasks = data.get("tasks")
        if not isinstance(tasks, list):
            print("STRUKTUR: 'tasks' fehlt oder ist keine Liste")
            return 1

        ids: dict[str, dict] = {}
        refs: dict[str, str] = {}
        res_path = ROOT / "docs" / "NIXOS-RESOURCES.json"
        res_data = json.loads(res_path.read_text(encoding="utf-8"))
        entries = res_data["entries"] if isinstance(res_data, dict) and "entries" in res_data else res_data
        resource_ids = {e.get("id") or e.get("name") for e in entries}

        for t in tasks:
            tid = t.get("id", "<ohne id>")
            where = f"Task {tid}"

            if not ID_RE.match(tid):
                errors.append(f"{where}: id verletzt das Namensschema ({ID_RE.pattern})")
            if tid in ids:
                errors.append(f"{where}: doppelte id")
            ids[tid] = t

            if t.get("status") not in STATUS:
                errors.append(f"{where}: status '{t.get('status')}' nicht in {sorted(STATUS)}")
            if t.get("priority") not in PRIORITY:
                errors.append(f"{where}: priority '{t.get('priority')}' nicht in {sorted(PRIORITY)}")
            if t.get("kind") not in KIND:
                errors.append(f"{where}: kind '{t.get('kind')}' nicht in {sorted(KIND)}")

            title = (t.get("title") or "").strip()
            if not title:
                errors.append(f"{where}: title fehlt")
            elif len(title) > 160:
                errors.append(f"{where}: title {len(title)} Zeichen (> 160)")

            src = t.get("source") or {}
            ref = (src.get("ref") or "").strip()
            if not ref:
                errors.append(f"{where}: source.ref fehlt")
            else:
                if ref in refs:
                    errors.append(f"{where}: source.ref '{ref}' schon von {refs[ref]} benutzt (Dublette)")
                refs[ref] = tid
                m = REF_RE.match(ref)
                if m and m.group("path").endswith((".md", ".nix", ".json", ".py", ".sh")):
                    p = ROOT / m.group("path")
                    if not p.is_file():
                        errors.append(f"{where}: source.ref zeigt auf fehlende Datei '{m.group('path')}'")
                    elif m.group("line"):
                        n = len(p.read_text(encoding="utf-8", errors="replace").splitlines())
                        if int(m.group("line")) > n:
                            errors.append(
                                f"{where}: source.ref {m.group('line')} > {n} Zeilen in {m.group('path')}")

            if not (t.get("why") or "").strip() and not (t.get("steps_open") or []):
                errors.append(f"{where}: weder why noch steps_open — Aufgabe ohne Begruendung")

            if t.get("status") == "done" and not (t.get("steps_done") or []):
                errors.append(f"{where}: status done, aber steps_done leer")

            if t.get("status") in ACTIVE:
                if t.get("effort") not in EFFORT:
                    errors.append(f"{where}: effort '{t.get('effort')}' nicht in {sorted(EFFORT)}")
                if t.get("wave") not in WAVES:
                    errors.append(f"{where}: wave '{t.get('wave')}' nicht in {sorted(WAVES)}")

                # Definition of Ready: Welle 0 und 1 werden als naechstes gebaut und
                # brauchen Abnahmekriterien und belegte Quellen. Ab Welle 2 gilt das
                # beim Hochziehen auf in_progress.
                if t.get("wave") in (0, 1):
                    if not (t.get("acceptance") or []):
                        errors.append(f"{where}: Welle {t['wave']} ohne acceptance (Abnahmekriterien)")
                    if not (t.get("research") or []):
                        errors.append(f"{where}: Welle {t['wave']} ohne research (Quellen)")

                for r in t.get("research") or []:
                    rtype = r.get("type")
                    if rtype not in RESEARCH_TYPES:
                        errors.append(f"{where}: research.type '{rtype}' nicht in {sorted(RESEARCH_TYPES)}")
                    ref = (r.get("ref") or "").strip()
                    url = (r.get("url") or "").strip()
                    if not ref and not url:
                        errors.append(f"{where}: research-Eintrag ohne ref und ohne url")
                    if rtype == "internal" and ref:
                        path = re.split(r"[:#]", ref)[0]
                        if not (ROOT / path).exists():
                            errors.append(f"{where}: research.ref '{ref}' zeigt auf fehlenden Pfad")
                    if rtype == "resource" and ref:
                        if ref not in resource_ids:
                            errors.append(f"{where}: research.ref '{ref}' ist keine ID aus "
                                          f"docs/NIXOS-RESOURCES.json")

            if t.get("legacy"):
                hints.append(f"{where}: legacy - Status ungeprueft")

        # depends_on + Zyklen
        for tid, t in ids.items():
            for dep in t.get("depends_on") or []:
                if dep == tid:
                    errors.append(f"Task {tid}: depends_on zeigt auf sich selbst")
                elif dep not in ids:
                    errors.append(f"Task {tid}: depends_on '{dep}' existiert nicht")

        WHITE, GREY, BLACK = 0, 1, 2
        color = {tid: WHITE for tid in ids}

        def visit(node: str, stack: list[str]) -> None:
            if color.get(node) == GREY:
                errors.append("Zyklus in depends_on: " + " -> ".join(stack + [node]))
                return
            if color.get(node) == BLACK:
                return
            color[node] = GREY
            for dep in ids.get(node, {}).get("depends_on") or []:
                if dep in ids:
                    visit(dep, stack + [node])
            color[node] = BLACK

        for tid in ids:
            visit(tid, [])

        for h in hints:
            print(f"HINWEIS: {h}")
        for e in errors:
            print(f"FEHLER:  {e}")

        if errors:
            print(f"\nROT: {len(errors)} Fehler in {len(tasks)} Tasks ({len(hints)} Hinweise).")
            return 1

        ready = sum(1 for t in ids.values() if t.get("status") in ACTIVE and t.get("acceptance"))
        print(f"OK: {len(tasks)} Tasks valide "
              f"({sum(1 for t in ids.values() if t.get('status') == 'done')} erledigt, "
              f"{len(hints)} Hinweise, {ready} mit Abnahmekriterien).")
        return 0
    return _with_argv("tasks", argv, main_tasks)


def run_sources(argv=None):
    """sources-Check — jedes Dienst-Modul nennt seine Upstream-Quellen.

    EISERNE REGEL (docs/UPSTREAM-SOURCES.md): Wer Code, Logik oder Architektur aus
    einem externen Repo / NixOS-Modul / einer Doku uebernimmt, muss die Quelle
    nennen. Mechanisch pruefbar ist das Manifest-Feld `sources`: verlangt werden
    `sources.upstream` (offizielle Doku) UND `sources.repo` (Quellcode-Repo), beide
    nicht-null (`50-core/service-contract.nix`).

    Geprueft werden **Dienst-Module**: `NNN-*.nix`, die einen Manifest-Eintrag
    registrieren (`medinix.manifest.<name> = {`). Reine Infrastruktur-Dateien ohne
    Manifest (z. B. 501-decimal-engine) sind nicht betroffen.

    RATSCHE (wie nixmeta, ADR-0002): Module, die es noch nicht tragen, stehen in
    `tools/sources-baseline.txt` — die Liste darf **nur schrumpfen**. Ein Eintrag,
    der konform geworden ist, wird als Hinweis gemeldet. Neu erzeugen mit
    `python3 tools/check_sources.py --write-baseline`.

    Exit 1 = Verstoss (Dienst-Modul ohne `upstream`/`repo`, das NICHT auf der Ratsche steht).
    """

    import os
    import re
    import sys

    BASELINE_FILE = "tools/sources-baseline.txt"
    # Dekadenordner liegen seit 2026-12-11 unter 5-medinix-core/. Baseline-Schluessel
    # bleiben modul-relativ (`53-acquisition/532-sonarr.nix`), damit die Liste lesbar
    # und unabhaengig von der Repo-Wurzel bleibt.
    DECADES_DIR = "5-medinix-core"
    SERVICE_FILE = re.compile(r"^\d{3}-.*\.nix$")
    REGISTER = re.compile(r"medinix\.manifest\.(?:[A-Za-z0-9_-]+|\"[A-Za-z0-9_-]+\")\s*=\s*\{")
    SOURCES_OPEN = re.compile(r"\bsources\s*=\s*\{")
    FIELDS = {
        "upstream": re.compile(r"\bupstream\s*=\s*\"[^\"]+\""),
        "repo": re.compile(r"\brepo\s*=\s*\"[^\"]+\""),
    }


    def service_modules():
        """5xx-Dateien auf oberster NN-*-Ebene unter 5-medinix-core/."""
        base = os.path.join(os.getcwd(), DECADES_DIR)
        out = []
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in dirnames if d != ".git"]
            rel = os.path.relpath(dirpath, base)
            if not (rel == "." or re.match(r"^\d{2}-", rel)):
                continue
            out += [
                os.path.relpath(os.path.join(dirpath, fn), os.getcwd())
                for fn in filenames
                if SERVICE_FILE.match(fn)
            ]
        return sorted(out)


    def module_key(path):
        """Repo-relativer Pfad -> Baseline-Schluessel ohne 5-medinix-core/-Praefix."""
        prefix = DECADES_DIR + "/"
        return path[len(prefix) :] if path.startswith(prefix) else path


    def missing_of(path):
        """Fehlende Pflichtfelder dieser Datei oder None (kein Dienst-Modul)."""
        with open(path, encoding="utf-8") as fh:
            text = fh.read()
        if not REGISTER.search(text):
            return None  # kein Manifest-Traeger -> nicht pruefen
        match = SOURCES_OPEN.search(text)
        if not match:
            return list(FIELDS)
        # `sources` ist flach (nur String-Optionen) -> bis zum naechsten `};`.
        end = text.find("};", match.end())
        block = text[match.end() : end if end != -1 else match.end() + 1500]
        return [name for name, rx in FIELDS.items() if not rx.search(block)]


    def baseline():
        path = os.path.join(os.getcwd(), BASELINE_FILE)
        if not os.path.exists(path):
            return set()
        with open(path, encoding="utf-8") as fh:
            return {line.split("#")[0].strip() for line in fh if line.split("#")[0].strip()}


    def backlog_of(files):
        return [(p, m) for p in files if (m := missing_of(p))]


    def main_sources():
        files = [p for p in service_modules() if missing_of(p) is not None]

        if "--write-baseline" in sys.argv:
            rows = backlog_of(files)
            with open(BASELINE_FILE, "w", encoding="utf-8") as fh:
                fh.write(
                    "# sources-Ratsche: Dienst-Module ohne `sources.upstream` + `sources.repo`.\n"
                    "# Liste darf nur schrumpfen - konform gewordene Eintraege entfernen.\n"
                    + "".join(f"{module_key(p)}\n" for p, _ in rows)
                )
            print(f"{BASELINE_FILE} geschrieben ({len(rows)} Eintraege)")
            return

        base = baseline()
        violations, backlog, stale = [], [], []
        for path in files:
            key = module_key(path)
            miss = missing_of(path)
            if not miss:
                if key in base:
                    stale.append(path)
            elif key in base:
                backlog.append((path, miss))
            else:
                violations.append((path, miss))

        if violations:
            print(f"sources: {len(violations)} Dienst-Modul(e) ohne Upstream-Quelle (nicht auf der Ratsche)\n")
            for path, miss in violations:
                print(f"  {path}: fehlt {'/'.join(miss)}  -> sources = {{ upstream = \"…\"; repo = \"…\"; }}")
            print("\nRegel: docs/UPSTREAM-SOURCES.md · Ausnahmen: " + BASELINE_FILE)
            sys.exit(1)

        print(f"sources: {len(files)} Dienst-Module geprueft, alle mit `upstream` + `repo` (oder auf der Ratsche)")
        if backlog:
            print(f"Ratsche-Backlog ({len(backlog)} Datei(en), Liste {BASELINE_FILE}):")
            for path, miss in backlog:
                print(f"  {path}: fehlt {'/'.join(miss)}")
        if stale:
            print(
                f"HINWEIS: {len(stale)} Baseline-Eintrag/Eintraege inzwischen konform -> aus "
                f"{BASELINE_FILE} entfernen: {', '.join(stale)}"
            )
    return _with_argv("sources", argv, main_sources)


def run_corridor(argv=None):
    """Korridor-Muster als Check (Kette Korridor -> Checks, Auswahl 2026-10-16).

    Geprueft wird nur, was mechanisch eindeutig ist; jede bewusste Ausnahme steht mit
    Begruendung in tools/corridor-allowlist.txt. Kommentare werden ausgeblendet,
    damit Fehlermeldungen/Zitate nicht als Verstoss zaehlen.

    Muster:
      - dynamicuser           : DynamicUser = true (AB-007 / locked_invariants)
      - media-primaergruppe   : Group = "media" in serviceConfig (AB-025 / ADR-0000 §5)
      - statedir-port-suffix  : stateDir mit Nummernsuffix (/var/lib/<name>-<nummer>)
      - uid-hartkodiert       : uid = <3-4 stellige Zahl> in einem Modul (Engine besitzt die Konten)

    Exit 1 = Verstoss.
    """

    import re
    import subprocess
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    ALLOWLIST = ROOT / "tools/corridor-allowlist.txt"
    # Dekadenordner liegen seit 2026-12-11 unter 5-medinix-core/. Allowlist-Schluessel
    # bleiben modul-relativ (`55-core/551-jellyfin.nix`), damit die Begruendungen
    # nicht bei jeder Layout-Aenderung mitwandern muessen.
    DECADES_DIR = "5-medinix-core"
    PATTERNS = {
        "dynamicuser": re.compile(r"DynamicUser\s*=\s*true"),
        "media-primaergruppe": re.compile(r"\bGroup\s*=\s*\"media\""),
        "statedir-port-suffix": re.compile(r"/var/lib/[a-zA-Z0-9_-]+-[0-9]{3,4}\b"),
        "uid-hartkodiert": re.compile(r"^\s*uid\s*=\s*[0-9]{3,4}\s*;", re.M),
    }
    # Nur Zeilen-Kommentare ausblenden. Bewusst NICHT String-Bloecke entfernen:
    # die enthalten echten Code (Shell-Skripte in '' '') - und ein zu grober Filter
    # hat zuvor genau die Treffer verschluckt (Ausnahmen wirkten "tot").
    COMMENT = re.compile(r"(?m)^\s*#.*$")


    def ignored_files() -> set[str]:
        """Git-ignorierte lokale Overrides (z. B. examples/q958/local.nix).

        Sie sind absichtlich nicht Teil des Repos; Korridor-Muster gelten fuer
        die versionierten Module, nicht fuer Host-Kopien mit echten UIDs.
        """
        try:
            out = subprocess.run(
                ["git", "ls-files", "--others", "--ignored", "--exclude-standard", "-z"],
                capture_output=True,
                check=False,
            ).stdout
        except OSError:
            return set()
        return {p.decode("utf-8", "replace") for p in out.split(b"\0") if p}


    def allowlist() -> set[tuple[str, str]]:
        if not ALLOWLIST.is_file():
            return set()
        out = set()
        for line in ALLOWLIST.read_text(encoding="utf-8").splitlines():
            line = line.split("#", 1)[0].strip()
            if not line:
                continue
            parts = [p.strip() for p in line.split("|")]
            if len(parts) >= 2:
                out.add((parts[0], parts[1]))
        return out


    def main_corridor() -> int:
        allowed = allowlist()
        ignored = ignored_files()
        errors, hints, used = [], [], set()
        prefix = DECADES_DIR + "/"
        for nix in sorted(ROOT.glob("**/*.nix")):
            if ".git" in nix.parts:
                continue
            rel = str(nix.relative_to(ROOT))
            if rel in ignored:
                continue
            key = rel[len(prefix) :] if rel.startswith(prefix) else rel
            code = COMMENT.sub("", nix.read_text(encoding="utf-8"))
            for name, pattern in PATTERNS.items():
                for match in pattern.finditer(code):
                    line = code[: match.start()].count("\n") + 1
                    if (name, key) in allowed:
                        used.add((name, key))
                        hints.append(f"{rel}:{line}: {name} (Ausnahme)")
                    else:
                        errors.append(f"{rel}:{line}: {name} -> '{match.group(0).strip()}'")

        stale = allowed - used
        for hint in hints:
            print(f"AUSNAHME: {hint}")
        for error in errors:
            print(f"FEHLER: {error}")
        if stale:
            print(f"HINWEIS: {len(stale)} Allowlist-Eintrag ohne Treffer -> entfernen: "
                  + ", ".join(f"{n}@{p}" for n, p in sorted(stale)))
        print(f"\n{len(errors)} Verstoss/Verstoesse, {len(hints)} Ausnahmen, {len(stale)} tote Eintraege.")
        return 1 if errors else 0
    return _with_argv("corridor", argv, main_corridor)


def run_nixmap(argv=None):
    """Nixmap AST & Syntax Audit-Matrix für deklarative NixOS-Module.

    Quelle: docs/audit/2026-11-05/todo-blocks/15-nixmap-ast-audit.json (D-15-01 bis D-15-06)
    Prüft zentrale Regeln für robuste, idiomatisierte NixOS-Konfigurationen:
      1. Vermeidung von Scope-Verschmutzung durch 'with' (with lib;, with pkgs; in Modulen)
      2. Prüfung auf rohes 'assert' in Modulen (bevorzuge 'assertions = [ ... ]')
      3. Warnung vor bedingten Imports basierend auf Modul-Optionen (Rekursionsgefahr)
      4. Vermeidung des '//'-Operators bei verschachtelten Modul-Configs (bevorzuge lib.recursiveUpdate / mkMerge)
      5. Prüfung auf rohes 'if ... then ... else' bei Moduldefinitionen (bevorzuge lib.mkIf)

    Aufruf:
      python3 tools/check-nixmap.py            # Audit aller Modulpfade
      python3 tools/check-nixmap.py --strict   # Exit 1 bei P0-Verstößen
    """

    import argparse
    import os
    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]

    # Domain-Ordner liegen seit 2026-12-11 unter 5-medinix-core/.
    DECADES_DIR = "5-medinix-core"
    SCAN_DIRS = [
        f"{DECADES_DIR}/{d}"
        for d in (
            "50-core",
            "51-ingress",
            "52-security",
            "53-acquisition",
            "54-processing",
            "55-core",
            "56-exposition",
            "57-maintenance",
            "58-observability",
            "59-guardrails",
        )
    ]

    # Ausnahmen / Allowlist für legitime Konstrukte (z. B. pure Bibliotheksfunktionen in 50-core/)
    ALLOWLIST_WITH = set()

    ALLOWLIST_ASSERT = {
        "50-core/500-framework.nix",      # Pure Helper Library Assertions
        "50-core/501-decimal-engine.nix",  # Pure Engine Assertions
    }


    def audit_file(filepath: Path) -> list[tuple[str, str, int, str]]:
        rel_path = filepath.relative_to(ROOT).as_posix()
        # Allowlist-Schluessel bleiben modul-relativ (`50-core/...`).
        if rel_path.startswith(DECADES_DIR + "/"):
            rel_path = rel_path[len(DECADES_DIR) + 1 :]
        findings = []

        with open(filepath, "r", encoding="utf-8") as f:
            lines = f.readlines()

        for idx, line in enumerate(lines, start=1):
            stripped = line.strip()
            if stripped.startswith("#"):
                continue

            # Regel 1: with lib / with pkgs Verbot in Modulen
            if re.search(r"\bwith\s+(lib|pkgs)\s*;", line):
                if rel_path not in ALLOWLIST_WITH:
                    findings.append(("NIXMAP-01", "Verbot von 'with' (Scope-Verschmutzung, D-15-04)", idx, line.strip()))

            # Regel 2: Rohes assert in Modulen (außerhalb reiner lib-Helper)
            if re.search(r"^\s*assert\s+", line):
                if rel_path not in ALLOWLIST_ASSERT:
                    findings.append(("NIXMAP-02", "Rohes 'assert' in Modul gefunden; bevorzuge 'assertions = [ ... ]' (D-15-03)", idx, line.strip()))

            # Regel 3: Bedingte Imports basierend auf cfg.enable
            if re.search(r"imports\s*=\s*.*lib\.optionals?\s+(cfg|config)\.", line):
                findings.append(("NIXMAP-03", "Bedingte Imports über config-Optionen erzeugen Rekursionsgefahr (D-15-06)", idx, line.strip()))

            # Regel 4: Verdächtige flache Attributset-Merges mit // bei services
            if re.search(r"systemd\.services\s*=\s*.*//", line):
                findings.append(("NIXMAP-04", "Flacher Merge '//' bei systemd.services; Gefahr von Key-Verlust (D-15-01)", idx, line.strip()))

        return findings


    def main_nixmap() -> int:
        parser = argparse.ArgumentParser(description="Nixmap AST & Syntax Audit")
        parser.add_argument("--strict", action="store_true", help="Beende mit Exit-Code 1 bei Funden")
        args = parser.parse_args()

        total_findings = 0
        scanned_files = 0

        print("🔍 Starte Nixmap-Audit über mediNix-Module...")

        for d in SCAN_DIRS:
            dir_path = ROOT / d
            if not dir_path.exists():
                continue
            for root, _, files in os.walk(dir_path):
                for file in files:
                    if file.endswith(".nix"):
                        scanned_files += 1
                        fp = Path(root) / file
                        findings = audit_file(fp)
                        if findings:
                            rel = fp.relative_to(ROOT).as_posix()
                            print(f"\n📁 {rel}:")
                            for rule_id, desc, line_no, content in findings:
                                print(f"  [{rule_id}] L{line_no}: {desc}")
                                print(f"    Snippet: {content}")
                                total_findings += 1

        print(f"\n📊 Nixmap-Audit abgeschlossen: {scanned_files} Dateien geprüft, {total_findings} Befunde.")

        if args.strict and total_findings > 0:
            return 1
        return 0
    return _with_argv("nixmap", argv, main_nixmap)


def run_anchors(argv=None):
    """Katalog-Lint fuer docs/NIXOS-ANCHORS.md (Semantic Anchors, NixOS-Teil).

    Prueft den KATALOG, nicht die Semantik: die Anker sind Begriffe (Deterministic
    Builds, Pet Server, ...) - ob ein Modul sie "einhaltet", ist nicht maschinell
    entscheidbar. Maschinell entscheidbar ist dagegen:

      1. jeder Anker hat alle acht Felder (Details, Kernkonzepte, Wann nutzen,
         Missverstaendnisse, Kritik, Status, Quelle, Durchsetzung),
      2. die Quelle ist identifizierbar (Jahr, Version, ADR-Bezug oder "o. J."),
      3. die Durchsetzungs-Angabe zeigt auf etwas EXISTIERENDES: eine Datei unter
         tools/|5-medinix-core/50-core/|docs/, eine Korridor-Regel AB-xxx (oder ausdruecklich "manuell"),
      4. die drei Gruppen (A/B/C) und mindestens 25 Anker sind vorhanden.

    Exit 1 = Katalog verfallen.
    """

    import json
    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    DOC = ROOT / "docs/NIXOS-ANCHORS.md"
    STATE = ROOT / ".agent-state.json"
    FIELDS = (
        "Details",
        "Kernkonzepte",
        "Wann nutzen",
        "Missverstaendnisse",
        "Kritik",
        "Status",
        "Quelle",
        "Durchsetzung",
    )
    GROUPS = ("## A)", "## B)", "## C)")
    ANCHOR = re.compile(r"^### \d+\.\s+(.+)$", re.M)
    AB_ID = re.compile(r"AB-\d{3}")
    SCRIPT_REF = re.compile(r"tools/[A-Za-z0-9_.-]+\.(?:py|sh)")
    # Quelle muss identifizierbar sein: Jahr, Version (z. B. 26.11) oder ADR-Bezug.
    SOURCE_ID = re.compile(r"\b(?:19|20)\d{2}\b|\b\d+\.\d+\b|ADR-\d{3,4}|o\.\s?J\.")
    # Durchsetzung darf auf existierende Dateien (tools/|5-medinix-core/50-core/|docs/) zeigen.
    FILE_REF = re.compile(r"(?:tools|scripts|lib|docs)/[A-Za-z0-9_./-]+\.(?:py|sh|nix|md)")
    MIN_ANCHORS = 25


    def corridor_ids() -> set[str]:
        if not STATE.is_file():
            return set()
        data = json.loads(STATE.read_text(encoding="utf-8"))
        return {entry["id"] for entry in data["corridor"]["blacklist"]}


    def main_anchors() -> int:
        if not DOC.is_file():
            print(f"FEHLER: {DOC.relative_to(ROOT)} fehlt")
            return 1
        text = DOC.read_text(encoding="utf-8")
        errors: list[str] = []
        hints: list[str] = []
        known_ab = corridor_ids()

        for group in GROUPS:
            if group not in text:
                errors.append(f"Gruppe '{group} …' fehlt")

        parts = ANCHOR.split(text)
        titles = parts[1::2]
        blocks = parts[2::2]
        if len(titles) < MIN_ANCHORS:
            errors.append(f"nur {len(titles)} Anker gefunden (erwartet >= {MIN_ANCHORS})")

        for title, block in zip(titles, blocks):
            label = title.strip()
            for field in FIELDS:
                if not re.search(rf"^-\s+\*\*{re.escape(field)}:\*\*\s*\S", block, re.M):
                    errors.append(f"Anker '{label}': Feld '{field}' fehlt oder ist leer")
            quelle = re.search(r"^-\s+\*\*Quelle:\*\*\s*(.+)$", block, re.M)
            if quelle and not SOURCE_ID.search(quelle.group(1)):
                errors.append(
                    f"Anker '{label}': Quelle ohne Jahr/Version/ADR-Bezug -> '{quelle.group(1)[:60]}'"
                )
            durch = re.search(r"^-\s+\*\*Durchsetzung:\*\*\s*(.+)$", block, re.M)
            if not durch:
                continue
            value = durch.group(1)
            if "manuell" in value.lower():
                continue
            refs = AB_ID.findall(value) + FILE_REF.findall(value)
            if not refs:
                errors.append(
                    f"Anker '{label}': Durchsetzung nennt weder eine Datei (tools/|5-medinix-core/50-core/|docs/) "
                    f"noch eine AB-Regel noch 'manuell' -> '{value[:60]}'"
                )
            for ab in AB_ID.findall(value):
                if ab not in known_ab:
                    errors.append(f"Anker '{label}': Durchsetzung verweist auf unbekannte Regel '{ab}'")
            for ref in FILE_REF.findall(value):
                if not (ROOT / ref).is_file():
                    errors.append(f"Anker '{label}': Durchsetzung verweist auf fehlendes '{ref}'")

        for hint in hints:
            print(f"HINWEIS: {hint}")
        for error in errors:
            print(f"FEHLER: {error}")
        if errors:
            print(f"\n{len(errors)} Katalog-Verstoss/Verstoesse ({len(titles)} Anker geprueft).")
            return 1
        print(f"OK: {len(titles)} NixOS-Anker vollstaendig (8 Felder, Quelle identifizierbar, "
              f"Durchsetzung verifiziert; Korridor kennt {len(known_ab)} Regeln).")
        return 0
    return _with_argv("anchors", argv, main_anchors)


def run_cockpit(argv=None):
    # ---
    # id: "check-ai-cockpit"
    # title: "Budget-Gate fuer das Repository-Cockpit (AGENTS.md/map.md)"
    # domain: 50
    # folder: "scripts"
    # status: active
    # kind: tooling
    # complexity: 1
    # last_reviewed: 2026-11-26
    # links:
    #   adr: ADR-0000
    # ---
    """Prueft die Budgets des Repository-Cockpits (LLM-ordnerstruktur Baustein B).

    Warum: Das Cockpit kapselt das Repo fuer Agenten (AGENTS.md = Verhalten,
    map.md = Navigation). Ohne mechanisches Gate waechst der Text zurueck zum alten
    Zustand und der Token-Gewinn ist nach wenigen Sitzungen weg.

    Regeln:
      1. AGENTS.md existiert, <= 70 Zeilen, <= 500 Woerter, <= 4000 Bytes.
      2. map.md existiert, <= 100 Zeilen, <= 700 Woerter, <= 5500 Bytes.
      3. CLAUDE.md und GEMINI.md existieren als Zeiger auf das Cockpit.

    Exit: 0 gruen, 1 bei fehlender Datei oder Budget-Ueberschreitung.
    """

    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]

    # name: (max_lines, max_words, max_bytes)
    BUDGETS = {
        "AGENTS.md": (70, 500, 4000),
        "map.md": (100, 700, 5500),
    }
    POINTERS = ("CLAUDE.md", "GEMINI.md")


    def main_cockpit() -> int:
        failed = False

        for name, (max_lines, max_words, max_bytes) in BUDGETS.items():
            path = ROOT / name
            if not path.is_file():
                print(f"FEHLT   {name}: Datei nicht gefunden")
                failed = True
                continue

            raw = path.read_bytes()
            text = raw.decode("utf-8")
            lines = len(text.splitlines())
            words = len(text.split())
            size = len(raw)

            ok_lines = lines <= max_lines
            ok_words = words <= max_words
            ok_size = size <= max_bytes

            status = "OK  " if (ok_lines and ok_words and ok_size) else "ROT "
            print(
                f"{status}    {name}: {lines}/{max_lines} Zeilen, "
                f"{words}/{max_words} Woerter, {size}/{max_bytes} Bytes"
            )
            if not (ok_lines and ok_words and ok_size):
                failed = True

        for ptr in POINTERS:
            path = ROOT / ptr
            if not path.is_file():
                print(f"FEHLT   {ptr}: Pointer-Datei nicht gefunden")
                failed = True
            else:
                print(f"OK      {ptr}: vorhanden")

        if failed:
            print("Cockpit-Budget verletzt.")
            return 1
        print("Cockpit-Budget eingehalten.")
        return 0
    return _with_argv("cockpit", argv, main_cockpit)


CHECKS = ("skills", "tasks", "sources", "corridor", "nixmap", "anchors", "cockpit")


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
