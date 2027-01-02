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
    # #186: VM-Testbaum-Vertrag statt Stichprobe. Alle Long-Timeouts liegen
    # in 180-300 s, Fast bleibt <=60 s, Filter-Allowlist bleibt eng/exakt,
    # README nennt den offenen vm-long-Build-Beweis ehrlich (kein Fake).
    import re
    t=(ROOT/"tests/vm/long.nix").read_text()
    long_timeouts=[int(x) for x in re.findall(r"timeout=(\d+)",t)]
    assert long_timeouts and all(180<=x<=300 for x in long_timeouts), long_timeouts
    assert "vmStability.wrap" in t and t.count("machine.fail(")>=4  # kein Softpass
    f=(ROOT/"tests/vm/fast.nix").read_text()
    fast_timeouts=[int(x) for x in re.findall(r"timeout=(\d+)",f)]
    assert fast_timeouts and all(x<=60 for x in fast_timeouts), fast_timeouts
    s=(ROOT/"tests/vm/vm-stability.nix").read_text()
    assert "serialLogFilter" in s and "boot = 300" in s and "service = 240" in s and "probe = 180" in s
    filt=re.search(r"serialLogFilter = \[(.*?)\];",s,re.S).group(1)
    entries=re.findall(r'"([^"]+)"',filt)
    assert entries==["iTCO_wdt","watchdog: BUG: soft lockup"], entries
    readme=(ROOT/"tests/vm/README.md").read_text()
    assert "noch nicht angewendet" in readme and "nix build -L .#checks.x86_64-linux.vm-long" in readme
if __name__=="__main__":
    for n,f in sorted(globals().items()):
        if n.startswith("test_"): f(); print("OK",n)
