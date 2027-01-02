#!/usr/bin/env python3
"""Dienst-Verdrahtungs-Matrix: generierte Sicht aus Register + Manifest (#285/#117).

Pilot-Scheibe 1 von #285: keine neue Schicht, kein neues Programm, keine
Basis-Engine. Abgeleitet wird nur aus vorhandenen Quellen:

  * Register  5-medinix-core/50-foundation/programm-register.json
              (Nummer, Modul, WAN, Kategorie, Rolle -- kuratierte SSOT)
  * Manifest  medinix.manifest.<name> = { ... } in den Dienstmodulen
              (Transport, State, Route/accessGroup, Auth/authMode, Profil)
  * Arr-Factory-Template (lib/arr-factory.nix) + Aufrufe in 531/534
              (Sonarr/Radarr/Readarr/Lidarr/Prowlarr, Rolle, apiVersion)
  * Defaults  lib/service-contract.nix (benannte Defaults, sichtbar statt
              versteckt; fehlt ein erwartetes Default-Muster -> rot)

Fail-closed: ein Register-Dienst (rolle=dienst) ohne Manifest-Eintrag,
doppelte Manifest-Namen, WAN ausserhalb 55-core (Ausnahmen nur 511/512)
oder ein WAN-Dienst in 55-core ohne deklarierte authMode machen den
Check rot, statt still eine unvollstaendige Matrix zu zeigen.
Nicht-literale Manifest-Werte (z. B. accessGroup = cfg.pocketId.exposure)
werden als Ausdruck gezeigt, nie geraten.

Aufruf:  python3 -B tools/checks/dienst_verdrahtung.py [--write] [--root PFAD]
Ohne --write: Drift-Check gegen 5-medinix-core/_VERDRAHTUNG.md (Hand-Edit rot).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REGISTER_REL = "5-medinix-core/50-foundation/programm-register.json"
CONTRACT_REL = "5-medinix-core/lib/service-contract.nix"
FACTORY_REL = "5-medinix-core/lib/arr-factory.nix"
PROVISIONING_REL = "5-medinix-core/53-ingestion/538-provisioning.nix"
MATRIX_REL = "5-medinix-core/_VERDRAHTUNG.md"
# WAN-Ausnahmen ausserhalb 55-core: Edge + IdP (service-contract wanAllowed).
WAN_AUSNAHMEN = {511, 512}
SKALARE = ("transport", "stateMode", "realization", "accessGroup",
           "authMode", "hardeningProfile", "unitName", "wanAllowed",
           "needsSharedGroup")
# Erwartete benannte Defaults in service-contract.nix: Option -> Muster.
# Fehlt eines, ist die Default-Landschaft geaendert und die Matrix luegt -> rot.
DEFAULT_MUSTER = {
    "transport": r'transport = lib\.mkOption \{[^}]*?default = "tcp";',
    "stateMode": r'stateMode = lib\.mkOption \{[^}]*?default = "stateful";',
    "realization": r'realization = lib\.mkOption \{[^}]*?default = "module";',
    "hardeningProfile": r'hardeningProfile = lib\.mkOption \{[^}]*?default = "base";',
    "authMode": r'authMode = lib\.mkOption \{.*?default = "unspecified";',
    "allowUnauthenticated": r'allowUnauthenticated = lib\.mkOption \{[^}]*?default = false;',
    "needsSharedGroup": r'needsSharedGroup = lib\.mkOption \{[^}]*?default = false;',
    "persist (Backup)": r'persist = lib\.mkOption \{[^}]*?default = true;',
    "wanAllowed": r'wanAllowed = lib\.mkOption \{[^}]*?default = if lib\.hasAttr name register\.programs then register\.wanOf name else false;',
}


class Fehler(Exception):
    pass


def _block(text: str, start: int) -> str:
    """Klammerbalancierter Block ab der oeffnenden Klammer an Position start."""
    tiefe = 0
    for i in range(start, len(text)):
        if text[i] == "{":
            tiefe += 1
        elif text[i] == "}":
            tiefe -= 1
            if tiefe == 0:
                return text[start:i + 1]
    raise Fehler("unbalancierter Manifest-Block")


def _skalare(block: str) -> dict[str, str]:
    werte: dict[str, str] = {}
    for key in SKALARE:
        m = re.search(rf"(?m)(?:^|[;{{])\s*{key}\s*=\s*([^;]+);", block)
        if m:
            werte[key] = m.group(1).strip().strip('"')
    m = re.search(r"(?m)^\s*num\s*=\s*(\d+)\s*;", block)
    if m:
        werte["num"] = m.group(1)
    return werte


def manifeste(root: Path) -> dict[str, dict]:
    """Manifest-Eintraege aus Modulen + Arr-Factory-Expansion."""
    eintraege: dict[str, dict] = {}
    basis = root / "5-medinix-core"
    for pfad in sorted(basis.rglob("*.nix")):
        text = pfad.read_text(encoding="utf-8", errors="replace")
        for m in re.finditer(r"medinix\.manifest\.([a-z][a-z0-9-]*)\s*=\s*\{", text):
            name = m.group(1)
            if name in eintraege:
                raise Fehler(f"doppelter Manifest-Eintrag: {name}")
            eintraege[name] = {
                "werte": _skalare(_block(text, m.end() - 1)),
                "quelle": pfad.relative_to(root).as_posix(),
            }
    # Arr-Factory: Template-Werte gelten fuer jeden mk-Aufruf in 531/534.
    fabrik = (root / FACTORY_REL).read_text(encoding="utf-8", errors="replace")
    tm = re.search(r"medinix\.manifest\.\$\{name\}\s*=\s*\{", fabrik)
    if not tm:
        raise Fehler(f"Arr-Factory-Template fehlt in {FACTORY_REL}")
    template = _skalare(_block(fabrik, tm.end() - 1))
    for rel in ("5-medinix-core/53-ingestion/531-core-arrs.nix",
                "5-medinix-core/53-ingestion/534-extended-arrs.nix"):
        text = (root / rel).read_text(encoding="utf-8", errors="replace")
        for m in re.finditer(r'arr-factory\.nix[^)]*\)\.mk \{', text):
            block = _block(text, m.end() - 1)
            name_m = re.search(r'(?m)^\s*name\s*=\s*"([a-z0-9-]+)";', block)
            if not name_m:
                raise Fehler(f"Arr-Factory-Aufruf ohne name in {rel}")
            name = name_m.group(1)
            if name in eintraege:
                raise Fehler(f"doppelter Manifest-Eintrag: {name}")
            rolle = re.search(r'(?m)^\s*role\s*=\s*"([^"]+)";', block)
            api = re.search(r'(?m)^\s*apiVersion\s*=\s*"([^"]+)";', block)
            werte = dict(template)
            werte["unitName"] = name
            werte["arrRolle"] = rolle.group(1) if rolle else "media-manager (Factory-Default)"
            werte["apiVersion"] = api.group(1) if api else (
                "v3 (Factory-Default)" if name in ("sonarr", "radarr") else "v1 (Factory-Default)")
            eintraege[name] = {"werte": werte, "quelle": f"{rel} via {FACTORY_REL}"}
    return eintraege


def defaults(root: Path) -> list[str]:
    text = (root / CONTRACT_REL).read_text(encoding="utf-8", errors="replace")
    zeilen = []
    for option, muster in DEFAULT_MUSTER.items():
        if not re.search(muster, text, re.S):
            raise Fehler(f"Default-Muster fehlt in {CONTRACT_REL}: {option} "
                         "(Default-Landschaft geaendert, Matrix erst anpassen)")
        zeilen.append(option)
    return zeilen


def provisionierung(root: Path) -> list[tuple[str, str]]:
    """#117-Kette als Textbeweis: was ist verdrahtet, was fehlt sichtbar."""
    fabrik = (root / FACTORY_REL).read_text(encoding="utf-8", errors="replace")
    prov = (root / PROVISIONING_REL).read_text(encoding="utf-8", errors="replace")
    return [
        ("Update-Mechanismus hart External (Factory-Default)",
         "ja" if 'updateMechanism ? "External"' in fabrik else "NEIN"),
        (".NET Diagnostic Port aus (DOTNET_EnableDiagnostics=0)",
         "ja" if 'DOTNET_EnableDiagnostics = "0"' in fabrik else "NEIN"),
        ("Provisioning haengt an API-Ready-Targets (requires, fail-closed)",
         "ja" if "requires = coreApiReadyTargets" in prov else "NEIN"),
        ("Kein stilles || true in Factory/Provisioning",
         "ja" if "|| true" not in fabrik and "|| true" not in prov else "NEIN"),
        ("AllowedHosts/TrustedNetworks aus Cluster abgeleitet (#117 offen)",
         "ja" if "AllowedHosts" in fabrik else "FEHLT"),
    ]


