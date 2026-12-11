#!/usr/bin/env -S python3 -B
"""Kompatibilitaets-Einstieg: tools/medinix-meta.py <cmd> -> medinix-cli.py meta <cmd>.

Der Inhalt lebt in tools/checks/graph.py. Dieser Einstieg bleibt, weil
Dokumentation und ADRs den historischen Aufruf nennen; er ist ein Einzeiler
ohne eigene Logik.
"""

import subprocess
import sys
from pathlib import Path

CLI = Path(__file__).resolve().parent / "medinix-cli.py"
raise SystemExit(subprocess.call([sys.executable, "-B", str(CLI), "meta", *sys.argv[1:]]))
