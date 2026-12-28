#!/usr/bin/env python3
"""Negativtests Rest #182-#186: Generator-Drift, Skill-Archiv, Fuzz-Vertrag, VM-Timeouts."""
import importlib.util
import json
import sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]; sys.path.insert(0,str(ROOT/"tools/checks"))
import adr_index
import gate_inventory
import skill_rules
def test_adr_drift():
    assert adr_index.check(ROOT)==[]
    data=json.loads((ROOT/"docs/adr/llm-index.json").read_text()); assert data["non_canonical"][0]["expires"]=="2027-01-31"
    assert len(data["canonical"])==len(list((ROOT/"docs/adr").glob("ADR-*.md")))
def test_gate_inventory_drift():
    assert gate_inventory.check(ROOT)==[]; assert "80 Flake" not in (ROOT/"docs/gate-inventory.md").read_text()
def test_skill_rules(): assert skill_rules.check(ROOT)==[]
def test_fuzz_contract():
    spec=importlib.util.spec_from_file_location("fuzz",ROOT/"tools/tests/network-fault-fuzz.py"); m=importlib.util.module_from_spec(spec); sys.modules["fuzz"]=m; spec.loader.exec_module(m)
    cfg={"lanMetric":100,"wlanMetric":200,"lanV6Metric":100,"wlanV6Metric":200,"lanSendRelease":False,"wlanSendRelease":False,"lanDNSDefaultRoute":False,"wlanDNSDefaultRoute":False,"lanActivationPolicy":"up","wlanActivationPolicy":"up","lanRequiredForOnline":"no","wlanRequiredForOnline":"no","wpaRestart":"always","resetStates":["no-carrier","off","dormant"],"healthyStates":["routable","configured"],"recoveryTimerPresent":False,"recoveryServicePresent":True}
    m.check_config(cfg)
    bad=dict(cfg,recoveryTimerPresent=True)
    try: m.check_config(bad); raise AssertionError("Timer muss rot sein")
    except RuntimeError: pass
    # Zwei-Laeufe-Determinismus der Szenario-Erzeugung (ohne nix-Fixture)
    assert m.generate_scenario(20261216)==m.generate_scenario(20261216)
def test_vm_timeouts():
    t=(ROOT/"tests/vm/long.nix").read_text(); assert "timeout=90" not in t and "timeout=60" not in t and "timeout=300" in t
    s=(ROOT/"tests/vm/vm-stability.nix").read_text(); assert "serialLogFilter" in s and "boot = 300" in s
if __name__=="__main__":
    for n,f in sorted(globals().items()):
        if n.startswith("test_"): f(); print("OK",n)