def zeilen(root: Path) -> tuple[list[dict], list[str]]:
    register = json.loads((root / REGISTER_REL).read_text(encoding="utf-8"))["programs"]
    man = manifeste(root)
    defaults(root)
    fehler: list[str] = []
    rows: list[dict] = []
    for name, prog in register.items():
        num = prog.get("num")
        eintrag = man.get(name)
        if prog.get("rolle") == "dienst" and eintrag is None:
            fehler.append(f"Register-Dienst ohne Manifest-Eintrag: {name}")
        if prog.get("wan") and num is not None and not (550 < num < 560) \
                and num not in WAN_AUSNAHMEN:
            fehler.append(f"WAN ausserhalb 55-core ohne Edge/IdP-Ausnahme: {name} ({num})")
        werte = eintrag["werte"] if eintrag else {}
        if prog.get("wan") and num is not None and 550 < num < 560 \
                and werte.get("authMode", "unspecified") == "unspecified":
            fehler.append(f"55-core-WAN-Dienst ohne deklarierte authMode: {name}")
        rows.append({"name": name, "num": num, "wan": bool(prog.get("wan")),
                     "rolle": prog.get("rolle", "?"), "modul": prog.get("module", "?"),
                     "werte": werte, "quelle": eintrag["quelle"] if eintrag else "—"})
    for name, eintrag in man.items():
        if name not in register:  # Manifest ohne Register: sichtbar, nicht versteckt
            num = eintrag["werte"].get("num")
            rows.append({"name": name, "num": int(num) if num else None, "wan": False,
                         "rolle": "manifest-only", "modul": eintrag["quelle"],
                         "werte": eintrag["werte"], "quelle": eintrag["quelle"]})
    rows.sort(key=lambda r: (r["num"] is None, r["num"] or 0, r["name"]))
    return rows, fehler


