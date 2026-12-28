#!/usr/bin/env python3
"""Tests Registry-Sicht (Refs #16 #130 #132 #105), synthetische Fixture."""
import sys
import tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"tools/checks"))
from registry_ssot import build, resolve, route_cards, preview, almanach

def fixture(root):
    (root/"5-medinix-core/51-access").mkdir(parents=True)
    (root/"5-medinix-core/55-core").mkdir(parents=True)
    (root/"packages/droppedneedle").mkdir(parents=True)
    (root/"_MANIFEST.tsv").write_text(
      "datei\tnummer\tdekade\tklasse\tversion_source\tsektionen\tregistry\ttraeger\n"
      "51-access/511-caddy.nix\t511\t1\tmodul\tnixpkgs\t0\t\t\n"
      "55-core/556-droppedneedle.nix\t556\t5\tmodul\tgithub-release\t0\t\t\n")
    (root/"5-medinix-core/51-access/511-caddy.nix").write_text('# ---\n# id: "caddy"\n# kind: module\n# num: 511\n# title: "Caddy"\n# status: active\n# upstream: "github:caddyserver/caddy"\n# provides: ["caddy"]\n# requires: ["framework"]\n# ---\n{}\n')
    (root/"5-medinix-core/55-core/556-droppedneedle.nix").write_text('# ---\n# id: "droppedneedle"\n# kind: module\n# num: 556\n# title: "DroppedNeedle"\n# status: active\n# upstream: "github:DroppedNeedle/DroppedNeedle"\n# ---\n{}\n')

def main():
    with tempfile.TemporaryDirectory() as td:
        root=Path(td); fixture(root); reg=build(root)
        assert not reg["errors"], reg["errors"]
        assert len(reg["modules"])==2 and len(reg["projects"])==2 and len(reg["packages"])==1
        # Kollision Modul/Paket nur typisiert erlaubt
        assert reg["collisions_typisiert"]["droppedneedle"]==["module:droppedneedle","package:droppedneedle"]
        assert resolve(reg,"caddy")[0]["anchor"]=="medinix:51/caddy"
        assert resolve(reg,"556")[0]["exposure"]=="wan-candidate-manifest-decides"
        assert "Route-Cards" in route_cards(reg) and "51 ingress" in route_cards(reg)
        p=preview(reg); assert p["variants_by_role"]["core"]==["module:droppedneedle"]
        assert "Module 2" in almanach(reg)
        # Negativ: num-Drift rot
        f=root/"5-medinix-core/51-access/511-caddy.nix"
        f.write_text(f.read_text().replace("num: 511","num: 512"))
        assert build(root)["errors"]
    print("OK registry_ssot 7 Faelle")
    return 0
if __name__=="__main__": sys.exit(main())
