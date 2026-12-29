#!/usr/bin/env python3
# tool: sektionen
# role: gesetz
# entry: python3 -B tools/gesetz/sektionen.py
"""sektionen.py — Nano-Sektionsindex und Rollen-Slices (Issue #229).

Liest Sektionsanker `# _<D> <rolle>` aus dem Dateikoerper (nicht aus Nixmeta),
validiert sie fail-closed und liefert:
- Default: TSV `pfad:ankerzeile<TAB>_D rolle<TAB>Kurztext`
- --json: Schema `medinix-sections/1`
- --text: Header + Geruest + gewaehlte Sektion(en) (Rollen-Slice)
- --check: Pflicht-Gate (Phase 4, #233): fehlender/ungueltiger/leerer Anker,
  fehlender Traegeranker (modul/factory, Profil §7 pflichtanker: traeger) und
  sections_baseline-Drift/-Wachstum sind ROT (Exit 1), nie orange.

Vertrag `medinix-sections/1` (--json, Extraktor-Paritaet fuer den Go-Motor):
Top-Level exakt {schema, ok, errors, coverage, sections}; schema ist der
Literalstring "medinix-sections/1", ok bool (false bei jedem errors-Eintrag),
errors Liste von {path,line,error}, coverage exakt
{eligible,anchored_files,missing} (missing: repo-relative Pfade ohne Anker),
sections Liste von exakt {path,file,decade,role,anchor,anchor_line,
start_line,end_line,body_start_line,title} (decade int 0..9, Zeilen 1-basiert,
anchor "# _<D> <rolle>"). Feldnamen/Typen sind eingefroren; neue Felder nur
mit neuer Schema-Version. Exit: 0 ok, 1 Gate rot, 2 Aufruffehler.
- --missing / --coverage: Bestand ohne Anker bzw. Deckung
- --links: Markdown-Links `datei.nix#_D-role` aufloesen und pruefen

Kein `sections:`-Feld im Nixmeta-Header; `anchors:` bleiben semantische Anchors.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

HIER = Path(__file__).resolve().parent
ROOT = HIER.parents[1]
sys.path.insert(0, str(HIER))
import pruefer  # noqa: E402

SCHEMA = "medinix-sections/1"
LINK_ANCHOR = re.compile(r"([^\s)\]()#'\"`]+\.nix)#_([0-9])-([a-z][a-z-]*)")
BASELINE_REL = "tools/gate-policy.json"


def pflichtanker_kategorien(profil_text):
    """Kategorien mit pflichtanker: traeger aus dem dateikategorien-Block (§7)."""
    return set(re.findall(
        r"^\s{2}([a-z]+):\s*\{\s*pflichtanker:\s*traeger\b",
        profil_text, re.M))


def baseline_fehler(baseline, missing_norm, alt_baseline=None):
    """Ratsche (#233): Baseline leer eingefroren, darf nur schrumpfen.

    Phase 4 ist der Endzustand sections_baseline == []. Jede nichtleere
    Baseline ist Wachstum gegenueber diesem Endzustand und ROT — dafuer ist
    keine Git-Historie noetig (CI-Checkouts sind fetch-depth: 1, #172).
    Ist origin/main doch lesbar, gilt zusaetzlich baseline <= alt_baseline
    (Muster tools/checks/version_ratchet.py:old_baseline_from_git).
    missing muss exakt der Baseline entsprechen: fehlender Anker ausserhalb
    der Baseline und veralteter Baseline-Eintrag sind beide ROT.
    """
    fehler = []
    base, miss = list(baseline or []), sorted(missing_norm or [])
    if len(base) != len(set(base)):
        fehler.append("sections_baseline enthaelt Duplikate")
    if base:
        fehler.append(
            "sections_baseline muss leer sein (Phase 4, #233), "
            f"nicht {len(base)} Eintraege: {sorted(base)[:5]}")
    if alt_baseline is not None and not set(base) <= set(alt_baseline):
        fehler.append(
            "sections_baseline ist gegenueber origin/main gewachsen: "
            f"{sorted(set(base) - set(alt_baseline))[:5]}")
    for m in sorted(set(miss) - set(base)):
        fehler.append(f"fehlender Anker ausserhalb der Baseline: {m}")
    for m in sorted(set(base) - set(miss)):
        fehler.append(f"veralteter Baseline-Eintrag (Datei verankert): {m}")
    return fehler


def alt_baseline_aus_git(root=None):
    """sections_baseline von origin/main (Fallback main), sonst None."""
    for ref in ("origin/main", "main"):
        r = subprocess.run(
            ["git", "show", f"{ref}:{BASELINE_REL}"],
            cwd=root or ROOT, capture_output=True, text=True, check=False)
        if r.returncode == 0:
            try:
                return json.loads(r.stdout).get("sections_baseline") or []
            except json.JSONDecodeError:
                return None
    return None


def lade_baseline(root=None):
    pfad = (root or ROOT) / BASELINE_REL
    return json.loads(pfad.read_text(encoding="utf-8")).get(
        "sections_baseline") or []


def _rel(d):
    return f"5-medinix-core/{d['datei']}"


def _kurztext(inhalt):
    for z in inhalt:
        t = z.strip()
        if not t or t.startswith("#"):
            continue
        return t[:120]
    return ""


def sammle(profil_pfad=None, wurzel=None):
    p = pruefer.lies_profil(profil_pfad)
    w = Path(wurzel) if wurzel else (ROOT / "5-medinix-core")
    dateien = pruefer.lies_welt(w)
    grammatik = p.get("grammatik")
    sections, errors, missing, pflicht = [], [], [], []
    traeger_kategorien = pflichtanker_kategorien(p["text"])
    anchored_files = 0
    for d in dateien:
        rel = _rel(d)
        text = d["text"]
        lines = text.splitlines()
        anker = pruefer.anker_von(text, grammatik)
        erkannt = {ln for ln, _, _ in anker}
        in_string, in_block = False, 0
        for nr, z in enumerate(lines, 1):
            war_string, war_block = in_string, in_block
            code, in_string, in_block = pruefer._nix_code(z, in_string, in_block)
            if war_string or war_block or code.strip():
                continue
            if re.match(r"^\s*#\s*_[0-9]\b", z) and nr not in erkannt:
                errors.append({"path": rel, "line": nr,
                               "error": "Anker verletzt Grammatik oder Rolle"})
        start = pruefer.koerper_start(text)
        # Pflichtanker traeger (Profil §7): modul = provides gesetzt,
        # factory = mehrere provides; beide brauchen _<D> der eigenen Nummer.
        kopf = d.get("kopf") or {}
        provides = kopf.get("provides")
        kategorie = None
        if provides:
            kategorie = "factory" if isinstance(provides, list) and len(provides) > 1 else "modul"
        if kategorie in traeger_kategorien and d.get("num") is not None:
            dekade = pruefer.zahl(d["num"])[1]
            if dekade not in {z for _, z, _ in anker}:
                pflicht.append({"path": rel, "line": 1,
                                "error": f"Traegeranker _{dekade} fehlt "
                                         f"(pflichtanker: traeger, {kategorie})"})
        if not anker:
            missing.append(rel)
            continue
        anchored_files += 1
        if start is None:
            errors.append({"path": rel, "line": 1,
                           "error": "Geruest nicht erkennbar (Koerperklammer nicht in Spalte 0)"})
            continue
        if anker[0][0] < start:
            errors.append({"path": rel, "line": anker[0][0], "error": "Anker im Geruest"})
        if pruefer.vor_erstem_anker_code(lines, start, anker[0][0]):
            errors.append({"path": rel, "line": start + 1,
                           "error": "Inhalt vor dem ersten Anker"})
        gesehen, vorige = set(), 0
        for i, (zeile, ziffer, rolle) in enumerate(anker):
            ende = anker[i + 1][0] - 1 if i + 1 < len(anker) else len(lines)
            inhalt = lines[zeile:ende]
            if not any(z.strip() and not z.strip().startswith("#") for z in inhalt):
                errors.append({"path": rel, "line": zeile, "error": "leere Sektion"})
            if ziffer in gesehen:
                errors.append({"path": rel, "line": zeile, "error": "Ziffer doppelt"})
            if ziffer < vorige:
                errors.append({"path": rel, "line": zeile, "error": "Anker nicht aufsteigend"})
            gesehen.add(ziffer)
            vorige = ziffer
            soll = p["rollen"].get(ziffer)
            if soll is not None and rolle != soll:
                errors.append({"path": rel, "line": zeile,
                               "error": f"Rolle {rolle!r} != {soll!r}"})
            sections.append({
                "path": rel,
                "file": d["datei"],
                "decade": ziffer,
                "role": rolle,
                "anchor": f"# _{ziffer} {rolle}",
                "anchor_line": zeile,
                "start_line": zeile,
                "end_line": ende,
                "body_start_line": start,
                "title": _kurztext(inhalt),
            })
    return {
        "schema": SCHEMA,
        "root": str(ROOT),
        "eligible": len(dateien),
        "anchored_files": anchored_files,
        "missing": missing,
        "errors": errors,
        "pflicht_errors": pflicht,
        "sections": sections,
    }


def filter_sections(data, role=None, file=None, decade=None):
    sections = data["sections"]
    if role:
        r = role.strip()
        if re.fullmatch(r"[0-9]", r):
            r = pruefer.lies_profil()["rollen"].get(int(r), r)
        elif re.fullmatch(r"_[0-9]", r):
            r = pruefer.lies_profil()["rollen"].get(int(r[1:]), r)
        sections = [s for s in sections if s["role"] == r]
    if decade is not None:
        sections = [s for s in sections if s["decade"] == decade]
    if file:
        arg = file.strip()
        rels = {s["file"] for s in data["sections"]} | set(
            m[len("5-medinix-core/"):] for m in data["missing"]
            if m.startswith("5-medinix-core/"))
        if arg.startswith("5-medinix-core/"):
            arg = arg[len("5-medinix-core/"):]
        if arg in rels:
            sections = [s for s in sections if s["file"] == arg]
        else:
            kandidaten = sorted({
                s["file"] for s in data["sections"] if Path(s["file"]).name == arg
            } | {
                m[len("5-medinix-core/"):] for m in data["missing"]
                if Path(m).name == arg
            })
            if len(kandidaten) != 1:
                raise SystemExit(f"Datei nicht eindeutig oder unbekannt: {file}")
            sections = [s for s in sections if s["file"] == kandidaten[0]]
    return sections


def render_text(sections, data_errors=None, root=None):
    by_file = {}
    for s in sections:
        by_file.setdefault(s["path"], []).append(s)
    out = []
    root = Path(root) if root is not None else ROOT
    for rel, secs in by_file.items():
        pfad = root / rel
        lines = pfad.read_text(encoding="utf-8").splitlines()
        body_start = secs[0]["body_start_line"]
        out.append(f"--- {rel} (Geruest 1..{body_start}) ---")
        out.extend(lines[:body_start])
        for s in secs:
            out.append(f"--- {s['anchor']} ({s['start_line']}..{s['end_line']}) ---")
            out.extend(lines[s["start_line"] - 1:s["end_line"]])
    for e in data_errors or []:
        out.append(f"ERROR {e['path']}:{e['line']}: {e['error']}")
    return "\n".join(out)


def _link_quellen():
    quellen = []
    docs = ROOT / "docs"
    if docs.exists():
        quellen.extend(sorted(docs.rglob("*.md")))
    core = ROOT / "5-medinix-core"
    if core.exists():
        quellen.extend(sorted(core.rglob("*.nix")))
    return quellen


def check_links(sections):
    known = {(s["path"], s["decade"], s["role"]) for s in sections}
    errors = []
    for quelle in _link_quellen():
        try:
            text = quelle.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        for m in LINK_ANCHOR.finditer(text):
            target, d, role = m.group(1), int(m.group(2)), m.group(3)
            if target.startswith(("http://", "https://")):
                continue
            kandidaten = [(quelle.parent / target).resolve(), (ROOT / target).resolve()]
            rel = None
            for ziel in kandidaten:
                try:
                    kandidat = ziel.relative_to(ROOT).as_posix()
                except ValueError:
                    continue
                if (ROOT / kandidat).exists():
                    rel = kandidat
                    break
            if rel is None:
                rel = target.lstrip("./")
            if (rel, d, role) not in known:
                try:
                    qrel = quelle.relative_to(ROOT).as_posix()
                except ValueError:
                    qrel = str(quelle)
                errors.append({"path": qrel,
                               "line": text[:m.start()].count("\n") + 1,
                               "error": f"toter Sektionslink {m.group(0)}"})
    return errors


def main(argv=None):
    ap = argparse.ArgumentParser(prog="sektionen", description="Nano-Sektionsindex (Issue #229)")
    ap.add_argument("--role")
    ap.add_argument("--file")
    ap.add_argument("--decade", type=int, choices=range(10), metavar="0..9")
    ap.add_argument("--json", action="store_true", dest="as_json")
    ap.add_argument("--text", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--missing", action="store_true")
    ap.add_argument("--coverage", action="store_true")
    ap.add_argument("--require-all", action="store_true")
    ap.add_argument("--links", action="store_true")
    ap.add_argument("--profil")
    ap.add_argument("--wurzel")
    args = ap.parse_args(argv)

    data = sammle(args.profil, args.wurzel)
    try:
        sections = filter_sections(data, args.role, args.file, args.decade)
    except SystemExit as e:
        print(str(e), file=sys.stderr)
        return 2
    errors = list(data["errors"]) + list(data["pflicht_errors"])
    if args.links:
        errors.extend(check_links(data["sections"]))
    missing = data["missing"]
    # Baseline-Ratsche nur gegen den echten Bestand (Default-Wurzel/Profil);
    # Fixture-Laeufe mit --wurzel/--profil messen keine Repo-Policy.
    if not args.wurzel and not args.profil:
        missing_norm = [m[len("5-medinix-core/"):] if m.startswith(
            "5-medinix-core/") else m for m in missing]
        for f in baseline_fehler(lade_baseline(), missing_norm,
                                 alt_baseline_aus_git()):
            errors.append({"path": BASELINE_REL, "line": 1, "error": f})
    ok = not errors and (not args.require_all or not missing)

    if args.as_json:
        payload = {
            "schema": SCHEMA,
            "ok": ok,
            "errors": errors,
            "coverage": {
                "eligible": data["eligible"],
                "anchored_files": data["anchored_files"],
                "missing": missing,
            },
            "sections": sections,
        }
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return 0 if ok else 1

    if args.check or args.links:
        for e in errors:
            print(f"FAIL: {e['path']}:{e['line']}: {e['error']}")
        if args.require_all and missing:
            for m in missing:
                print(f"FAIL: fehlender Anker: {m}")
        if errors or (args.require_all and missing):
            return 1
        print(f"OK sektionen: {data['anchored_files']}/{data['eligible']} Dateien verankert, {len(data['sections'])} Sektionen.")
        print(f"OK sektionen-fortschritt: alle {data['eligible']} Dateien verankert, sections_baseline leer.")
        return 0

    if args.coverage:
        print(f"eligible={data['eligible']} anchored_files={data['anchored_files']} "
              f"missing={len(missing)} sections={len(data['sections'])}")
        return 0 if ok else 1

    if args.missing:
        for m in missing:
            print(m)
        return 0 if not (args.require_all and missing) else 1

    if args.text:
        print(render_text(sections, errors))
        return 0 if ok else 1

    for s in sections:
        print(f"{s['path']}:{s['anchor_line']}\t_{s['decade']} {s['role']}\t{s['title']}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