def _zelle(row: dict) -> list[str]:
    w, num = row["werte"], row["num"]
    transport = w.get("transport", "— (kein Manifest)")
    port = str(num * 10) if num and transport == "tcp" else "—"
    uid = str(num * 10) if num else "—"
    dekade = f"5{(num // 10) % 10}" if num else "—"
    state = f"/var/lib/{w.get('unitName', row['name'])}" if w.get("stateMode") == "stateful" else "—"
    backup = "ja (persist-Default)" if state != "—" else "—"
    auth = w.get("authMode", "unspecified (Default)")
    if row["wan"] and num and 550 < num < 560:
        auth += (" · WAN, App-Login-Ausnahme" if auth == "app-login"
                 else " · Pocket ID/Passkey")
    elif not row["wan"]:
        auth += " · mTLS/intern"
    rolle = w.get("arrRolle", "")
    kette = {"media-manager": "Prowlarr+SABnzbd+Provisioning (538)",
             "media-manager (Factory-Default)": "Prowlarr+SABnzbd+Provisioning (538)",
             "indexer": "Media-Manager-Sync+Provisioning (538)"}.get(
                 rolle, "— (keine Kette im Manifest deklariert)")
    if w.get("apiVersion"):
        kette += f" · API {w['apiVersion']}"
    return [row["name"], str(num or "—"), dekade, port, uid, transport,
            w.get("accessGroup", "none (Default)"), auth,
            "WAN" if row["wan"] else "nein", state, backup, kette]


