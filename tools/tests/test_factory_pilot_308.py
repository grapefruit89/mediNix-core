#!/usr/bin/env python3
"""#308 Factory-Pilot: kein stiller Profil-Fallback, 580 ohne Hand-Hardening."""
from pathlib import Path
root = Path(__file__).resolve().parents[2]
factory = (root / "5-medinix-core/lib/service-factory.nix").read_text()
victoria = (root / "5-medinix-core/58-observability/580-victoria.nix").read_text()
assert "or profiles.base" not in factory, "stiller base-Fallback ist zurueck"
assert "unknown hardening profile" in factory
assert factory.count("selectedProfile") == 4
assert victoria.count("hardeningOnly = true") == 3
for unit in ("medinix-collector-tls-init", "victorialogs", "victoriametrics"):
    assert f'name = "{unit}"' in victoria
hand_keys = ["NoNewPrivileges", "ProtectHome", "PrivateTmp", "PrivateDevices",
             "ProtectKernelTunables", "RestrictNamespaces", "LockPersonality",
             "MemoryDenyWriteExecute", "CapabilityBoundingSet"]
hand = sum(victoria.count(k + " =") for k in hand_keys)
assert hand == 0, f"Hand-Hardening in 580: {hand}"
# Sichtbare Abweichungen bleiben im Modul, Policy nicht in der Factory.
for needle in ('UMask = "0077"', 'IPAddressDeny = "any"', "LoadCredentialEncrypted"):
    assert needle in victoria
print("factory-pilot-308: OK (3 Units, 0 Hand-Hardening-Keys, Profil fail-closed)")
