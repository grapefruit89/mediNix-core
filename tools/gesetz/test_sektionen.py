#!/usr/bin/env python3
"""Tests fuer den Nano-Sektionsindex (tools/gesetz/sektionen.py, Issue #229)."""
from __future__ import annotations

import json
import shutil
import sys
import tempfile
from pathlib import Path

HIER = Path(__file__).resolve().parent
ROOT = HIER.parents[1]
sys.path.insert(0, str(HIER))
import sektionen  # noqa: E402

PROFIL = ROOT / "docs" / "gesetz" / "05-profil.md"


def _modul(root: Path, rel: str, text: str) -> Path:
    ziel = root / "5-medinix-core" / rel
    ziel.parent.mkdir(parents=True, exist_ok=True)
    ziel.write_text(text, encoding="utf-8")
    return ziel


def _kopf(num: int, provides: str = '["test"]') -> str:
    return (
        "# ---\n# id: \"test\"\n# kind: module\n"
        f"# num: {num}\n# title: \"Test\"\n# status: \"active\"\n"
        "# anchors: [\"ssot-principle\"]\n# upstream: \"intern\"\n"
        f"# provides: {provides}\n# ---\n"
        "{ lib, ... }:\n\nlet\n  x = 1;\nin\n{\n"
    )


def main() -> int:
    fehler = 0
    tmp = Path(tempfile.mkdtemp(prefix="sektionen-"))
    try:
        world = tmp / "5-medinix-core"
        text = (
            _kopf(511)
            + "  # _0 foundation\n"
            + "  options.test.enable = lib.mkEnableOption \"test\";\n\n"
            + "  # _1 access\n"
            + "  services.test = {\n"
            + "    enable = true;\n"
            + "  };\n\n"
            + "  # _9 guardrails\n"
            + "  assertions = [ true ];\n"
            + "}\n"
        )
        _modul(tmp, "51-access/511-test.nix", text)
        data = sektionen.sammle(str(PROFIL), world)
        ok = (data["schema"] == "medinix-sections/1" and data["eligible"] == 1
              and data["anchored_files"] == 1 and not data["errors"]
              and len(data["sections"]) == 3)
        print(f"{'PASS' if ok else 'FAIL'}  S1  drei Sektionen, keine Fehler")
        fehler += 0 if ok else 1

        s = data["sections"]
        ok = ([x["role"] for x in s] == ["foundation", "access", "guardrails"]
              and [x["decade"] for x in s] == [0, 1, 9]
              and s[1]["anchor_line"] == 20 and s[1]["title"] == "services.test = {")
        print(f"{'PASS' if ok else 'FAIL'}  S2  Rollen, Zeilen, Kurztext")
        fehler += 0 if ok else 1

        nur_security = sektionen.filter_sections(data, role="security")
        nur_access = sektionen.filter_sections(data, role="_1")
        per_file = sektionen.filter_sections(data, file="511-test.nix")
        ok = (len(nur_security) == 0 and len(nur_access) == 1
              and len(per_file) == 3)
        print(f"{'PASS' if ok else 'FAIL'}  S3  Filter role/file/decade")
        fehler += 0 if ok else 1

        slice_text = sektionen.render_text(nur_access, root=tmp)
        ok = ("# _1 access" in slice_text and "let\n  x = 1;\nin" in slice_text
              and "options.test" not in slice_text and "assertions" not in slice_text)
        print(f"{'PASS' if ok else 'FAIL'}  S4  Rollen-Slice: Geruest + nur Sektion")
        fehler += 0 if ok else 1

        # Negativfaelle: Fast-Anker, falsche Rolle, doppelt, leer, absteigend
        _modul(tmp, "52-security/521-bad.nix", _kopf(521)
               + "  # _2 Security\n  users.groups.test = { };\n}\n")
        data_bad = sektionen.sammle(str(PROFIL), world)
        ok = any("Grammatik" in e["error"] for e in data_bad["errors"])
        print(f"{'PASS' if ok else 'FAIL'}  S5  Fast-Anker ist Fehler")
        fehler += 0 if ok else 1

        tmp2 = Path(tempfile.mkdtemp(prefix="sektionen-bad-"))
        try:
            world2 = tmp2 / "5-medinix-core"
            _modul(tmp2, "51-access/511-bad.nix", _kopf(511)
                   + "  # _1 wrong\n  services.test.enable = true;\n}\n")
            d2 = sektionen.sammle(str(PROFIL), world2)
            ok = any("Rolle" in e["error"] for e in d2["errors"])
            print(f"{'PASS' if ok else 'FAIL'}  S6  falsche Rolle ist Fehler")
            fehler += 0 if ok else 1

            _modul(tmp2, "51-access/512-bad.nix", _kopf(512)
                   + "  # _1 access\n  services.test.enable = true;\n"
                   + "  # _1 access\n  services.test2.enable = true;\n}\n")
            d3 = sektionen.sammle(str(PROFIL), world2)
            ok = any("doppelt" in e["error"] for e in d3["errors"])
            print(f"{'PASS' if ok else 'FAIL'}  S7  doppelter Anker ist Fehler")
            fehler += 0 if ok else 1

            # #240: fuehrendes `imports = [ ... ];` vor dem ersten Anker ist Geruest
            _modul(tmp2, "51-access/513-imp.nix", _kopf(513)
                   + "  imports = [ ./router.nix ];\n\n"
                   + "  # _1 access\n  services.test.enable = true;\n}\n")
            d4 = sektionen.sammle(str(PROFIL), world2)
            ok = not any("513-imp.nix" in e["path"] for e in d4["errors"])
            print(f"{'PASS' if ok else 'FAIL'}  S7b imports vor erstem Anker ist Geruest (#240)")
            fehler += 0 if ok else 1

            _modul(tmp2, "51-access/514-impbad.nix", _kopf(514)
                   + "  imports = [ ./router.nix ];\n  extra = 1;\n"
                   + "  # _1 access\n  services.test.enable = true;\n}\n")
            d5 = sektionen.sammle(str(PROFIL), world2)
            ok = any("514-impbad.nix" in e["path"] and "vor dem ersten Anker" in e["error"]
                     for e in d5["errors"])
            print(f"{'PASS' if ok else 'FAIL'}  S7c Code nach imports vor erstem Anker ist Fehler (#240)")
            fehler += 0 if ok else 1
        finally:
            shutil.rmtree(tmp2, ignore_errors=True)

        # Link-Gate: gueltiger und toter Sektionslink
        alt_root = sektionen.ROOT
        try:
            sektionen.ROOT = tmp
            docs = tmp / "docs" / "audit"
            docs.mkdir(parents=True, exist_ok=True)
            (docs / "ok.md").write_text(
                "[Test](../../5-medinix-core/51-access/511-test.nix#_1-access)\n",
                encoding="utf-8")
            ok = sektionen.check_links(data["sections"]) == []
            print(f"{'PASS' if ok else 'FAIL'}  S8  gueltiger Sektionslink")
            fehler += 0 if ok else 1

            (docs / "bad.md").write_text(
                "[Test](../../5-medinix-core/51-access/511-test.nix#_2-security)\n",
                encoding="utf-8")
            fehler_liste = sektionen.check_links(data["sections"])
            ok = any("toter Sektionslink" in e["error"] for e in fehler_liste)
            print(f"{'PASS' if ok else 'FAIL'}  S9  toter Sektionslink ist Fehler")
            fehler += 0 if ok else 1
            (docs / "bad.md").unlink()

            nix_quelle = world / "51-access" / "511-test.nix"
            original_nix = nix_quelle.read_text(encoding="utf-8")
            nix_quelle.write_text(
                original_nix + "\n# see 5-medinix-core/51-access/511-test.nix#_1-access\n",
                encoding="utf-8")
            ok = sektionen.check_links(data["sections"]) == []
            print(f"{'PASS' if ok else 'FAIL'}  S10 gueltiger Sektionslink in .nix-Kommentar")
            fehler += 0 if ok else 1

            nix_quelle.write_text(
                original_nix + "\n# see 5-medinix-core/51-access/511-test.nix#_2-security\n",
                encoding="utf-8")
            ok = any("toter Sektionslink" in e["error"]
                     for e in sektionen.check_links(data["sections"]))
            print(f"{'PASS' if ok else 'FAIL'}  S11 toter Sektionslink in .nix-Kommentar ist Fehler")
            fehler += 0 if ok else 1
            nix_quelle.write_text(original_nix, encoding="utf-8")
        finally:
            sektionen.ROOT = alt_root
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    # S12: Ratsche sections_baseline (Phase 4, #233) — Baseline leer
    # eingefroren, exakt gleich missing, kein Wachstum gegen origin/main.
    # Die alte eingefrorene Erlaubt-Liste ist entfallen: sie haette ein
    # Zurueckwachsen innerhalb der Liste durchgewunken.
    policy = json.loads((ROOT / "tools/gate-policy.json").read_text(encoding="utf-8"))
    baseline = sorted(policy.get("sections_baseline") or [])
    aktuell = sektionen.sammle(str(PROFIL))
    missing_norm = sorted(m.replace("5-medinix-core/", "") for m in aktuell["missing"])
    ratchet = sektionen.baseline_fehler(
        baseline, missing_norm, sektionen.alt_baseline_aus_git(ROOT))
    ok = baseline == [] and missing_norm == [] and not ratchet \
        and not aktuell["pflicht_errors"]
    if not ok:
        print(f"       baseline={baseline[:5]} missing={missing_norm[:5]} "
              f"ratchet={ratchet[:3]} pflicht={aktuell['pflicht_errors'][:3]}")
    print(f"{'PASS' if ok else 'FAIL'}  S12 sections_baseline leer, missing leer, Ratsche zu")
    fehler += 0 if ok else 1

    # S13-S17: Negativ-Mutationen Phase 4 (#233). Jede Mutation muss ROT
    # werden, der unveraenderte gueltige Stand GRUEN (S1/S12).
    tmp3 = Path(tempfile.mkdtemp(prefix="sektionen-mut-"))
    try:
        world3 = tmp3 / "5-medinix-core"
        gueltig = (_kopf(511) + "  # _1 access\n"
                   + "  services.test.enable = true;\n}\n")
        _modul(tmp3, "51-access/511-test.nix", gueltig)
        d = sektionen.sammle(str(PROFIL), world3)
        ok = not d["errors"] and not d["pflicht_errors"] and not d["missing"] \
            and sektionen.baseline_fehler([], []) == []
        print(f"{'PASS' if ok else 'FAIL'}  S13 gueltig (Traegeranker da) ist gruen")
        fehler += 0 if ok else 1

        # Mutation A: Anker entfernen -> missing + Traeger-Pflicht ROT.
        _modul(tmp3, "51-access/511-test.nix",
               _kopf(511) + "  services.test.enable = true;\n}\n")
        d = sektionen.sammle(str(PROFIL), world3)
        ok = (d["missing"] == ["5-medinix-core/51-access/511-test.nix"]
              and any("Traegeranker _1 fehlt" in e["error"]
                      for e in d["pflicht_errors"])
              and sektionen.baseline_fehler(
                  [], ["51-access/511-test.nix"]) != [])
        print(f"{'PASS' if ok else 'FAIL'}  S14 Anker entfernt ist rot (missing+Pflicht)")
        fehler += 0 if ok else 1

        # Mutation B: nur Fremdanker, Traegeranker fehlt -> ROT.
        _modul(tmp3, "51-access/511-test.nix",
               _kopf(511) + "  # _9 guardrails\n  assertions = [ true ];\n}\n")
        d = sektionen.sammle(str(PROFIL), world3)
        ok = any("Traegeranker _1 fehlt" in e["error"]
                 for e in d["pflicht_errors"]) and not d["missing"]
        print(f"{'PASS' if ok else 'FAIL'}  S15 fehlender Traegeranker ist rot")
        fehler += 0 if ok else 1

        # Mutation C: leere Sektion / falsche Rolle -> ROT (Vertrag #233).
        _modul(tmp3, "51-access/511-test.nix",
               _kopf(511) + "  # _1 access\n  # _9 guardrails\n"
               + "  assertions = [ true ];\n}\n")
        d = sektionen.sammle(str(PROFIL), world3)
        ok = any("leere Sektion" in e["error"] for e in d["errors"])
        print(f"{'PASS' if ok else 'FAIL'}  S16 leere Sektion ist rot")
        fehler += 0 if ok else 1

        # Mutation D: Baseline-Wachstum (Eintrag zurueck) -> ROT, auch wenn
        # missing dazu passt; Schrumpfen auf [] ist der einzige Weg.
        ok = (sektionen.baseline_fehler(
                  ["51-access/511-test.nix"], ["51-access/511-test.nix"],
                  alt_baseline=[]) != []
              and sektionen.baseline_fehler([], [], alt_baseline=[
                  "51-access/511-test.nix"]) == [])
        print(f"{'PASS' if ok else 'FAIL'}  S17 Baseline-Wachstum ist rot, Schrumpfen gruen")
        fehler += 0 if ok else 1

        # S18: Vertrag medinix-sections/1 — Feldmengen eingefroren.
        _modul(tmp3, "51-access/511-test.nix", gueltig)
        d = sektionen.sammle(str(PROFIL), world3)
        ok = (d["schema"] == "medinix-sections/1"
              and set(d["sections"][0]) == {
                  "path", "file", "decade", "role", "anchor", "anchor_line",
                  "start_line", "end_line", "body_start_line", "title"}
              and isinstance(d["sections"][0]["decade"], int))
        print(f"{'PASS' if ok else 'FAIL'}  S18 medinix-sections/1 Feldvertrag")
        fehler += 0 if ok else 1
    finally:
        shutil.rmtree(tmp3, ignore_errors=True)

    print(f"\n{'OK' if fehler == 0 else 'FEHLER'} ({fehler} Fehler)")
    return 0 if fehler == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
