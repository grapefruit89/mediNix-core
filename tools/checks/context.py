#!/usr/bin/env -S python3 -B
# tool: context
# role: gate
# entry: python3 -B tools/checks/context.py
"""tools/checks/context.py — LLM-Bundle und Repo-Tree-Export.

Die Pruefungen sind unveraendert aus den frueheren Einzelwerkzeugen uebernommen
(llm-bundle.py, llm-tree.py); nur der Einstieg ist gebuendelt. Jede Funktion laeuft als eigener
Prozess (``python3 -B tools/checks/context.py <check>``), damit Exit-Codes und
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


def run_bundle(argv=None):
    """llm-bundle.py — one-file context bundle for LLM architecture review."""
    import json
    import os
    import re
    import subprocess
    import sys
    from datetime import datetime
    from pathlib import Path

    REPO = _THIS_FILE.parents[2]

    HISTORICAL_PREFIXES = (
        'docs/audit/', 'docs/archive/', 'docs/learn/',
        'docs/agents/', 'todo/_archive/', 'todo/_input/', 'todo/done/',
        'docs/audit/2026-11-05/todo-blocks/',
    )
    HIDE_FROM_DETAIL = (
        'todo/_input/', 'todo/_archive/', 'todo/done/',
    )
    SKIP_ALWAYS = {
        '.git', 'node_modules', '__pycache__', '.venv', '.cache',
        '.mypy_cache', '.pytest_cache', '.agents', '.claude', '.direnv',
    }
    SKIP_EXT = {
        '.lock', '.log', '.svg', '.png', '.jpg', '.jpeg', '.gif', '.ico',
        '.woff', '.woff2', '.ttf', '.eot', '.pyc', '.pyo', '.pdf', '.zip',
        '.tar', '.gz', '.webp',
    }


    def sh(cmd, cwd=REPO):
        try:
            return subprocess.check_output(
                cmd, cwd=cwd, stderr=subprocess.DEVNULL, text=True, timeout=30
            ).strip()
        except Exception:
            return ''


    def is_text(p):
        try:
            with open(p, 'rb') as f:
                return b'\0' not in f.read(2048)
        except OSError:
            return False


    def count_lines(p):
        try:
            with open(p, 'rb') as f:
                return sum(1 for _ in f)
        except OSError:
            return 0


    def nix_meta(p):
        fields = {}
        try:
            with open(p, encoding='utf-8') as f:
                for line in f:
                    if not line.startswith('#'):
                        if line.strip() and fields:
                            break
                        continue
                    s = line.lstrip('#').strip()
                    for k in ('id', 'folder', 'domain', 'status', 'provides', 'requires'):
                        if s.startswith(f'{k}:'):
                            v = s.split(':', 1)[1].strip().strip('"')
                            if v:
                                fields[k] = v
                    if s == '---' and 'id' in fields:
                        break
        except (OSError, UnicodeDecodeError):
            pass
        return fields


    def iter_files():
        for root, dirs, files in os.walk(REPO):
            rel_root = os.path.relpath(root, REPO)
            if rel_root == '.':
                rel_root = ''
            dirs[:] = sorted(
                d for d in dirs
                if d not in SKIP_ALWAYS
            )
            for f in sorted(files):
                if f.startswith('.') and f not in ('.gitignore', '.envrc'):
                    continue
                if Path(f).suffix.lower() in SKIP_EXT:
                    continue
                p = Path(root) / f
                yield p.relative_to(REPO), p


    def section(title):
        print()
        print('=' * 72)
        print(title)
        print('=' * 72)


    def main_bundle():
        files = list(iter_files())

        # ---- 1. Meta
        section('1. REPO META')
        print(f'Repo:       {REPO}')
        print(f'Branch:     {sh("git rev-parse --abbrev-ref HEAD")}')
        print(f'Last commit: {sh("git log -1 --format=%h %s")}')
        print(f'Status:     {"clean" if not sh("git status --porcelain") else "dirty"}')
        print(f'Files:      {len(files)}')

        # ---- 2. Top-Level sizes
        section('2. TOP-LEVEL SIZES')
        top = {}
        for rel, p in files:
            parts = rel.parts
            key = parts[0] if len(parts) > 1 else '(root)'
            e = top.setdefault(key, {'files': 0, 'bytes': 0})
            e['files'] += 1
            e['bytes'] += p.stat().st_size
        for k, v in sorted(top.items(), key=lambda x: -x[1]['bytes']):
            print(f'  {k:<28} {v["files"]:>4} files  {v["bytes"]/1024/1024:>7.1f} MB')

        # ---- 3. Folder aggregation (depth 2)
        section('3. FOLDER AGGREGATION (depth 2)')
        folders = {}
        for rel, p in files:
            parts = rel.parts
            key = '/'.join(parts[:2]) if len(parts) > 2 else '/'.join(parts[:1]) if len(parts) > 1 else '(root files)'
            e = folders.setdefault(key, {'files': 0, 'bytes': 0})
            e['files'] += 1
            e['bytes'] += p.stat().st_size
        for k, v in sorted(folders.items()):
            mark = ' [HIST]' if any(k.startswith(p) or k == p.rstrip('/') for p in HISTORICAL_PREFIXES) else ''
            print(f'  {k:<40} {v["files"]:>4} files  {v["bytes"]/1024:>9.1f} KB{mark}')

        # ---- 4. .gitignore
        section('4. .gitignore')
        gi = REPO / '.gitignore'
        if gi.exists():
            for line in gi.read_text().splitlines():
                if line.strip() and not line.startswith('#'):
                    print(f'  {line}')
        else:
            print('  (no .gitignore)')

        # ---- 5. Flake outputs
        section('5. FLAKE OUTPUTS')
        flake_out = sh('nix flake show --json 2>/dev/null')
        if flake_out:
            try:
                data = json.loads(flake_out)
                def walk(d, path=''):
                    for k, v in d.items():
                        if isinstance(v, dict) and 'type' in v:
                            print(f'  {path}{k}  ({v["type"]})')
                        elif isinstance(v, dict):
                            walk(v, path + k + '.')
                walk(data)
            except json.JSONDecodeError:
                print('  (could not parse)')
        else:
            # Fallback: grep from flake.nix
            flake = (REPO / 'flake.nix').read_text()
            for m in re.finditer(r'^\s*(packages|checks|nixosConfigurations|apps|devShells|overlays|nixosModules)\s*=', flake, re.M):
                print(f'  {m.group(1)}.*')

        # ---- 6. Nix import graph (only module folders)
        section('6. NIX IMPORT GRAPH (50-59 only)')
        for rel, p in files:
            if rel.parts[0] not in [f'{n}-{s}' for n, s in [
                (50, 'core'), (51, 'ingress'), (52, 'security'), (53, 'acquisition'),
                (54, 'processing'), (55, 'playback'), (56, 'exposition'),
                (57, 'maintenance'), (58, 'observability'), (59, 'guardrails'),
            ]]:
                continue
            if p.suffix != '.nix':
                continue
            try:
                content = p.read_text(encoding='utf-8')
            except Exception:
                continue
            imports = set()
            for m in re.finditer(r'import\s+\.{1,2}/([\w./-]+\.nix)', content):
                imports.add(m.group(1))
            if imports:
                print(f'  {rel}')
                for i in sorted(imports):
                    print(f'    -> {i}')

        # ---- 7. File age
        section('7. FILE AGE (mtime)')
        now = datetime.now().timestamp()
        ages = {'<7d': 0, '<30d': 0, '<90d': 0, '>90d': 0}
        old_files = []
        for rel, p in files:
            if any(str(rel).startswith(h) for h in HIDE_FROM_DETAIL):
                continue
            age_days = (now - p.stat().st_mtime) / 86400
            if age_days < 7:
                ages['<7d'] += 1
            elif age_days < 30:
                ages['<30d'] += 1
            elif age_days < 90:
                ages['<90d'] += 1
            else:
                ages['>90d'] += 1
                if len(old_files) < 20:
                    old_files.append((str(rel), int(age_days)))
        print(f'  <7d:   {ages["<7d"]:>4}')
        print(f'  <30d:  {ages["<30d"]:>4}')
        print(f'  <90d:  {ages["<90d"]:>4}')
        print(f'  >90d:  {ages[">90d"]:>4}')
        print()
        print('  Oldest 20 (still > 90d):')
        for rel, days in sorted(old_files, key=lambda x: -x[1])[:20]:
            print(f'    {days:>5}d  {rel}')

        # ---- 8. Duplicates (same basename)
        section('8. DUPLICATES (same basename, different dir)')
        by_name = {}
        for rel, p in files:
            by_name.setdefault(p.name, []).append(str(rel))
        for name, paths in sorted(by_name.items()):
            if len(paths) >= 3:
                print(f'  {name}  x{len(paths)}')
                for path in paths[:8]:
                    print(f'    {path}')
                if len(paths) > 8:
                    print(f'    ... and {len(paths) - 8} more')

        # ---- 9. Full tree (detail, minus hidden)
        section('9. FULL TREE (detail, hidden/archive excluded)')
        print('# format: <path> | <bytes> | <lines> | <ext> [<meta>]')
        print()
        for rel, p in files:
            if any(str(rel).startswith(h) for h in HIDE_FROM_DETAIL):
                continue
            size = p.stat().st_size
            lines = count_lines(p) if is_text(p) else '-'
            ext = p.suffix or ''
            parts = [str(rel), str(size), str(lines), ext]
            if ext == '.nix':
                meta = nix_meta(p)
                if meta:
                    parts.append(' '.join(f'{k}={v}' for k, v in meta.items()))
            print(' | '.join(parts))

        return 0
    return _with_argv("bundle", argv, main_bundle)


def run_tree(argv=None):
    """llm-tree.py — token-efficient repo snapshot for LLM consumption.

    Usage:
        python3 tools/llm-tree.py            # active project only
        python3 tools/llm-tree.py --full     # include historical docs
        python3 tools/llm-tree.py --json     # machine-readable
        python3 tools/llm-tree.py --no-meta  # skip YAML header extraction
    """
    import argparse
    import json
    import os
    import sys
    from pathlib import Path

    SKIP_ALWAYS = {
        '.git', 'node_modules', '__pycache__', '.venv', '.cache',
        '.mypy_cache', '.pytest_cache', '.agents', '.claude', '.direnv',
    }
    SKIP_HISTORICAL = {
        'docs/audit', 'docs/archive', 'docs/learn',
        'docs/agents', 'todo',
    }
    SKIP_EXT = {
        '.lock', '.log', '.svg', '.png', '.jpg', '.jpeg', '.gif', '.ico',
        '.woff', '.woff2', '.ttf', '.eot', '.pyc', '.pyo', '.pdf', '.zip',
        '.tar', '.gz', '.webp',
    }


    def is_text(path: Path) -> bool:
        try:
            with open(path, 'rb') as f:
                return b'\0' not in f.read(2048)
        except OSError:
            return False


    def count_lines(path: Path) -> int:
        try:
            with open(path, 'rb') as f:
                return sum(1 for _ in f)
        except OSError:
            return 0


    def nix_meta(path: Path) -> str:
        """Extract YAML header fields from a .nix file."""
        fields = {}
        try:
            with open(path, encoding='utf-8') as f:
                for line in f:
                    if not line.startswith('#'):
                        if line.strip() and fields:
                            break
                        continue
                    stripped = line.lstrip('#').strip()
                    for key in ('id', 'folder', 'domain', 'status'):
                        if stripped.startswith(f'{key}:'):
                            val = stripped.split(':', 1)[1].strip().strip('"')
                            if val:
                                fields[key] = val
                    if stripped == '---' and 'id' in fields:
                        break
        except (OSError, UnicodeDecodeError):
            pass
        return ' '.join(f'{k}={v}' for k, v in fields.items())


    def should_skip_dir(rel: str, full: bool) -> bool:
        if not full:
            for s in SKIP_HISTORICAL:
                if rel == s or rel.startswith(s + '/'):
                    return True
        return False


    def walk(repo: Path, full: bool):
        for root, dirs, files in os.walk(repo):
            rel_root = os.path.relpath(root, repo)
            if rel_root == '.':
                rel_root = ''
            dirs[:] = sorted(
                d for d in dirs
                if d not in SKIP_ALWAYS
                and not should_skip_dir(f'{rel_root}/{d}'.lstrip('/'), full)
            )
            for f in sorted(files):
                if f.startswith('.'):
                    continue
                ext = Path(f).suffix.lower()
                if ext in SKIP_EXT:
                    continue
                path = Path(root) / f
                yield path.relative_to(repo), path


    def main_tree() -> int:
        p = argparse.ArgumentParser()
        p.add_argument('--full', action='store_true',
                       help='Include historical docs (audit, archive, learn, patterns, agents, todo)')
        p.add_argument('--no-meta', action='store_true',
                       help='Skip YAML header extraction')
        p.add_argument('--json', action='store_true',
                       help='Output as JSON')
        p.add_argument('--repo', default='.', help='Repo root')
        args = p.parse_args()

        repo = Path(args.repo).resolve()
        if not (repo / 'flake.nix').exists():
            print(f'error: {repo} does not look like a mediNix-core repo', file=sys.stderr)
            return 1

        entries = list(walk(repo, full=args.full))

        if args.json:
            result = []
            for rel, path in entries:
                size = path.stat().st_size
                lines = count_lines(path) if is_text(path) else None
                item = {
                    'path': str(rel),
                    'bytes': size,
                    'lines': lines,
                    'ext': rel.suffix or '',
                }
                if rel.suffix == '.nix' and not args.no_meta:
                    meta = nix_meta(path)
                    if meta:
                        item['meta'] = meta
                result.append(item)
            print(json.dumps(result, indent=2))
            return 0

        mode = 'full' if args.full else 'active-only'
        print(f'# LLM Tree — {mode}')
        print(f'# Repo: {repo}')
        print(f'# Files: {len(entries)}')
        print()

        by_ext = {}
        by_ext_bytes = {}
        for rel, path in entries:
            ext = rel.suffix or '(none)'
            by_ext[ext] = by_ext.get(ext, 0) + 1
            by_ext_bytes[ext] = by_ext_bytes.get(ext, 0) + path.stat().st_size

        print('## Breakdown by extension')
        for ext, n in sorted(by_ext.items(), key=lambda x: -x[1]):
            kb = by_ext_bytes[ext] / 1024
            print(f'  {ext:<12} {n:>4} files  {kb:>8.1f} KB')
        print()

        print('## Files')
        print('# format: <path> | <bytes> | <lines> | <ext> [<meta>]')
        print()
        for rel, path in entries:
            size = path.stat().st_size
            lines = count_lines(path) if is_text(path) else '-'
            ext = rel.suffix or ''
            meta = ''
            if ext == '.nix' and not args.no_meta:
                meta = nix_meta(path)
            parts = [str(rel), str(size), str(lines), ext]
            if meta:
                parts.append(meta)
            print(' | '.join(parts))

        return 0
    return _with_argv("tree", argv, main_tree)


CHECKS = ("bundle", "tree")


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
