#!/usr/bin/env python3
"""Abgeleitete Registry-Sicht (Refs #16 #130 #132 #105).

SSOT bleibt medinix.manifest.<name> im Dienstmodul plus nixmeta-Header
(AGENTS.md Abschnitt 2, keine Registry-Datei). Dieses Werkzeug erzeugt daraus
deterministisch eine lesende Sicht: Namensraeume projects/modules/packages
mit typisierten Referenzen, Route-Cards, Resolver, Almanach und
Manifest-Preview mit Rollen-Varianten. Nichts hier ist Handpflege-Quelle.
"""
from __future__ import annotations
import argparse
import csv
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DECADES = {0:"50-foundation",1:"51-access",2:"52-security",3:"53-ingestion",4:"54-processing",5:"55-core",6:"56-player",7:"57-maintenance",8:"58-observability",9:"59-guardrails"}
ROLES = {0:"foundation",1:"ingress",2:"security",3:"ingestion",4:"processing",5:"core",6:"player",7:"maintenance",8:"observability",9:"guardrails"}
EDGE_WAN = {511,512}

def parse_header(text):
    m = re.search(r"^# ---\n(.*?)^# ---", text, re.M|re.S)
    if not m: return {}
    out={}
    for line in m.group(1).splitlines():
        line=line.removeprefix("# ").strip()
        if ":" not in line: continue
        k,v=line.split(":",1); k=k.strip(); v=v.strip()
        if v.startswith("["):
            out[k]=re.findall(r'"([^"]+)"',v)
        else:
            out[k]=v.strip('"')
    return out

def exposure(num, decade):
    if num in EDGE_WAN: return "wan-edge-exception"
    if decade==5: return "wan-candidate-manifest-decides"
    return "lan-only"

def build(root=ROOT):
    manifest = root/"_MANIFEST.tsv"
    rows=list(csv.DictReader(manifest.open(encoding="utf-8"),delimiter="\t")) if manifest.exists() else []
    modules=[]; errors=[]
    seen_num={}; seen_id={}
    for r in rows:
        rel=r["datei"]; num=int(r["nummer"]); decade=int(r["dekade"])
        path=root/"5-medinix-core"/rel
        header=parse_header(path.read_text(encoding="utf-8",errors="replace")) if path.exists() else {}
        if not path.exists(): errors.append(f"Manifest-Datei fehlt: {rel}")
        if header.get("num") and int(header["num"])!=num: errors.append(f"num-Drift {rel}: Manifest {num} Header {header['num']}")
        if num in seen_num: errors.append(f"doppelte num {num}")
        seen_num[num]=rel
        slug=header.get("id") or re.sub(r"^\d+-","",Path(rel).stem)
        if slug in seen_id: errors.append(f"doppelte Modul-ID {slug}")
        seen_id[slug]=rel
        upstream=header.get("upstream","")
        project=None
        gm=re.fullmatch(r"github:([^/]+)/(.+)",upstream or "")
        if gm: project=f"project:{gm.group(2).lower()}"
        modules.append({
            "ref":f"module:{slug}","anchor":f"medinix:{50+decade}/{slug}","num":num,"decade":50+decade,
            "role":ROLES.get(decade,"unknown"),"title":header.get("title",slug),"status":header.get("status","unknown"),
            "path":f"5-medinix-core/{rel}","klasse":r.get("klasse",""),"version_source":r.get("version_source",""),
            "exposure":exposure(num,decade),"owner_class":"manifest+header","gesetz":"gesetz:dezimalrahmen",
            "gate":"registry_ssot","issue":"#130","project_ref":project,
            "provides":header.get("provides",[]),"requires":header.get("requires",[]),
            "anchors":header.get("anchors",[]),"verification":{"state":"extracted","evidence":[f"5-medinix-core/{rel}","_MANIFEST.tsv"]},
            "breadcrumb":f"5 -> {50+decade} -> {slug} -> 5-medinix-core/{rel}",
        })
    projects={}
    for m in modules:
        if m["project_ref"]:
            projects.setdefault(m["project_ref"],{"ref":m["project_ref"],"modules":[],"verification":{"state":"extracted","evidence":[]}})
            projects[m["project_ref"]]["modules"].append(m["ref"])
    packages=[]
    pkg_root=root/"packages"
    if pkg_root.exists():
        for d in sorted(p for p in pkg_root.iterdir() if p.is_dir()):
            packages.append({"ref":f"package:{d.name}","anchor":f"medinix:package/{d.name}","path":f"packages/{d.name}",
                             "verification":{"state":"extracted","evidence":[f"packages/{d.name}"]}})
    # Namenskollisionen sind durch typisierte Refs erlaubt, untypisiert verboten.
    plain={}
    for e in modules+packages:
        plain.setdefault(e["ref"].split(":",1)[1],[]).append(e["ref"])
    collisions={k:v for k,v in plain.items() if len(v)>1}
    registry={"schema":"medinix-registry-view/v1","generated":True,"source_of_truth":"medinix.manifest + nixmeta-Header",
              "projects":sorted(projects.values(),key=lambda x:x["ref"]),"modules":sorted(modules,key=lambda x:x["num"]),
              "packages":packages,"collisions_typisiert":collisions,"errors":errors}
    registry["input_hash"]=hashlib.sha256(json.dumps({k:registry[k] for k in ("projects","modules","packages")},sort_keys=True).encode()).hexdigest()
    return registry

