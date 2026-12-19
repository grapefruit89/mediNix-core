#!/usr/bin/env -S python3 -B
# tool: nixmeta
# role: gate
# entry: python3 -B tools/checks/nixmeta.py
"""tools/checks/nixmeta.py — NIXMETA-Header, §14-Klassifikation und Dendritik-Gesetz.

Die Pruefungen sind unveraendert aus den frueheren Einzelwerkzeugen uebernommen
(nixmeta_check.py, check_dendritic.py); nur der Einstieg ist gebuendelt. Jede Funktion laeuft als eigener
Prozess (``python3 -B tools/checks/nixmeta.py <check>``), damit Exit-Codes und
``sys.exit``-Pfade exakt erhalten bleiben.

Kopfstandards: alle .nix-Dateien unter ``5-medinix-core/`` tragen das neue
Kopfschema aus ``docs/gesetz/05-profil.md`` §5 (nummerierte Module mit ``num``,
nicht-nummerierte Dateien und Beispiele ohne ``num``). Der Altbestand ausserhalb
dieses Bestands wird weiter gegen ADR-00-nixmeta-v3 geprueft.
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


def run_nixmeta(argv=None):
    """nixmeta-Check — prueft den YAML-Header JEDER .nix-Datei gegen ADR-00-nixmeta-v3.

    Regeln (docs/adr/ADR-00-nixmeta-v3-header.md):
      - Header beginnt in Zeile 1, ist in `# `-Kommentare gefasst und mit `# ---`
        eingefasst; nach Entfernen der `# `-Praefixe muss es gueltiges YAML sein.
      - Pflichtfelder: id, title, domain, folder, status, complexity, last_reviewed,
        links.adr.

    RATSCHE (bewusster, dokumentierter Scope — 2026-10-15): erzwungen werden der
    Header, die YAML-Gueltigkeit und die KERNfelder id/title/domain/last_reviewed
    plus die objektiv ableitbaren Regeln (id == Dateiname; domain == Ordnerpraefix
    in `NN-*`-Ordnern; Wertebereiche von status und complexity, sofern vorhanden).

    RATSCHE 2 (2026-10-16, ADR-00-nixmeta-v3 + Baustelle 7): fuer Dienst-Module
    (`NNN-*.nix`) sind ZUSAETZLICH Pflicht: `folder` (== Ordnername), `status`,
    `complexity`, `links.adr`.
      Upstream-Angaben (`upstream_github` | `upstream_docs` | `nixpkgs_attr`) sind laut
      ADR-00 **Extended Fields** ("For complex modules") und daher NICHT Pflicht - der
      Check meldet sie nur als Hinweis-Zeile.

    RATSCHE 3 (2026-11-04, ADR-0000 §14 "Datei-Klassifikation"): jede Datei wird per
    `classify()` genau einer Kategorie zugeordnet (Modul, Library, Engine, Package, Test,
    Root-Config, Tooling-Einstieg) oder einer Zone (`host-examples/**`, `docs/**/templates/**`).
    `kind:` ist Pflicht ausser bei Modul (NNN-Praefix) und in Zonen (dort verboten), und muss
    dem Ergebnis von `classify()` entsprechen. `folder:` muss bei JEDER Datei dem Verzeichnis
    relativ zur Wurzel entsprechen.

    stehen in `tools/gate-policy.json` — die Liste darf nur schrumpfen: ist ein
    Eintrag konform geworden, meldet der Check das als Hinweis. Neu erzeugen mit
    `python3 tools/nixmeta_check.py --write-baseline`.
    """
    import os
    import subprocess
    import re
    import sys

    import yaml

    CORE = ("id", "title", "domain", "last_reviewed")
    BASELINE_FILE = "tools/gate-policy.json"
    UPSTREAM_KEYS = ("upstream_github", "upstream_docs", "nixpkgs_attr")
    DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
    STATUS = {"active", "deprecated", "draft", "example", "template"}
    FENCE = "# ---"

    # --- ADR-0000 §14 Datei-Klassifikation (Ratsche 3) ---------------------------
    # Reihenfolge ist bindend: explizite Listen VOR den Mustern, weil
    # `50-foundation/501-decimal-engine.nix` Engine- UND Modulform erfuellt und
    # `tools/repl.nix` Tooling- UND Libraryform (ADR-0000 §14.4.1).
    # Seit 2026-12-11 liegen die Dekadenordner unter `5-medinix-core/`
    # (ADR-0000 Art. 4 Abs. 4). Klassifikation und explizite Dateilisten beziehen
    # sich weiterhin auf den Pfad RELATIV zur Dekaden-Wurzel.
    DECADES_DIR = "5-medinix-core"

    ROOT_FILES = {"flake.nix", "default.nix"}
    ENGINE_FILES = {"50-foundation/501-decimal-engine.nix", "lib/service-contract.nix"}
    TOOLING_FILES = {"tools/repl.nix"}
    # NNN-Dateien, die trotz Praefix eine BIBLIOTHEK sind (kein Dienst, keine Unit):
    # sie tragen `kind: library` statt gar keinem `kind:`.
    LIBRARY_FILES = {"lib/framework.nix", "50-foundation/503-policies.nix"}
    MODULE_RE = re.compile(r"^[0-9]{2}-[^/]+/[0-9]{3}-.*\.nix$")
    LIBRARY_RE = re.compile(r"^[0-9]{2}-[^/]+/[^/]+\.nix$")
    PACKAGE_RE = re.compile(r"^packages/[^/]+/[^/]+\.nix$")
    # Tests liegen neben dem Vertrag, den sie pruefen (50-foundation/registry.nix).
    # Sie passen auf LIBRARY_RE, deshalb explizit VOR den Mustern - wie
    # ENGINE_FILES/TOOLING_FILES oben.
    TEST_FILES = {
        "50-foundation/506-smoke-tests.nix",
    }

    # Kategorie -> erwarteter `kind:`-Wert. Kategorien, die hier NICHT stehen, tragen
    # kein `kind:`: `module` (der NNN-Praefix ist die Aussage) und die beiden Zonen.
    KIND_OF = {
        "library": "library",
        "engine": "engine",
        "package": "package",
        "test": "test",
        "root-config": "root-config",
        "tooling": "tooling",
    }


    def module_path(path):
        """Pfad relativ zur Dekaden-Wurzel (`5-medinix-core/`), sonst unveraendert."""
        p = path.replace("\\", "/")
        if p == DECADES_DIR:
            return "."
        prefix = DECADES_DIR + "/"
        return p[len(prefix) :] if p.startswith(prefix) else p


    def classify(path):
        """Liefert die §14-Kategorie: eine von sieben, `zone:<status>` oder `unklassifiziert`."""
        p = module_path(path)
        if p in ROOT_FILES:
            return "root-config"
        if p in ENGINE_FILES:
            return "engine"
        if p in TOOLING_FILES:
            return "tooling"
        if p in LIBRARY_FILES:
            return "library"
        if p in TEST_FILES:
            return "test"
        if MODULE_RE.match(p):
            return "module"
        if LIBRARY_RE.match(p):
            return "library"
        if PACKAGE_RE.match(p):
            return "package"
        # host-examples/** (unter der Dekaden-Wurzel): Vorlagen, die bewusst
        # NICHT in den Default-Modulen haengen, aber von `nix flake check`
        # gebaut werden.
        if p.startswith("tools/"):
            return "tooling"
        if p.startswith("host-examples/"):
            return "zone:example"
        if p.startswith("docs/") and "/templates/" in p:
            return "zone:template"
        return "unklassifiziert"


    def ignored_files() -> set:
        """Git-ignorierte Pfade (lokale Overrides wie
        `5-medinix-core/host-examples/q958/local.nix`).

        Solche Dateien sind absichtlich nicht Teil des Repos: kein Header, keine
        Historie. Sie werden von den Gates uebersprungen, nicht bewertet.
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


    def nix_files():
        out = []
        ignored = ignored_files()
        for dirpath, dirnames, filenames in os.walk(os.getcwd()):
            dirnames[:] = [d for d in dirnames if d != ".git"]
            rel = os.path.relpath(dirpath, os.getcwd())
            # Eingelagertes (Ausgemustertes) wird NICHT gegated: docs/audit/, docs/archive/.
            # Batches/ enthaelt nur Symlinks auf Quellen - deren Header werden am
            # Originalschauplatz geprueft, nicht am Verweis.
            if (
                rel.startswith("docs/audit")
                or rel.startswith("docs/archive")
                or rel.startswith("Batches")
                or rel.startswith("tools/gesetz")
            ):
                continue
            out += [
                os.path.relpath(os.path.join(dirpath, fn), os.getcwd())
                for fn in filenames
                if fn.endswith(".nix")
                and os.path.relpath(os.path.join(dirpath, fn), os.getcwd()) not in ignored
            ]
        return sorted(out)


    def header_of(path):
        """Liefert (yaml-block, fehler) — genau eines von beiden ist None."""
        with open(path, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
        if not lines or lines[0].strip() != FENCE:
            return None, f"Header fehlt: Zeile 1 muss `{FENCE}` sein"
        for i, line in enumerate(lines[1:], start=1):
            if line.strip() == FENCE:
                return [re.sub(r"^# ?", "", x) for x in lines[1:i]], None
        return None, f"Header nicht geschlossen: die zweite `{FENCE}`-Zeile fehlt"


    def gesetz_module(path):
        """Nummerierte Module unter 5-medinix-core/ folgen dem Gesetz-Kopfschema."""
        return bool(MODULE_RE.match(module_path(path)))


    def gesetz_core_file(path):
        """Alle .nix-Dateien unter 5-medinix-core/ folgen dem neuen Kopfschema."""
        return path.replace("\\", "/").startswith("5-medinix-core/")


    _gesetz_cache = {}

    def gesetz_context():
        """Laedt Profil + Pruefer-Helfer aus tools/gesetz (Muster aus 05-profil.md)."""
        if "ctx" not in _gesetz_cache:
            try:
                gesetz_dir = _THIS_FILE.parents[2] / "tools" / "gesetz"
                if str(gesetz_dir) not in sys.path:
                    sys.path.insert(0, str(gesetz_dir))
                import pruefer

                _gesetz_cache["ctx"] = (pruefer, pruefer.lies_profil(), None)
            except (ImportError, OSError, ValueError, SystemExit) as exc:
                _gesetz_cache["ctx"] = (
                    None,
                    None,
                    f"Gesetz-Pruefer/Profil nicht ladbar: {exc}",
                )
        return _gesetz_cache["ctx"]


    def check_gesetz_header(path, data, block, require_num=True):
        """Prueft das Kopf-Schema aus docs/gesetz/05-profil.md §5 (fail-closed)."""
        bad = []
        pruefer, profil, err = gesetz_context()
        if err:
            return [err], [], []
        pflicht = [name for name, muss in profil["kopffelder"] if muss]
        ordnung = profil.get("kopf_ordnung") or [name for name, _ in profil["kopffelder"]]
        if not require_num:
            pflicht = [name for name in pflicht if name != "num"]
            ordnung = [name for name in ordnung if name != "num"]
        muster = profil.get("kopfmuster") or {}
        zahlen = profil.get("kopfzahlen") or {}
        formen = profil.get("changelog_formen") or ()
        ist_host_example = path.replace("\\", "/").startswith(
            "5-medinix-core/host-examples/"
        )

        namen = []
        for line in block:
            m = re.match(r"^([A-Za-z_]+):\s*(.*)$", line)
            if not m:
                if line.strip():
                    bad.append(f"Kopfzeile nicht als `Schluessel: Wert` lesbar: {line!r}")
                continue
            name, wert = m.group(1), m.group(2).strip()
            namen.append(name)
            if name not in ordnung:
                bad.append(f"unbekanntes Kopf-Feld `{name}:` (05-profil.md §5)")
            elif wert == "":
                bad.append(f"Kopf-Feld `{name}:` ohne Wert")
        for name in sorted({n for n in namen if namen.count(n) > 1}):
            bad.append(f"Kopf-Feld `{name}:` doppelt")
        bekannt = [n for n in namen if n in ordnung]
        soll = [n for n in ordnung if n in bekannt]
        if bekannt != soll:
            bad.append("Feldreihenfolge weicht von docs/gesetz/05-profil.md §5 ab")

        for feld in pflicht:
            if not data.get(feld):
                bad.append(f"Pflichtfeld `{feld}:` fehlt")
        if require_num and not data.get("num"):
            bad.append("Pflichtfeld `num:` fehlt")

        for feld in (
            "id",
            "kind",
            "num",
            "title",
            "status",
            "upstream",
            "changelog",
            "version_source",
            "package",
            "unit_producer",
        ):
            wert = data.get(feld)
            if wert in (None, ""):
                continue
            text = str(wert).strip()
            muster_wert = muster.get(feld)
            if feld == "num" and not require_num:
                continue
            if (
                feld == "status"
                and ist_host_example
                and text == "example"
            ):
                pass
            elif muster_wert and not re.fullmatch(muster_wert, text):
                bad.append(f"`{feld}: {text}` verletzt Muster aus 05-profil.md §5")
            if feld == "upstream" and pruefer.UPSTREAM_PLATZHALTER.match(text):
                bad.append("`upstream:` ist ein Platzhalter (example.com/localhost)")

        up = str(data.get("upstream") or "").strip()
        ch = str(data.get("changelog") or "").strip()
        vs = str(data.get("version_source") or "").strip()
        if up and up != "intern":
            if not ch:
                bad.append("Pflichtfeld `changelog:` fehlt (upstream != intern)")
            if not vs:
                bad.append("Pflichtfeld `version_source:` fehlt (upstream != intern)")
            if vs == "github-release" and not (
                pruefer._github_repo(up) or pruefer._github_repo(ch)
            ):
                bad.append(
                    "`version_source: github-release` ohne GitHub-Repo in upstream/changelog"
                )
        if ch and not pruefer._ist_changelog(ch, formen):
            bad.append("`changelog:` endet nicht auf eine Changelog-Form")

        kind_wert = str(data.get("kind") or "").strip()
        erlaubte_kinds = {"module", "library", "tool", "data", "doc"}
        if kind_wert and kind_wert not in erlaubte_kinds:
            bad.append(
                f"`kind: {kind_wert}` ungueltig (erlaubt: {', '.join(sorted(erlaubte_kinds))})"
            )
        if require_num:
            if kind_wert and kind_wert != "module":
                bad.append(f"`kind: {kind_wert}` in nummerierter Datei — erwartet `module`")
        else:
            if kind_wert == "module":
                bad.append("`kind: module` ohne num — Module brauchen eine Nummer")
            if data.get("num") not in (None, ""):
                bad.append(f"`kind: {kind_wert or 'unbekannt'}` darf kein `num:` tragen")

        anker = data.get("anchors")
        if anker is not None:
            if not isinstance(anker, list):
                bad.append("`anchors:` muss eine Liste sein")
            else:
                alo, ahi = zahlen.get("anchors", (1, 4))
                if not alo <= len(anker) <= ahi:
                    bad.append(f"`anchors:` {len(anker)} Eintraege (erlaubt {alo}-{ahi})")
                if len(set(map(str, anker))) != len(anker):
                    bad.append("`anchors:` doppelt")
                if any(not isinstance(a, str) or not a.strip() for a in anker):
                    bad.append("`anchors:` enthaelt leeren oder nicht-textlichen Eintrag")

        links = data.get("links")
        if links is not None:
            if not isinstance(links, list):
                bad.append("`links:` muss eine Liste sein")
            else:
                llo, lhi = zahlen.get("links", (1, 8))
                if not llo <= len(links) <= lhi:
                    bad.append(f"`links:` {len(links)} Eintraege (erlaubt {llo}-{lhi})")
                if len(set(map(str, links))) != len(links):
                    bad.append("`links:` doppelt")
                for url in links:
                    if muster.get("links") and not re.fullmatch(
                        muster["links"], str(url)
                    ):
                        bad.append(f"`links:` keine URL {url!r}")
                    elif pruefer.UPSTREAM_PLATZHALTER.match(str(url)):
                        bad.append(f"`links:` Platzhalter {url!r}")

        if require_num:
            stem = os.path.basename(path)[:-4]
            iid = str(data.get("id") or "").strip()
            num = str(data.get("num") or "").strip()
            if iid and num and stem != f"{num}-{iid}":
                bad.append(f"Dateiname `{stem}` != `{num}-{iid}` (num + id)")
            try:
                num_i = int(num)
            except ValueError:
                num_i = None
            if num_i is not None:
                soll_ordner = (profil.get("ordner") or {}).get((num_i // 10) % 10)
                ist_ordner = os.path.basename(os.path.dirname(path))
                if soll_ordner and ist_ordner != soll_ordner:
                    bad.append(f"Ordner `{ist_ordner}` != Profil `{soll_ordner}`")
        return bad, [], []


    def baseline():
        """Eintraege aus tools/gate-policy.json -> nixmeta_baseline."""
        return set(_policy("nixmeta_baseline", []))


    def as_int(value):
        try:
            return int(value)
        except (TypeError, ValueError):
            return None


    def check(path):
        """Liefert (harte Verstoesse, Ratsche-Luecken) fuer diese Datei."""
        bad = []
        missing = []
        optional = []
        block, err = header_of(path)
        if err:
            return [err], [], []
        try:
            data = yaml.safe_load("\n".join(block))
        except yaml.YAMLError as exc:
            first = str(exc).splitlines()[0]
            return [f"Header ist kein gueltiges YAML: {first}"], [], []
        if not isinstance(data, dict):
            return ["Header ist kein YAML-Mapping (Schluessel: Wert)"], [], []

        if gesetz_core_file(path):
            return check_gesetz_header(path, data, block, require_num=gesetz_module(path))

        for key in CORE:
            if data.get(key) in (None, ""):
                bad.append(f"Pflichtfeld `{key}:` fehlt")

        # ADR-0000 §14: Datei-Klassifikation (Ratsche 3)
        category = classify(path)
        kind = data.get("kind")
        kind_str = str(kind).strip() if kind not in (None, "") else None
        if category == "unklassifiziert":
            bad.append("§14: Datei passt in keine Kategorie (ADR-0000 §14.1)")

        stem = os.path.basename(path)[:-4]
        # Regel: bei `NNN-service.nix` MUSS die id dem Dateinamen entsprechen (der
        # Dezimalrahmen macht sie eindeutig). Bei anderen Dateien (default.nix,
        # flake.nix, Beispiele) gibt es keinen eindeutigen Dateinamen - dort ist die
        # id ein sprechender Bezeichner (z. B. "arr-provision" fuer
        # packages/arr-provision/default.nix), nur nicht leer.
        if re.match(r"^\d{3}-", stem):
            if data.get("id") not in (None, "") and str(data["id"]) != stem:
                bad.append(f"`id: {data['id']}` != Dateiname `{stem}`")

        reviewed = str(data.get("last_reviewed", ""))
        if reviewed and not DATE.match(reviewed):
            bad.append(f"`last_reviewed: {reviewed}` ist kein YYYY-MM-DD")

        status = data.get("status")
        if status is not None and str(status) not in STATUS:
            bad.append(f"`status: {status}` nicht in {sorted(STATUS)}")

        norm_path = path.replace("\\", "/")
        zone_path = module_path(norm_path)
        if zone_path.startswith("host-examples/"):
            if status != "example":
                bad.append(
                    f"`status: {status}` != `example` (Zonenregel host-examples/**)"
                )
            if kind_str is not None:
                bad.append(
                    f"§14.2: `kind: {kind_str}` ist in der Zone host-examples/** verboten "
                    "(die Zone ist die Aussage)"
                )
        elif norm_path.startswith("docs/") and "/templates/" in norm_path:
            if status != "template":
                bad.append(f"`status: {status}` != `template` (Zonenregel docs/**/templates/**)")
            if kind_str is not None:
                bad.append(
                    f"§14.2: `kind: {kind_str}` ist in der Zone docs/**/templates/** verboten "
                    "(die Zone ist die Aussage)"
                )
        elif kind_str is not None and category == "module":
            bad.append(
                f"§14.3: `kind: {kind_str}` ist bei Modul verboten "
                "(der NNN-Praefix traegt die Aussage)"
            )

        # ADR-0000 §14.3: `kind:` ist Pflicht ausser bei Modul und in Zonen.
        if category in KIND_OF:
            expected = KIND_OF[category]
            if kind_str is None:
                bad.append(f"§14.3: Pflichtfeld `kind:` fehlt (Kategorie {category} -> `{expected}`)")
            elif kind_str != expected:
                bad.append(f"§14.3: `kind: {kind_str}` != `{expected}` (Kategorie {category})")

        if data.get("complexity") is not None:
            complexity = as_int(data["complexity"])
            if complexity is None or not 1 <= complexity <= 5:
                bad.append(f"`complexity: {data['complexity']}` nicht im Bereich 1..5")

        if re.match(r"^\d{3}-", stem):
            folder = data.get("folder")
            dirname = os.path.basename(os.path.dirname(path))
            if folder in (None, ""):
                missing.append("Pflichtfeld `folder:` fehlt")
            elif str(folder) != dirname:
                missing.append(f"`folder: {folder}` != Ordnername `{dirname}`")
            if data.get("status") in (None, ""):
                missing.append("Pflichtfeld `status:` fehlt")
            if data.get("complexity") in (None, ""):
                missing.append("Pflichtfeld `complexity:` fehlt")
            links = data.get("links")
            if not isinstance(links, dict) or not str(links.get("adr", "")).strip():
                missing.append("Pflichtfeld `links.adr:` fehlt")
            # ADR-00: upstream_* sind Extended Fields ("For complex modules"), nicht
            # Pflicht. Sie werden als Hinweis gemeldet, nicht als Verstoss.
            if not any(data.get(k) for k in UPSTREAM_KEYS):
                optional.append("ohne Upstream-Spur (optional laut ADR-00)")

        # ADR-0000 §14.4.4: `folder:` == Verzeichnis relativ zur Wurzel — fuer ALLE
        # Dateien. NNN-Module sind oben schon geprueft (dort genuegt der Ordnername,
        # weil sie immer auf Ebene 1 liegen); hier die uebrigen.
        #
        # Seit dem Umzug 2026-12-11 liegt die Wurzel der Module in `5-medinix-core/`.
        # `folder:` bleibt deshalb relativ zur MODUL-Wurzel (`50-foundation`), nicht relativ
        # zum Repo — sonst muesste jeder der ~80 Header nur wegen des Layouts
        # umgeschrieben werden, ohne dass sich die Aussage aendert.
        if not re.match(r"^\d{3}-", stem):
            folder = data.get("folder")
            rel_dir = module_path(os.path.dirname(path)) or "."
            if folder in (None, ""):
                bad.append("§14.4: Pflichtfeld `folder:` fehlt")
            elif str(folder).strip() != rel_dir:
                bad.append(f"§14.4: `folder: {folder}` != Verzeichnis `{rel_dir}`")

        domain = data.get("domain")
        if domain is not None:
            parent = os.path.dirname(path)
            prefix = re.match(r"^(\d{2})-", os.path.basename(parent)) if parent else None
            if prefix is None:
                if as_int(domain) is None:
                    bad.append(f"`domain: {domain}` ist keine 2-stellige Zahl")
            elif as_int(domain) != int(prefix.group(1)):
                bad.append(
                    f"`domain: {domain}` != Ordnerpraefix {int(prefix.group(1))} ({parent}/)"
                )
        return bad, missing, optional


    def backlog_of(files):
        out = []
        for path in files:
            bad, missing, _ = check(path)
            if not bad and missing:
                out.append((path, missing))
        return out


    def check_registry(files):
        """Prueft registry.json (SSOT) gegen die Nix-Koepfe (kind/id/num)."""
        import json as _json

        probleme = []
        reg_path = Path.cwd() / "5-medinix-core" / "50-foundation" / "registry.json"
        if not reg_path.is_file():
            return [f"registry.json fehlt: {reg_path}"]
        try:
            reg = _json.loads(reg_path.read_text(encoding="utf-8"))
        except Exception as exc:
            return [f"registry.json nicht lesbar: {exc}"]
        if not isinstance(reg, dict):
            return ["registry.json: Wurzel ist kein Objekt"]
        if reg.get("schemaVersion") != 1:
            probleme.append("registry.json: schemaVersion != 1")
        services = reg.get("services")
        if not isinstance(services, dict):
            return probleme + ["registry.json: services fehlt oder ist kein Objekt"]

        erlaubte_transports = {"tcp", "uds", "none"}
        erlaubte_modes = {"stateful", "stateless"}
        erlaubte_realizations = {"module", "factory", "external"}
        pflichtfelder = ("num", "id", "unitName", "transport", "stateMode", "realization")
        verboten = ("port", "uid", "gid", "primaryGid", "ip", "stateDir", "file", "folder", "path", "kind")
        seen_nums = {}
        service_by_num = {}
        for key, eintrag in services.items():
            if not isinstance(eintrag, dict):
                probleme.append(f"registry.json services.{key}: kein Objekt")
                continue
            for feld in pflichtfelder:
                if feld not in eintrag or eintrag.get(feld) in (None, ""):
                    probleme.append(f"registry.json services.{key}: Pflichtfeld `{feld}` fehlt")
            for feld in verboten:
                if feld in eintrag:
                    probleme.append(f"registry.json services.{key}: verbotenes/abgeleitetes Feld `{feld}`")
            if eintrag.get("id") != key:
                probleme.append(f"registry.json services.{key}: id `{eintrag.get('id')}` != Schluessel")
            transport = eintrag.get("transport")
            if transport not in erlaubte_transports:
                probleme.append(f"registry.json services.{key}: transport `{transport}` ungueltig")
            mode = eintrag.get("stateMode")
            if mode not in erlaubte_modes:
                probleme.append(f"registry.json services.{key}: stateMode `{mode}` ungueltig")
            realization = eintrag.get("realization")
            if realization not in erlaubte_realizations:
                probleme.append(f"registry.json services.{key}: realization `{realization}` ungueltig")
            num = eintrag.get("num")
            if not isinstance(num, int) or not 500 <= num <= 599:
                probleme.append(f"registry.json services.{key}: num `{num}` ungueltig")
            else:
                if num in seen_nums:
                    probleme.append(
                        f"registry.json: num {num} doppelt (`{seen_nums[num]}` und `{key}`)"
                    )
                seen_nums[num] = key
                service_by_num[num] = (key, eintrag)

        # Koepfe aller 5-medinix-core-.nix-Dateien einsammeln
        koepfe = {}
        for path in files:
            norm = path.replace("\\", "/")
            if not norm.startswith("5-medinix-core/"):
                continue
            block, err = header_of(path)
            if err:
                continue
            try:
                daten = yaml.safe_load("\n".join(block))
            except Exception:
                continue
            if isinstance(daten, dict):
                koepfe[norm] = daten

        for path, daten in sorted(koepfe.items()):
            kind = str(daten.get("kind") or "").strip()
            if kind not in ("module", "library", "tool", "data", "doc"):
                probleme.append(f"{path}: `kind` fehlt oder ist ungueltig (`{kind}`)")
                continue
            num = daten.get("num")
            iid = str(daten.get("id") or "")
            if kind == "module":
                if not isinstance(num, int):
                    probleme.append(f"{path}: kind=module ohne num")
                    continue
                if num in service_by_num:
                    dienst_key, dienst = service_by_num[num]
                    if iid != str(dienst.get("id")):
                        probleme.append(
                            f"{path}: Header-id `{iid}` != Registry-id `{dienst.get('id')}` (num {num})"
                        )
                    if dienst.get("realization") != "module":
                        probleme.append(
                            f"{path}: Modul existiert, Registry-Dienst `{dienst_key}` hat aber realization=`{dienst.get('realization')}`"
                        )
            else:
                if num not in (None, ""):
                    probleme.append(f"{path}: kind={kind} darf kein `num` tragen")

        # Jeder Registry-Dienst mit realization=module braucht genau ein Modul.
        for key, eintrag in sorted(services.items()):
            if not isinstance(eintrag, dict):
                continue
            if eintrag.get("realization") != "module":
                continue
            num = eintrag.get("num")
            iid = str(eintrag.get("id"))
            treffer = [
                path
                for path, daten in koepfe.items()
                if daten.get("kind") == "module"
                and daten.get("num") == num
                and str(daten.get("id")) == iid
            ]
            if len(treffer) != 1:
                probleme.append(
                    f"registry.json services.{key}: realization=module braucht genau 1 Modul mit num={num}/id={iid} (gefunden: {len(treffer)})"
                )
        return probleme

    def main_nixmeta():
        if "--write-baseline" in sys.argv:
            base = baseline()
            rows = sorted(str(p) for p, _ in backlog_of(nix_files()))
            _write_policy("nixmeta_baseline", rows)
            print(f"gate-policy.json:nixmeta_baseline geschrieben ({len(base)} alte -> {len(rows)} aktuelle Eintraege)")
            return

        files = nix_files()
        base = baseline()
        violations, backlog, stale = [], [], []
        registry_probleme = check_registry(files)
        if registry_probleme:
            violations.append(("5-medinix-core/50-foundation/registry.json", registry_probleme))
        ohne_upstream = []
        for path in files:
            bad, missing, opt = check(path)
            if opt:
                ohne_upstream.append(path)
            if bad:
                violations.append((path, bad))
            elif missing and path in base:
                backlog.append((path, missing))
            elif missing:
                violations.append((path, missing))
            elif path in base:
                stale.append(path)
        if violations:
            total = sum(len(v) for _, v in violations)
            print(f"nixmeta: {total} Verstoss/Verstoesse in {len(violations)}/{len(files)} Dateien\n")
            for path, msgs in violations:
                print(f"  {path}")
                for msg in msgs:
                    print(f"      {msg}")
            print(
                "\nRegeln: docs/gesetz/05-profil.md §5 (5-medinix-core) und "
                "docs/adr/ADR-00-nixmeta-v3-header.md (Altbestand ausserhalb)"
            )
            sys.exit(1)
        print(f"nixmeta: {len(files)} .nix-Dateien konform")
        if ohne_upstream:
            print(
                f"Hinweis: {len(ohne_upstream)} Dienst-Modul(e) ohne Upstream-Spur - "
                f"optional laut ADR-00 ('Extended Fields'), kein Verstoss."
            )
        if backlog:
            print(f"Ratsche-Backlog ({len(backlog)} Datei(en), Liste {BASELINE_FILE}):")
            for path, msgs in backlog:
                print(f"  {path}: {'; '.join(msgs)}")
        if stale:
            print(
                f"HINWEIS: {len(stale)} Baseline-Eintrag/Eintraege inzwischen konform -> aus "
                f"{BASELINE_FILE} entfernen: {', '.join(stale)}"
            )
    return _with_argv("nixmeta", argv, main_nixmeta)


def run_dendritic(argv=None):
    """dendritic_check — das Architektur-Gesetz (ADR-0000 §16), mechanisch geprueft.

    Leitsatz: **Dendritisch > Konsolidierung > Splitterdateien.**
    (Fachliche Selbststaendigkeit schlaegt Dateigroessen-Optimierung; Atomaritaet
    schlaegt Fragmentierung.)

    Artikel I   Ein Programm = eine Datei. Eine Moduldatei `5X-*/NNN-*.nix`
                registriert hoechstens EINEN Dienst — gezaehlt werden sowohl
                literale `medinix.manifest.<name> = {`-Eintraege als auch die
                `name = "..."`-Aufrufe der Arr-Factory.
    Artikel II  Keine Splitterdateien (`*-options.nix`, `*-systemd.nix`,
                `*-firewall.nix`, ...) und keine Modul-Importe: alles, was exklusiv
                zu einem Programm gehoert, bleibt in seiner Datei; geteilte Mechanik
                ist eine explizite `kind: library`-Datei.
    Artikel III Einzige Ausnahme ist das untrennbare Arr-Kern-Trio
                `53-acquisition/531-core-arrs.nix` (Sonarr/Radarr/Prowlarr).

    Exit 1 = Verstoss. Die Ausnahme steht als Konstante im Code, nicht in einer
    Konfigurationsdatei: ein zweites Buendel ist damit automatisch rot.
    """

    import re
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    DECADES = ROOT / "5-medinix-core"

    MODULE_DIR = re.compile(r"^\d{2}-")
    MODULE_FILE = re.compile(r"^\d{3}-.*\.nix$")

    # Artikel I: Dienst-Registrierungen einer Datei
    MANIFEST = re.compile(r'medinix\.manifest\.(?:([A-Za-z0-9_-]+)|"([A-Za-z0-9_-]+)")\s*=\s*\{')
    ARR_FACTORY_CALL = re.compile(r"\./arr-factory\.nix\b")
    ARR_NAME = re.compile(r'(?m)^\s*name = "([a-z0-9][a-z0-9-]*)";')

    # Artikel III: die eine erlaubte Ausnahme
    TRIO_FILE = Path("53-acquisition/531-core-arrs.nix")
    TRIO = {"sonarr", "radarr", "prowlarr"}

    # Artikel II: verbotene Splitter-Endungen fuer Moduldateien
    SPLITTER = re.compile(
        r"-(?:options|systemd|units|firewall|network|config|settings|hardening)\.nix$"
    )

    # Artikel II: geteilte Mechanik, die ein Modul importieren darf
    LIBRARY_MODULES = {"framework", "503-policies", "506-smoke-tests"}

    MODULE_IMPORT = re.compile(r"\./(\d{3}-[a-z0-9-]+)\.nix")


    def module_files():
        out = []
        for path in sorted(DECADES.glob("[0-9][0-9]-*/*.nix")):
            if MODULE_DIR.match(path.parent.name) and MODULE_FILE.match(path.name):
                out.append(path)
        return out


    def services_of(text):
        """Dienste, die diese Datei registriert (literal + Arr-Factory)."""
        found = {a or b for a, b in MANIFEST.findall(text)}
        if ARR_FACTORY_CALL.search(text):
            found |= set(ARR_NAME.findall(text))
        return found


    def main_dendritic():
        violations = []
        checked = 0

        for path in module_files():
            rel = path.relative_to(DECADES)
            text = path.read_text(encoding="utf-8")
            checked += 1

            # ── Artikel II: Splitterdateien ────────────────────────────────────
            if SPLITTER.search(path.name):
                violations.append(
                    f"{rel}: Splitterdatei (Artikel II) — ein Programm bleibt in EINER Datei, "
                    "geteilte Mechanik gehoert in eine `kind: library`-Datei"
                )

            # ── Artikel I: hoechstens ein Dienst pro Datei ─────────────────────
            services = services_of(text)
            if len(services) > 1:
                if rel == TRIO_FILE:
                    if services != TRIO:
                        violations.append(
                            f"{rel}: Ausnahme (Artikel III) gilt nur fuer {sorted(TRIO)}, "
                            f"gefunden: {sorted(services)}"
                        )
                else:
                    violations.append(
                        f"{rel}: {len(services)} Dienste in einer Datei "
                        f"({', '.join(sorted(services))}) — Artikel I verbietet Sammeldateien"
                    )

            # ── Artikel II: kein Modul-Import eines anderen Moduls ─────────────
            for target in MODULE_IMPORT.findall(text):
                if target not in LIBRARY_MODULES:
                    violations.append(
                        f"{rel}: importiert das Modul `{target}.nix` — Buendelung durch "
                        "Import ist Artikel II; geteilte Mechanik als `kind: library` anlegen"
                    )

        if violations:
            print(f"dendritic: {len(violations)} Verstoss/Verstoesse (ADR-0000 §16)")
            for v in violations:
                print(f"  ROT  {v}")
            return 1

        print(
            f"dendritic: {checked} Moduldateien, 1 Programm = 1 Datei "
            f"(Ausnahme: {TRIO_FILE}) — Artikel I-III eingehalten"
        )
        return 0
    return _with_argv("dendritic", argv, main_dendritic)


CHECKS = ("nixmeta", "dendritic")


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
