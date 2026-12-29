#!/usr/bin/env python3
# tool: repo_hygiene
# role: gate
# entry: python3 -B tools/checks/repo_hygiene.py
"""Repo-Hygiene-Ratsche (#238): Dateigroessen-Trigger + Doku-Dreifaltigkeit.

Kein hartes Mindestgroessen-Gate (erzeugt Fuellkommentare, #238) und
kein Loesch-Auftrag: Der Bestand auf main@e0f8948 ist als Baseline
eingefroren, nur Verschlechterung wird rot. Wer eine Baseline-Zeile
aendert, schreibt damit die im Issue geforderte schriftliche Ausnahme
sichtbar in den Diff.

Regeln (nur 5-medinix-core/):
1. .nix > 20 KiB: nur Baseline-Dateien, jede mit Groessen-Decke =
   Ist-Stand. Neue Datei > 20 KiB oder Wachstum ueber die Decke: rot
   (Split oder Ausnahme = Baseline-Edit im selben PR). > 30 KiB ist
   damit automatisch mit abgedeckt.
2. .nix < 2 KiB ohne eigene Nummer (5xx-), ausserhalb host-examples/
   und ohne `mkOption`/`systemd.` im Text: braucht den Marker
   `repo-hygiene: small-ok <Grund>` oder einen Baseline-Eintrag.
3. Hand-Markdown neben den zwei generierten Dateien pro Dekade
   (AGENTS.md + _MAP.md): nur Baseline. Neues Hand-.md im Modulbaum:
   rot -> nach docs/ mit Backlink oder als Modulkommentar.
   Ausnahme: data/README.md (Provenienz der Data-Dateien).
4. Nicht-.nix > 100 KiB nur unter data/ (Baseline: phishing-Liste);
   neue Endungen und neue .sh im Modulbaum: rot (Baseline:
   disko-guard.sh). Legitime Register-/Policy-JSON, XML-Seeds,
   icons.svg und Host-Examples bleiben unberuehrt.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CORE = "5-medinix-core"
BIG_NIX = 20 * 1024
SMALL_NIX = 2 * 1024
BIG_DATA = 100 * 1024
ALLOWED_EXT = {"md", "json", "xml", "svg", "txt", "sh", "example"}
GENERATED_MD = {"AGENTS.md", "_MAP.md"}

# Baseline main@e0f8948 (#238) — nur senken/loeschen, nie still heben.
# Ausnahme PR4 (#236/#225/#168 Security-Fixes): 515 neu >20KiB (Lizenz/Fallback/Wildcard),
# 516 +1037B (Audit exakt), 551 +801B (Issuer/https-Assertion) — Decken = neuer Ist-Stand.
BIG_NIX_CEILING = {
    "5-medinix-core/50-foundation/500-host-baseline.nix": 68988,
    "5-medinix-core/50-foundation/505-network-recovery.nix": 50354,
    "5-medinix-core/50-foundation/509-installer.nix": 29307,
    "5-medinix-core/51-access/511-caddy.nix": 21669,
    "5-medinix-core/51-access/513-cloudflare-dns.nix": 27765,
    "5-medinix-core/51-access/515-blocky.nix": 21844,
    "5-medinix-core/51-access/516-crowdsec.nix": 37284,
    "5-medinix-core/52-security/521-creds.nix": 34751,
    "5-medinix-core/52-security/525-vpn.nix": 23337,
    "5-medinix-core/55-core/551-jellyfin.nix": 34836,
    "5-medinix-core/56-player/560-player-kiosk.nix": 22958,
    "5-medinix-core/57-maintenance/570-storage.nix": 20778,
    "5-medinix-core/58-observability/582-gatus.nix": 21172,
    "5-medinix-core/59-guardrails/592-architecture-guardrails.nix": 20689,
    "5-medinix-core/default.nix": 64902,
    "5-medinix-core/lib/service-contract.nix": 29283,
}
HAND_MD_BASELINE = {
    "5-medinix-core/50-foundation/00-gesetz.md",
    "5-medinix-core/50-foundation/05-profil.md",
    "5-medinix-core/50-foundation/BANNED_TECHNOLOGIES.md",
    "5-medinix-core/50-foundation/README.md",
    "5-medinix-core/51-access/510-ingress-SERVICE.md",
    "5-medinix-core/51-access/README.md",
    "5-medinix-core/51-access/ingress-wissensbasis.md",
    "5-medinix-core/52-security/README.md",
    "5-medinix-core/52-security/security-wissensbasis.md",
    "5-medinix-core/53-ingestion/README.md",
    "5-medinix-core/53-ingestion/acquisition-snippet.md",
    "5-medinix-core/54-processing/README.md",
    "5-medinix-core/55-core/551-jellyfin-tuning-and-spindown.md",
    "5-medinix-core/55-core/README.md",
    "5-medinix-core/56-player/README.md",
    "5-medinix-core/57-maintenance/573-maintainerr.placeholder.md",
    "5-medinix-core/57-maintenance/README.md",
    "5-medinix-core/57-maintenance/STORAGE-PANZERBAND.md",
    "5-medinix-core/58-observability/README.md",
    "5-medinix-core/59-guardrails/README.md",
    "5-medinix-core/_QUELLEN.md",
    "5-medinix-core/host-examples/README.md",
    "5-medinix-core/tools/README.md",
}
SMALL_NIX_BASELINE = {
    "5-medinix-core/56-player/562-youtube.nix",
    "5-medinix-core/56-player/564-moonfin.nix",
    "5-medinix-core/58-observability/587-disk-health.nix",
    "5-medinix-core/59-guardrails/594-agent-guard.nix",
    "5-medinix-core/host-examples/observer.nix",
    "5-medinix-core/host-examples/player.nix",
    "5-medinix-core/host-examples/server.nix",
    "5-medinix-core/lib/programm-register.nix",
    "5-medinix-core/lib/version-ratchet.nix",
    "5-medinix-core/tools/repl.nix",
}
BIG_DATA_BASELINE = {"5-medinix-core/51-access/phishing-army-extended.txt"}
SH_BASELINE = {"5-medinix-core/59-guardrails/disko-guard.sh"}


def validate(files: dict[str, int], texts: dict[str, str] | None = None) -> list[str]:
    """files: Repo-Relativpfad -> Bytegroesse. texts: Inhalt kleiner .nix."""
    texts = texts or {}
    errors: list[str] = []
    for path, size in sorted(files.items()):
        if not path.startswith(CORE + "/"):
            continue
        name = path.rsplit("/", 1)[-1]
        if path.endswith(".nix"):
            if size > BIG_NIX:
                ceiling = BIG_NIX_CEILING.get(path)
                if ceiling is None:
                    errors.append(
                        f"{path}: {size} B > 20 KiB ohne Baseline "
                        "(Split oder schriftliche Ausnahme, #238)")
                elif size > ceiling:
                    errors.append(
                        f"{path}: {size} B ueber Decke {ceiling} B "
                        "(gewachsen; Split oder Ausnahme, #238)")
            elif size < SMALL_NIX and path not in SMALL_NIX_BASELINE:
                numbered = bool(re.match(r"5\d\d-", name))
                in_examples = "/host-examples/" in path
                text = texts.get(path, "")
                justified = ("repo-hygiene: small-ok" in text
                             or "mkOption" in text or "systemd." in text)
                if not (numbered or in_examples or justified):
                    errors.append(
                        f"{path}: {size} B < 2 KiB ohne Nummer/Unit/Option "
                        "(begruenden per 'repo-hygiene: small-ok <Grund>' "
                        "oder falten, #238)")
            continue
        ext = name.rsplit(".", 1)[-1] if "." in name else ""
        if ext not in ALLOWED_EXT:
            errors.append(f"{path}: neue Nicht-.nix-Endung '.{ext}' im Modulbaum (#238)")
        if ext == "md" and name not in GENERATED_MD and "/data/" not in path:
            if path not in HAND_MD_BASELINE:
                errors.append(
                    f"{path}: neues Hand-Markdown im Modulbaum "
                    "(Doku-Dreifaltigkeit; nach docs/ oder Modulkommentar, #238)")
        if ext == "sh" and path not in SH_BASELINE:
            errors.append(f"{path}: neues .sh im Modulbaum (nach tools//packages/, #238)")
        if size > BIG_DATA and "/data/" not in path and path not in BIG_DATA_BASELINE:
            errors.append(
                f"{path}: {size} B Nicht-.nix ausserhalb data/ "
                "(Quelle/Datum/Hash/Refresh + data/, #238)")
    return errors


def collect(root: Path) -> tuple[dict[str, int], dict[str, str]]:
    files: dict[str, int] = {}
    texts: dict[str, str] = {}
    for p in sorted((root / CORE).rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(root).as_posix()
        files[rel] = p.stat().st_size
        if rel.endswith(".nix") and files[rel] < SMALL_NIX:
            texts[rel] = p.read_text(encoding="utf-8", errors="replace")
    return files, texts


def main() -> int:
    files, texts = collect(ROOT)
    errors = validate(files, texts)
    # Selbst-Mutation: kuenstliche Verschlechterung muss rot werden.
    mutated = dict(files)
    mutated[f"{CORE}/55-core/neu-hand.md"] = 100
    mutated[f"{CORE}/55-core/559-riesig.nix"] = BIG_NIX + 1
    if len(validate(mutated, texts)) <= len(errors):
        errors.append("Mutation (neues Hand-.md + .nix > 20 KiB) blieb gruen.")
    if errors:
        for e in errors:
            print(f"FAIL: {e}")
        return 1
    nix = sum(1 for p in files if p.endswith(".nix"))
    print(f"OK: repo_hygiene (#238): {len(files)} Dateien im Modulbaum "
          f"({nix} .nix, {len(files) - nix} Nicht-.nix), Baseline eingehalten.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