def route_cards(reg):
    lines=["# Route-Cards (generiert, nicht handpflegen)",""]
    for d in sorted({m["decade"] for m in reg["modules"]}):
        lines += [f"## {d} {ROLES[d-50]}",""]
        for m in [x for x in reg["modules"] if x["decade"]==d]:
            lines.append(f"- `{m['anchor']}` {m['num']} {m['title']} | {m['exposure']} | Gate {m['gate']} | {m['breadcrumb']}")
        lines.append("")
    return "\n".join(lines)

def resolve(reg,query):
    q=query.lower(); hits=[]
    for e in reg["modules"]+reg["packages"]+reg["projects"]:
        hay=json.dumps(e,ensure_ascii=False).lower()
        if q in hay: hits.append(e)
    return hits

def preview(reg):
    variants={}
    for role in sorted({m["role"] for m in reg["modules"]}):
        variants[role]=[m["ref"] for m in reg["modules"] if m["role"]==role]
    return {"schema":"medinix-service-manifest-preview/v1","generated":True,"input_hash":reg["input_hash"],
            "services":[m["ref"] for m in reg["modules"]],"variants_by_role":variants}

def almanach(reg):
    lines=["# Almanach Dezimalrahmen (generiert)","","Projektziffer 5, Dekaden 50-59, Anker medinix:<dekade>/<dienst>.",""]
    for d in range(50,60):
        ms=[m for m in reg["modules"] if m["decade"]==d]
        lines.append(f"- {d} {ROLES[d-50]}: {len(ms)} Module")
    lines += ["",f"Module {len(reg['modules'])}, Projekte {len(reg['projects'])}, Pakete {len(reg['packages'])}"]
    return "\n".join(lines)+"\n"

def main(argv=None):
    ap=argparse.ArgumentParser(); ap.add_argument("--root",default=str(ROOT))
    ap.add_argument("--check",action="store_true"); ap.add_argument("--json",action="store_true")
    ap.add_argument("--cards",action="store_true"); ap.add_argument("--almanach",action="store_true")
    ap.add_argument("--preview",action="store_true"); ap.add_argument("--resolve")
    a=ap.parse_args(argv); reg=build(Path(a.root))
    if a.resolve:
        hits=resolve(reg,a.resolve); print(json.dumps(hits,indent=2,ensure_ascii=False)); return 0 if hits else 1
    if a.cards: print(route_cards(reg)); return 0
    if a.almanach: print(almanach(reg),end=""); return 0
    if a.preview: print(json.dumps(preview(reg),indent=2,ensure_ascii=False)); return 0
    if a.json: print(json.dumps(reg,indent=2,ensure_ascii=False)); return 0
    # --check ist Default
    if reg["errors"]:
        print("ROT registry_ssot:"); [print(" -",e) for e in reg["errors"]]; return 1
    if not reg["modules"]: print("ROT registry_ssot: keine Module"); return 1
    print(f"OK registry_ssot: {len(reg['modules'])} Module, {len(reg['projects'])} Projekte, {len(reg['packages'])} Pakete, Kollisionen typisiert {sorted(reg['collisions_typisiert'])}")
    return 0
if __name__=="__main__": sys.exit(main())
