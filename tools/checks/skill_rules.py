#!/usr/bin/env python3
"""Regel-Inventar + Dedup-/Verweis-Gate fuer Agenten-Skills (#184).
Kanonik: AGENTS.md, entscheidungsregeln.json, ISSUE-PROTOCOL.md.
Archivierte Kandidaten sind markiert und nicht im aktiven Index."""
from __future__ import annotations
import re, sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
ARCHIVED=["05-ops-deploy/unraid-ssh-access","05-ops-deploy/hermes-session-checkpoint","06-kanban/kanban-orchestrator","06-kanban/kanban-worker"]
CONCEPT=["08-mcp-second-brain"]
CANON=[("Projektregeln","AGENTS.md"),("Entscheidungsregeln E1-E5 + Register","docs/agents/entscheidungsregeln.json"),("Issue-Verfahren","docs/agents/ISSUE-PROTOCOL.md")]
def check(root=ROOT):
    e=[]; agents=root/"docs/agents"
    for _,rel in CANON:
        if not (root/rel).exists(): e.append(f"kanonische Quelle fehlt: {rel}")
    for rel in ARCHIVED:
        p=agents/rel/"SKILL.md"
        if not p.exists() or "ARCHIVIERT (#184)" not in p.read_text(encoding="utf-8"): e.append(f"Archiv-Kandidat nicht markiert: {rel}")
    readme=(agents/"README.md").read_text(encoding="utf-8")
    if "REGEL-INVENTAR.md" not in readme: e.append("README verweist nicht auf REGEL-INVENTAR.md")
    for p in agents.rglob("*.md"):
        t=p.read_text(encoding="utf-8",errors="ignore")
        if "../../shared/../../shared" in t: e.append(f"toter shared-Verweis: {p.relative_to(root)}")
        for m in re.findall(r"`((?:\.\./)+shared/[^`]+)`",t):
            if not (p.parent/m).resolve().exists() and not (agents/m.replace("../../","")).exists(): e.append(f"unerreichbarer shared-Verweis {m} in {p.relative_to(root)}")
    # aktive Skills im Inventar
    inv=(agents/"REGEL-INVENTAR.md").read_text(encoding="utf-8") if (agents/"REGEL-INVENTAR.md").exists() else ""
    for p in sorted(agents.glob("*/*/SKILL.md")):
        rel=str(p.parent.relative_to(agents))
        if rel not in inv: e.append(f"Skill fehlt im Inventar: {rel}")
    return e
def main():
    e=check(); print("\n".join("FAIL: "+x for x in e) if e else "OK: Skill-Regel-Inventar, Archiv-Markierung, keine toten shared-Verweise"); return 1 if e else 0
if __name__=="__main__": raise SystemExit(main())
