#!/usr/bin/env python3
"""Check-Wrapper fuer Nano-Sektionen (#229): delegiert an tools/gesetz/sektionen.py."""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODULE = ROOT / "tools" / "gesetz" / "sektionen.py"


def main() -> int:
    proc = subprocess.run(
        [sys.executable or "python3", "-B", str(MODULE), "--check", *sys.argv[1:]],
        cwd=ROOT,
        check=False,
    )
    return proc.returncode


if __name__ == "__main__":
    sys.exit(main())
