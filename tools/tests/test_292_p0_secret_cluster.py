#!/usr/bin/env python3
"""P0 #292 secret-cluster gate: no argv secret, no stdout decrypt, explicit key."""
import pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
cli = (ROOT / "packages/medinix-cli/cli.nix").read_text()
creds = (ROOT / "5-medinix-core/lib/creds.nix").read_text()
checks = {
    "no-decrypt-to-stdout": 'systemd-creds decrypt "$dir/$name.encrypted" -' not in cli,
    "no-argv-value": "printf '%s' \"$3\"" not in cli and "refusing secret value in argv" in cli,
    "explicit-with-key": '--with-key="$key"' in cli and "key=host+tpm2" in cli,
    "blob-0600": 'chmod 0600 "$dir/$name.encrypted"' in cli,
    "dir-0700": 'install -d -m 0700 "$dir"' in cli,
    "creds-instruction-key": "--with-key=host+tpm2" in creds and "echo -n SECRET" not in creds,
}
failed = [k for k, v in checks.items() if not v]
for k, v in checks.items(): print(("ok  " if v else "FAIL"), k)
sys.exit(1 if failed else 0)
