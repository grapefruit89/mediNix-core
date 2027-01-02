#!/usr/bin/env python3
"""Tests Dienst-Verdrahtungs-Matrix (#285/#117), synthetische Fixture.

Mutationstests: Hand-Edit an der Matrix, Register-Dienst ohne Manifest,
WAN ausserhalb 55-core und 55-WAN ohne authMode muessen rot werden.
"""
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/checks"))
from dienst_verdrahtung import Fehler, check, render  # noqa: E402

CONTRACT = """
transport = lib.mkOption { default = "tcp"; };
stateMode = lib.mkOption { default = "stateful"; };
realization = lib.mkOption { default = "module"; };
hardeningProfile = lib.mkOption { default = "base"; };
authMode = lib.mkOption { type = lib.types.enum [ "unspecified" ]; default = "unspecified"; };
allowUnauthenticated = lib.mkOption { default = false; };
needsSharedGroup = lib.mkOption { default = false; };
persist = lib.mkOption { default = true; };
wanAllowed = lib.mkOption { default = if lib.hasAttr name register.programs then register.wanOf name else false; };
"""
FACTORY = """
updateMechanism ? "External",
{ medinix.manifest.${name} = {
  unitName = name; transport = "tcp"; stateMode = "stateful";
  hardeningProfile = "dotnet"; accessGroup = "internal";
}; }
environment.DOTNET_EnableDiagnostics = "0";
"""
PROV = "requires = coreApiReadyTargets;\n"


def fixture(root: Path) -> None:
    (root / "5-medinix-core/50-foundation").mkdir(parents=True)
    (root / "5-medinix-core/53-ingestion").mkdir(parents=True)
    (root / "5-medinix-core/55-core").mkdir(parents=True)
    (root / "5-medinix-core/lib").mkdir(parents=True)
    register = {"programs": {
        "jellyfin": {"num": 551, "rolle": "dienst", "wan": True,
                     "module": "5-medinix-core/55-core/551-jellyfin.nix"},
        "sonarr": {"num": 532, "rolle": "dienst", "wan": False,
                   "module": "5-medinix-core/53-ingestion/531-core-arrs.nix"},
        "restic": {"num": None, "rolle": "komponente", "wan": False,
                   "module": "5-medinix-core/57-maintenance/576-backup.nix"},
    }}
    (root / "5-medinix-core/50-foundation/programm-register.json").write_text(
        json.dumps(register))
    (root / "5-medinix-core/lib/service-contract.nix").write_text(CONTRACT)
    (root / "5-medinix-core/lib/arr-factory.nix").write_text(FACTORY)
    (root / "5-medinix-core/53-ingestion/538-provisioning.nix").write_text(PROV)
    (root / "5-medinix-core/53-ingestion/531-core-arrs.nix").write_text(
        '((import ../lib/arr-factory.nix { }).mk {\n  name = "sonarr";\n})\n')
    (root / "5-medinix-core/53-ingestion/534-extended-arrs.nix").write_text("{}\n")
    (root / "5-medinix-core/55-core/551-jellyfin.nix").write_text(
        '{ medinix.manifest.jellyfin = {\n'
        '  unitName = "jellyfin"; transport = "tcp"; stateMode = "stateful";\n'
        '  accessGroup = "stream"; authMode = "oidc-plugin";\n}; }\n')


def main() -> int:
    faelle = 0
    with tempfile.TemporaryDirectory() as td:
        root = Path(td)
        fixture(root)
        text = render(root)
        faelle += 1
        assert "| jellyfin | 551 | 55 | 5510 | 5510 | tcp | stream |" in text
        assert "oidc-plugin · Pocket ID/Passkey" in text
        assert "| sonarr | 532 | 53 | 5320 |" in text  # Factory-Expansion
        assert "API v3 (Factory-Default)" in text
        assert "| restic | — |" in text  # Komponente ohne Manifest sichtbar
        assert "AllowedHosts" in text and "FEHLT" in text  # #117-Luecke sichtbar
        assert render(root) == text  # bytegleich bei zwei Laeufen
        faelle += 1
        # Drift: Hand-Edit an der Matrix wird rot.
        (root / "5-medinix-core/_VERDRAHTUNG.md").write_text(text)
        assert check(root) == []
        (root / "5-medinix-core/_VERDRAHTUNG.md").write_text(text + "hand\n")
        assert check(root), "Hand-Edit muss rot sein"
        faelle += 1
        # Mutation: Register-Dienst ohne Manifest -> fail-closed.
        reg_pfad = root / "5-medinix-core/50-foundation/programm-register.json"
        reg = json.loads(reg_pfad.read_text())
        reg["programs"]["gatus"] = {"num": 582, "rolle": "dienst", "wan": False,
                                    "module": "x.nix"}
        reg_pfad.write_text(json.dumps(reg))
        try:
            render(root)
            raise AssertionError("Dienst ohne Manifest muss rot sein")
        except Fehler as e:
            assert "gatus" in str(e)
        faelle += 1
        # Mutation: WAN ausserhalb 55-core -> rot.
        del reg["programs"]["gatus"]
        reg["programs"]["sonarr"]["wan"] = True
        reg_pfad.write_text(json.dumps(reg))
        try:
            render(root)
            raise AssertionError("WAN ausserhalb 55 muss rot sein")
        except Fehler as e:
            assert "sonarr" in str(e)
        faelle += 1
        # Mutation: 55-WAN ohne authMode -> rot.
        reg["programs"]["sonarr"]["wan"] = False
        reg_pfad.write_text(json.dumps(reg))
        modul = root / "5-medinix-core/55-core/551-jellyfin.nix"
        modul.write_text(modul.read_text().replace('authMode = "oidc-plugin";', ""))
        try:
            render(root)
            raise AssertionError("55-WAN ohne authMode muss rot sein")
        except Fehler as e:
            assert "jellyfin" in str(e)
        faelle += 1
    print(f"OK dienst_verdrahtung {faelle} Faelle")
    return 0


if __name__ == "__main__":
    sys.exit(main())