def render(root: Path = ROOT) -> str:
    rows, fehler = zeilen(root)
    if fehler:
        raise Fehler("; ".join(fehler))
    eingaben = [REGISTER_REL, CONTRACT_REL, FACTORY_REL, PROVISIONING_REL]
    eingaben += sorted({r["quelle"].split(" via ")[0] for r in rows if r["quelle"] != "—"})
    digest = hashlib.sha256()
    for rel in eingaben:
        digest.update(rel.encode())
        digest.update((root / rel).read_bytes())
    kopf = ["Dienst", "Num", "Dekade", "Port", "UID/GID", "Transport", "Route",
            "Auth", "WAN", "State", "Backup", "Abhaengigkeiten"]
    lines = [
        "# Dienst-Verdrahtung (generiert, #285/#117)",
        "",
        "<!-- GENERIERT via tools/checks/dienst_verdrahtung.py --write; "
        "nicht handeditieren, Drift macht den Check rot. -->",
        "",
        f"Input-Hash: `{digest.hexdigest()}` · Eingaben: {len(eingaben)} Dateien "
        f"(Register, Manifest-Module, Arr-Factory, Provisioning, Defaults).",
        "",
        "Ableitung: Port=UID=Primaer-GID=Num*10 nur bei Transport tcp "
        "(framework.nix); UDS/none ohne Port. WAN nur 55-core plus Edge/IdP "
        "511/512; Rest mTLS/intern mit scoped Keys. State-Default "
        "/var/lib/<unitName> (stateRoot ist Host-Option; 511 real "
        "/var/lib/caddy-media, Sonderfall in 511-caddy.nix).",
        "",
        "## Sichtbare Defaults (lib/service-contract.nix)",
        "",
        "transport=tcp · stateMode=stateful · realization=module · "
        "hardeningProfile=base · authMode=unspecified · "
        "allowUnauthenticated=false · needsSharedGroup=false · "
        "persist=true · wanAllowed=Register-wan sonst false. "
        "accessGroup ohne Default im Vertrag; fehlend = none (ingress-access).",
        "",
        "## Matrix",
        "",
        "| " + " | ".join(kopf) + " |",
        "|" + "---|" * len(kopf),
    ]
    lines += ["| " + " | ".join(_zelle(r)) + " |" for r in rows]
    lines += ["", "## Provisioning-Kette (#117, Textbeweis)", "",
              "| Punkt | Stand |", "|---|---|"]
    lines += [f"| {punkt} | {stand} |" for punkt, stand in provisionierung(root)]
    lines += ["",
              "Offen (nicht in dieser Scheibe): AllowedHosts-Ableitung, "
              "Doctor Soll/Ist, Gate-Registrierung in verify.sh/Registry, "
              "Onboarding-Pilot neuer Dienst. s740 offline, kein Deploy-Beweis.",
              ""]
    return "\n".join(lines)


def check(root: Path = ROOT) -> list[str]:
    ziel = root / MATRIX_REL
    if not ziel.is_file():
        return [f"{MATRIX_REL} fehlt; regenerieren: "
                "python3 -B tools/checks/dienst_verdrahtung.py --write"]
    if ziel.read_text(encoding="utf-8") != render(root):
        return [f"{MATRIX_REL} driftet gegen Register/Manifest (Hand-Edit oder "
                "Quelle geaendert); regenerieren: "
                "python3 -B tools/checks/dienst_verdrahtung.py --write"]
    return []


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--root", type=Path, default=ROOT)
    args = ap.parse_args(argv)
    try:
        if args.write:
            (args.root / MATRIX_REL).write_text(render(args.root), encoding="utf-8")
            print(f"{MATRIX_REL} regeneriert")
            return 0
        fehler = check(args.root)
    except Fehler as e:
        print(f"FAIL: {e}")
        return 1
    print("\n".join("FAIL: " + f for f in fehler) if fehler
          else "OK: Dienst-Verdrahtung == Register/Manifest")
    return 1 if fehler else 0


if __name__ == "__main__":
    sys.exit(main())
