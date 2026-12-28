#!/usr/bin/env python3
"""Tests fuer Agent-Guard #48: disko-Wrapper und Notfall-Runbook."""
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODULE = (ROOT / "5-medinix-core/59-guardrails/594-agent-guard.nix").read_text(encoding="utf-8")
GUARD = ROOT / "5-medinix-core/59-guardrails/disko-guard.sh"
DEFAULT = (ROOT / "5-medinix-core/default.nix").read_text(encoding="utf-8")
RUNBOOK = ROOT / "docs/EMERGENCY-RECOVERY.md"
HANDOFF = (ROOT / "docs/ADMIN-HANDOFF.md").read_text(encoding="utf-8")

failures: list[str] = []
checks = 0


def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)


expect("modul-opt-in", "agentGuard.enable" in MODULE and "mkIf cfg.security.agentGuard.enable" in MODULE)
expect("host-option-default-false", "agentGuard = {" in DEFAULT and "default = false;" in DEFAULT)
expect("wrapper-im-paket", 'writeShellScriptBin "disko"' in MODULE and "disko-guard.sh" in MODULE and "${pkgs.disko}/bin/disko" in MODULE)
expect("runbook-existiert-und-verlinkt", RUNBOOK.exists() and "EMERGENCY-RECOVERY.md" in HANDOFF)
text = RUNBOOK.read_text(encoding="utf-8") if RUNBOOK.exists() else ""
expect("runbook-live-usb-generationen", "Live-USB" in text and "Generationen" in text and "nixos-install" in text)

env = {"PATH": "/usr/bin:/bin", "MEDINIX_REAL_DISKO": "/bin/echo"}
for name, args, allow, want_ok in [
    ("dry-run-erlaubt", ["--dry-run", "--mode", "destroy,format,mount"], "0", True),
    ("help-erlaubt", ["--help"], "0", True),
    ("destroy-blockiert", ["--mode", "destroy,format,mount"], "0", False),
    ("destroy-mit-override", ["--mode", "destroy,format,mount"], "1", True),
]:
    e = dict(env)
    e["MEDINIX_ALLOW_DISKO_DESTROY"] = allow
    r = subprocess.run(["bash", str(GUARD), *args], check=False, env=e, capture_output=True, text=True)
    ok = (r.returncode == 0) if want_ok else (r.returncode != 0 and "ALLOWED" not in r.stdout)
    expect(name, ok)

if failures:
    print(f"FAIL agent-guard-tests: {failures} ({checks} Checks)")
    raise SystemExit(1)
print(f"OK agent-guard-tests: {checks} Checks (opt-in Wrapper, Dry-Run frei, destruktiv nur mit Override, Runbook verlinkt).")
