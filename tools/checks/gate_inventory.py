#!/usr/bin/env python3
"""Generator + Drift-Gate fuer docs/gate-inventory.md (#183).
Quelle: tools/gate/registry.json. --write regeneriert, ohne Flag prueft."""
from __future__ import annotations
import json
import sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def render(root=ROOT):
    d=json.loads((root/"tools/gate/registry.json").read_text()); checks=d["checks"]; inv=d["inventory"]
    flake=[c for c in checks if c.get("execution",{}).get("kind")=="nix-flake-check"]
    lines=["---","title: Prüf-Inventar (generiert)","status: active","---","","# Prüf-Inventar (generiert, #183)","","<!-- GENERIERT aus tools/gate/registry.json via tools/checks/gate_inventory.py --write; nicht handeditieren. Source/Sink-Graph: #56. -->","",f"> Quelle: `tools/gate/registry.json` (Schema {d['schemaVersion']}). Generierter Spiegel; Hand-Edit wird vom Drift-Gate rot gemeldet.","","## Kennzahlen","","| Bereich | Anzahl |","| :--- | ---: |",f"| Checks gesamt | {len(checks)} |",f"| Gruppen | {len(d['groups'])} |",f"| Profile | {len(d['profiles'])} |",f"| Fast-Jobs in `verify.sh` | {len(inv['verify']['fast'])} |",f"| Full-Jobs in `verify.sh` | {len(inv['verify']['full'])} |",f"| CLI-Gate-Checks (`medinix-cli.py gate`) | {len(inv.get('cliGate',{}))} |",f"| Flake-Checks (`flake.nix`) | {len(flake)} |",f"| Gesetzes-Fixtures (`ERWARTUNG.tsv`) | {len(inv.get('lawFixtures',[]))} |",""]
    for pid,p in d["profiles"].items():
        n=len(checks) if p.get("kind")=="union" else len([c for c in checks if pid in c.get("profiles",[])])
        lines.append(f"- Profil `{pid}`: {n} Checks — {p['description']}")
    lines+=["","## Gruppen",""]
    for gid,g in d["groups"].items(): lines.append(f"- `{gid}` ({len([c for c in checks if gid in c.get('groups',[])])}): {g['title']} — {g['description']}")
    lines+=["","## Checks","","| ID | Profile | Gruppen | Titel |","|---|---|---|---|"]
    for c in checks: lines.append(f"| `{c['id']}` | {', '.join(c.get('profiles',[]))} | {', '.join(c.get('groups',[]))} | {c['title']} |")
    return "\n".join(lines)+"\n"
def check(root=ROOT):
    p=root/"docs/gate-inventory.md"
    return [] if p.exists() and p.read_text(encoding="utf-8")==render(root) else ["gate-inventory.md driftet gegen Registry; regenerieren: python3 -B tools/checks/gate_inventory.py --write"]
def main():
    if "--write" in sys.argv[1:]: (ROOT/"docs/gate-inventory.md").write_text(render(),encoding="utf-8"); print("gate-inventory.md regeneriert"); return 0
    e=check(); print("\n".join("FAIL: "+x for x in e) if e else "OK: gate-inventory == Registry"); return 1 if e else 0
if __name__=="__main__": raise SystemExit(main())
