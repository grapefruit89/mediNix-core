#!/usr/bin/env python3
"""#236 negative gate: no CrowdSec secret in argv/env/log, exact modes.

Scans 516 + 521 and, if present, any extracted 516 runtime script under
scripting/runtime/ (extraction must not reintroduce the pre-#247 leaks:
console-enroll argv, 2>&1 into the key file, chmod 0440/0644, key in log).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FILES = [
    ROOT / "5-medinix-core/51-access/516-crowdsec.nix",
    ROOT / "5-medinix-core/52-security/521-creds.nix",
]
runtime = ROOT / "scripting/runtime"
if runtime.is_dir():
    FILES += sorted(runtime.glob("*516*.sh"))

# Executable code only: drop comment lines so prose may name the anti-pattern.
def code(path: Path) -> str:
    return "\n".join(
        line for line in path.read_text(encoding="utf-8").splitlines()
        if not line.lstrip().startswith("#")
    )

failures: list[str] = []
checks = 0

def expect(name: str, cond: bool) -> None:
    global checks
    checks += 1
    if not cond:
        failures.append(name)

for path in FILES:
    text = code(path)
    tag = path.name
    expect(f"{tag}:kein-enroll-argv", not re.search(r"console\s+enroll\s+\"", text)
           and "enrollKeyFile" not in text and "$(<" not in text)
    expect(f"{tag}:kein-2>&1", "2>&1" not in text)
    expect(f"{tag}:keine-offenen-modi", "chmod 0440" not in text
           and "chmod 0644" not in text and "440|640" not in text)
    expect(f"{tag}:kein-key-ins-log", not re.search(r"cat\s+\"?\$(key_file|key_tmp)", text))

mod = code(FILES[0])
expect("516:enroll-assertion-aus", "enrollKeyCredential == null" in mod)
expect("516:bouncer-key-0400", 'chmod 0400 "$key_tmp"' in mod and 'chmod 0400 "$key_file"' in mod)
expect("516:stderr-getrennt", '>"$key_tmp" 2>"$err_file"' in mod)
expect("516:fehlerlog-0600", 'chmod 0600 "$log"' in mod and 'chmod 0600 "$log" || true' not in mod)
expect("516:leerer-key-abgelehnt", '[ ! -s "$key_tmp" ]' in mod)
expect("516:audit-exakt", '"bouncer API key" "400"' in mod
       and '"bouncer register log" "600"' in mod and '"LAPI credentials" "400|600"' in mod)
expect("516:audit-symlink", 'if [ -L "$1" ]' in mod)
expect("516:audit-vor-setup", 'requires = [ "mediNix-crowdsec-secrets-audit.service" ]' in mod)
creds = code(FILES[1])
expect("521:frist-pflicht", "allowPlainCredentialFilesUntil" in creds
       and "(0[1-9]|1[0-2])" in creds)
expect("521:inventar", "plainCredentialInventory" in creds)
expect("521:crowdsec-slots", all(s in creds for s in
       ('"crowdsec-capi"', '"crowdsec-lapi"', '"crowdsec-bouncer-key"')))

if failures:
    print(f"FAIL 236-secret-leaks: {failures} ({checks} Checks, {len(FILES)} Dateien)")
    sys.exit(1)
print(f"OK 236-secret-leaks: {checks} Checks, {len(FILES)} Dateien")
