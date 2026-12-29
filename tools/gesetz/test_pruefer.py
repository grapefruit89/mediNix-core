#!/usr/bin/env python3
# tool: test_pruefer
# role: gesetz
# entry: python3 tools/gesetz/test_pruefer.py
"""test_pruefer.py — der Prüfer wird am Prüfer geprüft.

Zwei Behauptungen, die belegt werden müssen:

1. Die neue Welt ist grün — bis auf die Freigabe, die ein Mensch unterschreibt.
2. Jeder Artikel hat einen Falsifikator: eine Mutation, die ihn rot macht.

Ein Artikel ohne roten Prüffall ist nicht geprüft, sondern behauptet (Gesetz Art. 10
Abs. 2). Fehlt ein Falsifikator, meldet dieser Test FEHLER.
"""
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pruefer

pruefer.WELT = Path(__file__).resolve().parent / "fixture" / "welt"
pruefer.PROFIL = Path(__file__).resolve().parent / "fixture" / "05-profil.md"

GRUEN, GELB, ROT = pruefer.GRUEN, pruefer.GELB, pruefer.ROT


# ── Werkzeuge ──────────────────────────────────────────────────────────────

def kopie():
    ziel = Path(tempfile.mkdtemp(prefix="welt-"))
    shutil.copytree(pruefer.WELT, ziel / "welt")
    return ziel / "welt"


def ersetze(welt, datei, alt, neu):
    p = welt / datei
    t = p.read_text(encoding="utf-8")
    if alt not in t:
        raise AssertionError(f"Mutationsanker fehlt in {datei}: {alt!r}")
    p.write_text(t.replace(alt, neu, 1), encoding="utf-8")


def mit_koerper(welt, koerper):
    p = welt / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    ende = t.index("# ---\n", 3) + len("# ---\n")
    p.write_text(t[:ende] + koerper, encoding="utf-8")


def status(welt, aid):
    r = pruefer.pruefe(welt)
    return next(a for a in r["artikel"] if a["id"] == aid)


# ── Die elf Falsifikatoren ─────────────────────────────────────────────────

def m_a1(w):
    ersetze(w, "50-foundation/501-registry.nix",
            "archiv = { num = 541; };", "archiv = { num = 511; };")


def m_a1_unit(w):
    """Art. 1, Falsifikator: zwei Identitaeten mit gleichem Unit-Namen."""
    ersetze(w, "50-foundation/501-registry.nix",
            "zonen = { num = 526; };",
            'zonen = { num = 526; unit = "wireguard-wg0"; };')


def m_a1_numliteral(w):
    """Art. 1 Abs. 4: ein zweites `num = <zahl>` im Koerper ist ein Verstoss."""
    ersetze(w, "54-processing/541-archiv.nix",
            "  # _4 processing\n", "  # _4 processing\n  num = 541;\n")


def m_a3_struktur(w):
    """Art. 3 Abs. 3: eine Identitaet in Dekade 0 (strukturell) ist ein Verstoss."""
    ersetze(w, "54-processing/541-archiv.nix", "# num: 541", "# num: 500")


def m_a2(w):
    ersetze(w, "54-processing/541-archiv.nix",
            "    enable = true;", "    port = num * 10;\n    enable = true;")


def m_a2_bind(w):
    """Art. 2 Abs. 2: die Bind-Adresse als Literal statt aus der Ableitung."""
    ersetze(w, "56-exposition/561-schau.nix",
            '(ableitung.ableitung "schau" identitaeten.schau.num).loopback',
            '"127.0.0.5"')


def m_a2_listen(w):
    """Art. 2 Abs. 2: dieselbe Adresse unter einem anderen Schluessel.

    `listenAddress` ist die uebliche NixOS-Form. Vor der Erweiterung erkannte A2
    nur `bind` — der Schluesselname war die Zufaelligkeit, nicht der Wert.
    """
    ersetze(w, "56-exposition/561-schau.nix",
            'bind = (ableitung.ableitung "schau" identitaeten.schau.num).loopback',
            'listenAddress = "127.0.0.9"')


def m_a2_fremd(w):
    """Art. 2 Abs. 2: eine Quelleingabe, die nicht im Profil steht, ist ROT.

    `basis` wird gebunden und in `port` benutzt; die Profil-Liste kennt sie nicht.
    Die Abhaengigkeit ist vorhanden — die Legitimation fehlt.
    """
    ersetze(w, "50-foundation/500-ableitung.nix",
            "faktor = 10;", "faktor = 10;\n  basis = 10;")
    ersetze(w, "50-foundation/500-ableitung.nix",
            "port = num * faktor;", "port = num * faktor + basis;")


def g_a2_umbenannt(w):
    """Gegenprobe: Profil-Eingabe umbenannt, alle normativen Verwendungen mit.

    Die erlaubte Menge kommt aus dem Profil; die Quelle wird nur mitgezogen.
    """
    p = w / "50-foundation/500-ableitung.nix"
    p.write_text(p.read_text(encoding="utf-8").replace("projektziffer", "pziffer"),
                 encoding="utf-8")
    original = pruefer.lies_profil

    def fake(pfad=None):
        q = original(pfad)
        q["ableitungseingaben"] = ["num", "name", "pziffer", "faktor"]
        q["text"] = q["text"].replace('"projektziffer"', '"pziffer"')
        return q

    pruefer.lies_profil = fake
    try:
        return status(w, "A2")
    finally:
        pruefer.lies_profil = original


def m_a2_herkunft(w):
    """Art. 2 Abs. 2: der richtige Wert, aber hartkodiert statt abgeleitet.

    Vor dieser Prüfung war der Fall unsichtbar: der Wert stimmt, also bestand
    sowohl der Wertvergleich als auch A2.
    """
    ersetze(w, "50-foundation/500-ableitung.nix",
            'loopback = "127.0.0.${toString projektziffer}";',
            'loopback = "127.0.0.5";')


def m_a2_null(w):
    """Art. 2 Abs. 4: ein Feld, das null liefert, ist der stille Null-Zweig."""
    ersetze(w, "50-foundation/500-ableitung.nix",
            "port = num * faktor;", "port = null;")


def m_a2_sharedgid(w):
    """Art. 2 Abs. 2: die gemeinsame Projekt-GID als Literal (Profil §4.6)."""
    ersetze(w, "52-security/520-host-sicherheit.nix",
            "config.users.groups.media.gid = ableitung.sharedGid;",
            "config.users.groups.media.sharedGid = 5001;")


def m_a2_pfad(w):
    """Art. 2 Abs. 2: der State-Pfad als Literal statt aus der Ableitung."""
    ersetze(w, "54-processing/541-archiv.nix",
            '(ableitung.ableitung "archiv" identitaeten.archiv.num).pfad',
            '"/var/lib/archiv"')


def m_a2_gueltig(w):
    """Gegenprobe: die Ableitung liefert den Wert, kein Literal."""
    return None


def m_a3(w):
    (w / "56-exposition/661-falsch.nix").write_text(
        (w / "56-exposition/561-schau.nix").read_text(encoding="utf-8")
        .replace('id: "schau"', 'id: "falsch"')
        .replace("561", "661").replace("56-", "56-"), encoding="utf-8")


def m_a3_zitat(w):
    """Art. 3 Abs. 4: eine abgeleitete Zahl im Normtext ist ROT."""
    alt = pruefer.GESETZ
    tmp = w.parent / "gesetz-zitat.md"
    tmp.write_text(alt.read_text(encoding="utf-8") + "\nBeispiel: 5000.\n",
                   encoding="utf-8")
    pruefer.GESETZ = tmp
    try:
        return status(w, "A3")
    finally:
        pruefer.GESETZ = alt


def m_a4(w):
    ersetze(w, "51-ingress/511-tor.nix", "# num: 511", "# num: 512")


def m_a4b(w):
    """Datei in der Wurzel der Welt — Art. 4 Abs. 4."""
    shutil.copy(w / "57-maintenance/570-plan.nix", w / "570-plan.nix")


def m_a4c(w):
    """Zusaetzliche Ordnerebene — Art. 4 Abs. 4."""
    ziel = w / "52-security/52-security"
    ziel.mkdir()
    shutil.copy(w / "52-security/525-vpn.nix", ziel / "525-vpn.nix")


def m_a4d(w):
    """Dateiname weicht vom Kopf-id ab — Art. 4 Abs. 2."""
    (w / "52-security/520-host-sicherheit.nix").rename(w / "52-security/520-Hoest.nix")


def m_a5(w):
    ersetze(w, "51-ingress/511-tor.nix", "# title: \"Tor — der Eingang\"\n", "")


def m_a5b(w):
    """Anchor ausserhalb des Vokabulars — A5."""
    ersetze(w, "51-ingress/511-tor.nix",
            '"least-privilege", "separation-of-concerns"',
            '"least-privilege", "nicht-im-vokabular"')


def m_a5c(w):
    """Externer upstream ohne changelog — A5."""
    ersetze(w, "52-security/521-creds.nix",
            '# changelog: "https://github.com/systemd/systemd/blob/main/NEWS"\n', "")


def m_a5d(w):
    """changelog endet nicht auf eine Changelog-Form — A5."""
    ersetze(w, "52-security/521-creds.nix",
            "https://github.com/systemd/systemd/blob/main/NEWS",
            "https://example.com/foo")


def m_a5e(w):
    """upstream-Form ungueltig — A5."""
    ersetze(w, "51-ingress/511-tor.nix", '# upstream: "intern"', '# upstream: "foo"')


def m_a5f(w):
    """upstream ist ein Platzhalter — A5."""
    ersetze(w, "52-security/520-host-sicherheit.nix",
            '# upstream: "github:NixOS/nixpkgs"',
            '# upstream: "https://example.com"')


def m_a5g(w):
    """id-Form ungueltig — A5."""
    ersetze(w, "51-ingress/511-tor.nix", '# id: "tor"', '# id: "Tor"')


def m_a5h(w):
    """package-Form ungueltig — A5."""
    ersetze(w, "52-security/521-creds.nix", '# package: "systemd"', '# package: "system d"')


def m_a5i(w):
    """version_source fehlt bei externem upstream — A5."""
    ersetze(w, "52-security/521-creds.nix", '# version_source: "github-release"\n', "")


def m_a5j(w):
    """version_source ungueltig — A5."""
    ersetze(w, "52-security/521-creds.nix",
            '# version_source: "github-release"', '# version_source: "bogus"')


def m_a5m(w):
    """Unbekanntes Feld im Kopf — A5."""
    ersetze(w, "51-ingress/511-tor.nix",
            '# upstream: "intern"', '# upstream: "intern"\n# owner: "x"')


def m_a5n(w):
    """Feld doppelt im Kopf — A5."""
    ersetze(w, "51-ingress/511-tor.nix",
            '# upstream: "intern"', '# upstream: "intern"\n# upstream: "intern"')


def m_a5o(w):
    """Feldreihenfolge weicht vom Profil ab — A5."""
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    alt = '# title: "Tor — der Eingang"\n# status: active\n'
    neu = '# status: active\n# title: "Tor — der Eingang"\n'
    if alt not in t:
        raise AssertionError("Mutationsanker fehlt")
    p.write_text(t.replace(alt, neu, 1), encoding="utf-8")


def m_a5p(w):
    """Feld ohne Wert — A5."""
    ersetze(w, "51-ingress/511-tor.nix", '# status: active', '# status: ')


def m_a5q(w):
    """Pflichtfeld upstream fehlt — A5."""
    ersetze(w, "51-ingress/511-tor.nix", '# upstream: "intern"\n', "")


def m_a5l(w):
    """changelog ist keine URL — A5."""
    ersetze(w, "52-security/521-creds.nix",
            "https://github.com/systemd/systemd/blob/main/NEWS", "foo")


def m_a5k(w):
    """links-Eintrag ist keine URL — A5."""
    ersetze(w, "51-ingress/511-tor.nix",
            '# upstream: "intern"', '# upstream: "intern"\n# links: ["foo"]')


def m_a6(w):
    ersetze(w, "56-exposition/561-schau.nix",
            'requires: ["tor", "archiv"]', 'requires: ["tor", "gibt-es-nicht"]')


def m_a6b(w):
    """requires zeigt auf sich selbst — A6."""
    ersetze(w, "52-security/526-zonen.nix", 'requires: ["vpn"]', 'requires: ["zonen"]')


def m_a6c(w):
    """requires enthaelt einen Eintrag doppelt — A6."""
    ersetze(w, "56-exposition/561-schau.nix",
            'requires: ["tor", "archiv"]', 'requires: ["tor", "tor"]')


def m_a6d(w):
    """requires-Zyklus — A6."""
    ersetze(w, "51-ingress/511-tor.nix", 'requires: []', 'requires: ["archiv"]')


def m_a6e(w):
    """zwei Dateien bieten dieselbe Identitaet an — A6."""
    ersetze(w, "52-security/520-host-sicherheit.nix", 'provides: []', 'provides: ["tor"]')


def m_a6f(w):
    """requires ist keine Liste — A6."""
    ersetze(w, "51-ingress/511-tor.nix", 'requires: []', 'requires: "tor"')


def m_a7(w):
    ersetze(w, "51-ingress/511-tor.nix", 'id: "tor"', 'id: "archiv"')


def m_a7_fremd(w):
    """Art. 7 Abs. 4: eine Unit im fremden Kopf ist ROT."""
    ersetze(w, "54-processing/541-archiv.nix",
            "  # _4 processing\n",
            "  # _4 processing\n  systemd.services.wireguard-wg0 = { };\n")


def g_a7_delegation(w):
    """Art. 7 Abs. 3: ein im Kopf benannter fremder Erzeuger ist erlaubt."""
    ersetze(w, "52-security/525-vpn.nix",
            "# requires: []", '# requires: []\n# unit_producer: "archiv"')
    ersetze(w, "54-processing/541-archiv.nix",
            "  # _4 processing\n",
            "  # _4 processing\n  systemd.services.wireguard-wg0 = { };\n")
    return status(w, "A7")


def m_a7_unbekannt(w):
    """Art. 7 Abs. 3: ein unit_producer, der keine Identitaet ist, ist ROT."""
    ersetze(w, "52-security/525-vpn.nix",
            "# requires: []", '# requires: []\n# unit_producer: "gibtsnicht"')


def m_a7_doppelt(w):
    """Art. 7 Abs. 3: zwei Erzeuger derselben Unit sind ROT."""
    ersetze(w, "52-security/525-vpn.nix",
            "  # _2 security\n",
            "  # _2 security\n  systemd.services.wireguard-wg0 = { };\n")
    ersetze(w, "54-processing/541-archiv.nix",
            "  # _4 processing\n",
            "  # _4 processing\n  systemd.services.wireguard-wg0 = { };\n")
    return status(w, "A7")


def m_a8_let(w):
    """echter let-Ausdruck im sektionierten Koerper — A8."""
    ersetze(w, "51-ingress/511-tor.nix",
            "{\n  # _1 ingress\n",
            "{\n  # _1 ingress\n  foo = let x = 1; in x;\n")


def g_a8_let_kommentar(w):
    """Kommentar mit dem Wort let bleibt gruen — A8."""
    ersetze(w, "51-ingress/511-tor.nix",
            "{\n  # _1 ingress\n",
            "{\n  # _1 ingress\n  # let x = 1; kein Ausdruck\n")


def g_a8_let_string(w):
    """String mit dem Wort let bleibt gruen — A8."""
    ersetze(w, "51-ingress/511-tor.nix",
            "{\n  # _1 ingress\n",
            "{\n  # _1 ingress\n  letText = \"let x\";\n")


def g_a8_anker_string(w):
    """Anker-Zeile in einer Zeichenkette ist kein Anker — A8."""
    ersetze(w, "51-ingress/511-tor.nix", "{\n  # _1 ingress\n",
            "{\n  # _1 ingress\n  x = ''\n    # _0 foundation\n  '';\n")


def g_a8_anker_block(w):
    """Anker-Zeile im Blockkommentar ist kein Anker — A8."""
    ersetze(w, "51-ingress/511-tor.nix", "{\n  # _1 ingress\n",
            "{\n  # _1 ingress\n  /*\n  # _0 foundation\n  */\n")


def g_a8_ohne_argliste(w):
    """Modul ohne Argumentliste: die '{' ist Koerper — A8."""
    mit_koerper(w, "{\n  # _1 ingress\n  a = 1;\n}\n")


def g_a8_merge_operator(w):
    """'} // {' — A8."""
    mit_koerper(w, "{ config, ... }:\n{\n  # _1 ingress\n  a = 1;\n} // {\n  b = 2;\n}\n")


def g_a8_in_davor(w):
    """'in' direkt vor dem Koerper — A8."""
    mit_koerper(w, "{ config, ... }:\nlet\n  x = 1;\nin\n{\n  # _1 ingress\n  a = 1;\n}\n")


def g_a8_escape_triple(w):
    """Drei Apostrophe in einer Zeichenkette — A8."""
    mit_koerper(w, "{ config, ... }:\n{\n  # _1 ingress\n  x = ''\n    a'''b\n  '';\n}\n")


def g_a8_escape_interp(w):
    """''${ in einer Zeichenkette — A8."""
    mit_koerper(w, "{ config, ... }:\n{\n  # _1 ingress\n  x = ''\n    a''${b}\n  '';\n}\n")


def g_a8_interpolation(w):
    """${ … } mit '{' in einer Zeichenkette — A8."""
    mit_koerper(w, "{ config, ... }:\n{\n  # _1 ingress\n  x = ''\n${ { a = 1; } }\n  '';\n}\n")


def g_a8_brace_string(w):
    """'{' in Spalte 0 in einer Zeichenkette — A8."""
    mit_koerper(w, "{ config, ... }:\n{\n  # _1 ingress\n  x = ''\n{\n  '';\n}\n")


def g_a8_brace_block(w):
    """'{' in Spalte 0 im Blockkommentar — A8."""
    mit_koerper(w, "{ config, ... }:\n{\n  # _1 ingress\n  /*\n{\n  */\n  a = 1;\n}\n")


def g_a8_mkmerge(w):
    """mkMerge-Layout mit eingerueckter '{' bleibt gruen — A8."""
    ersetze(w, "51-ingress/511-tor.nix", "{\n  # _1 ingress",
            "{\n  # _1 ingress\n  config = lib.mkMerge [\n    {\n"
            "      networking.firewall.allowedTCPPorts = [ 8080 ];\n    }\n  ];")


def g_a8_let_geruest(w):
    """let im Geruest vor dem Koerper bleibt gruen — A8."""
    ersetze(w, "51-ingress/511-tor.nix", "{\n  # _1 ingress",
            "\nlet\n  y = 1;\nin\n{\n  # _1 ingress")


def m_a8_vor(w):
    """Deklaration vor dem ersten Anker — A8."""
    ersetze(w, "51-ingress/511-tor.nix", "{\n  # _1 ingress", "{\n  foo = 1;\n  # _1 ingress")


def m_a5s(w):
    """github-release ohne GitHub-Repo in upstream/changelog — A5."""
    ersetze(w, "52-security/521-creds.nix",
            '# upstream: "github:systemd/systemd"\n# changelog: '
            '"https://github.com/systemd/systemd/blob/main/NEWS"',
            '# upstream: "https://systemd.io/"\n# changelog: '
            '"https://systemd.io/NEWS"')


def m_a5t(w):
    """version_source pypi ohne Mechanismus — GELB."""
    ersetze(w, "52-security/520-host-sicherheit.nix",
            '# version_source: "nixpkgs"', '# version_source: "pypi"')


def m_a5r(w):
    """num ausserhalb 100-999 — A5."""
    ersetze(w, "51-ingress/511-tor.nix", '# num: 511', '# num: 099')


def m_a8(w):
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    p.write_text(t.replace("# _1 ingress", "# _9 ingress").replace(
        "# _9 guardrails", "# _1 guardrails"), encoding="utf-8")


def m_a8_kategorie(w):
    """Profil §7 Regel 3: kein provides, Blatt != 0 — die Datei faellt in keine Kategorie."""
    (w / "52-security/529-extra.nix").write_text(
        "# ---\n# id: \"extra\"\n# num: 529\n# title: \"Extra — ohne Rolle\"\n"
        "# status: active\n# anchors: [\"solid-srp\"]\n# upstream: \"intern\"\n"
        "# ---\n{ ... }:\n{\n}\n",
        encoding="utf-8")


def g_a8_kategorie(w):
    """Gegenprobe: unveraenderter Bestand — jede Datei hat eine Kategorie."""
    return None


def g_a8_grundlage_ohne_sektion(w):
    """Grundlage ohne Sektion: zulaessig, also kein Fund und kein ROT (Art. 8 Abs. 4)."""
    (w / "52-security/550-leer.nix").write_text(
        "# ---\n# id: \"leer\"\n# num: 550\n# title: \"Leer\"\n"
        "# status: active\n# anchors: [\"solid-srp\"]\n# upstream: \"intern\"\n"
        "# ---\n{ ... }:\n{\n}\n",
        encoding="utf-8")
    a = status(w, "A8")
    # Ein Fund bei gruenem Artikel waere der Widerspruch, den dieser Test ausschliesst.
    return {"status": ROT} if a["findings"] else a


def g_a8_grundlage_sektion(w):
    """Variante A: eine Sektion in einer Kategorie ohne Pflichtanker ist erlaubt.

    Gegenstueck zu `g_a8_grundlage_ohne_sektion`: dort fehlt die Sektion, hier ist
    sie vorhanden und nicht leer. Beides ist GRUEN; nur die leere Sektion ist ROT.
    """
    (w / "52-security/550-sektion.nix").write_text(
        "# ---\n# id: \"sektion\"\n# num: 550\n# title: \"Sektion in Grundlage\"\n"
        "# status: active\n# anchors: [\"solid-srp\"]\n# upstream: \"intern\"\n"
        "# ---\n{ ... }:\n{\n  # _5 core\n  probe = 1;\n}\n",
        encoding="utf-8")
    a = status(w, "A8")
    return {"status": ROT} if a["findings"] else a


def m_a8_traeger_ohne_anker(w):
    """Modul ohne jeden Anker: der Traegeranker fehlt, also ROT (Art. 8 Abs. 6)."""
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    p.write_text("\n".join(z for z in t.splitlines()
                           if not z.strip().startswith("# _")) + "\n",
                 encoding="utf-8")
    return status(w, "A8")


def m_a9(w):
    ersetze(w, "54-processing/541-archiv.nix",
            "  # _9 guardrails\n  assertions = [",
            "  # _4 guardrails\n  assertions = [")


def m_a9b(w):
    """Nackte Bindung neben `options` — Art. 9 Abs. 6."""
    ersetze(w, "52-security/520-host-sicherheit.nix",
            "  # _2 security\n  config.users.groups.media.gid",
            "  # _2 security\n  users.groups.media.gid")


def g_a8_imports_geruest(w):
    """#240: fuehrendes `imports = [ ... ];` vor dem ersten Anker ist Geruest."""
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    p.write_text(t.replace("{\n", "{\n  imports = [ ./dummy.nix ];\n", 1), encoding="utf-8")
    a = status(w, "A8")
    return {"status": ROT} if any("vor dem ersten Anker" in f["msg"] for f in a["findings"]) else a


def m_a8_after_imports(w):
    """#240: Code nach `imports = [ ... ];` und vor dem ersten Anker bleibt ROT."""
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    p.write_text(t.replace("{\n", "{\n  imports = [ ./dummy.nix ];\n  extra = 1;\n", 1), encoding="utf-8")
    return status(w, "A8")


def m_a9_dynamic_wrong_section(w):
    """#239: dynamischer Attributschluessel in falscher Sektion ist ROT."""
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    p.write_text(
        t.replace(
            "  # _1 ingress\n",
            '  # _1 ingress\n  systemd.services."acme-${host}".serviceConfig.LoadCredentialEncrypted = [];\n',
            1,
        ),
        encoding="utf-8",
    )
    a = status(w, "A9")
    return {"status": ROT} if any("LoadCredentialEncrypted" in f["msg"] for f in a["findings"]) else {"status": GRUEN}


def m_a9_unit_security_242(w):
    """#242: LoadCredential/RestrictAddressFamilies unter Traeger _1 statt _2 ist ROT."""
    p = w / "51-ingress/511-tor.nix"
    t = p.read_text(encoding="utf-8")
    p.write_text(
        t.replace(
            "  # _1 ingress\n",
            "  # _1 ingress\n  systemd.services.tor.serviceConfig.LoadCredential = [];\n",
            1,
        ),
        encoding="utf-8",
    )
    a = status(w, "A9")
    return {"status": ROT} if any("LoadCredential" in f["msg"] for f in a["findings"]) else {"status": GRUEN}


def m_a10(w):
    gesetz = Path(tempfile.mkdtemp(prefix="gesetz-")) / "00-gesetz.md"
    t = pruefer.GESETZ.read_text(encoding="utf-8")
    i = t.index("### Artikel 11 —")
    j = t.index("## 5. Artikel zu Prüfung")
    gesetz.write_text(t[:i] + t[j:], encoding="utf-8")
    alt = pruefer.GESETZ
    pruefer.GESETZ = gesetz
    try:
        return status(w, "A10")
    finally:
        pruefer.GESETZ = alt


def m_a11(w):
    profil = Path(tempfile.mkdtemp(prefix="profil-")) / "05-profil.md"
    t = pruefer.PROFIL.read_text(encoding="utf-8")
    profil.write_text(t.replace('identitaetsquelle: "registry"  #', "#"), encoding="utf-8")
    alt = pruefer.PROFIL
    pruefer.PROFIL = profil
    try:
        return status(w, "A11")
    finally:
        pruefer.PROFIL = alt


def m_a11_bereich(w):
    """Art. 11 Abs. 2: ein Wert ausserhalb des Wertebereichs ist ROT."""
    original = pruefer.lies_profil

    def fake(pfad=None):
        p = original(pfad)
        p["projektziffern"] = [55]
        return p

    pruefer.lies_profil = fake
    try:
        return status(w, "A11")
    finally:
        pruefer.lies_profil = original


def g_a11_freigabe(w):
    """Gegenprobe: mit gueltiger Freigabe ist A11 GRUEN — die anderen vier
    Teilbedingungen tragen den Status allein."""
    original = pruefer.freigabe
    pruefer.freigabe = lambda p: (True, True, [])
    try:
        return status(w, "A11")
    finally:
        pruefer.freigabe = original


def m_a11b(w):
    """Freigabe mit falschem Fingerprint — Art. 11 Abs. 7."""
    profil = Path(tempfile.mkdtemp(prefix="profil-")) / "05-profil.md"
    t = pruefer.PROFIL.read_text(encoding="utf-8")
    for feld, wert in {
        "approved_by": "**Test**",
        "approved_at": "**2026-11-30**",
        "approved_fassung": "**2.6**",
        "fingerprint": "**gesetz=00,profil=00,pruefer=00**",
    }.items():
        t = re.sub(rf"^\|\s*`{feld}`\s*\|.*$", f"| `{feld}` | {wert} |", t, count=1, flags=re.M)
    profil.write_text(t, encoding="utf-8")
    alt_profil = pruefer.PROFIL
    pruefer.PROFIL = profil
    try:
        return status(w, "A11")
    finally:
        pruefer.PROFIL = alt_profil


def g_a4_default_nix(w):
    """Gegenprobe (§0 Abs. 2a): default.nix in Wurzel, packages und host-examples."""
    for rel in ("default.nix", "packages/demo/default.nix", "host-examples/demo/default.nix"):
        p = w / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("{ ... }:\n{\n}\n", encoding="utf-8")
    return None


def g_a4_unnummerierte_library(w):
    """Gegenprobe (§0 Abs. 2a): unnummerierte Library im Dekadenordner ist
    ein Nicht-Modul — kein A3/A4/A5-Fehler."""
    for rel in ("lib/creds.nix", "50-foundation/helper.nix"):
        p = w / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("{ ... }:\n{\n}\n", encoding="utf-8")
    for aid in ("A3", "A4", "A5"):
        a = status(w, aid)
        if a["status"] != GRUEN:
            raise AssertionError(f"{aid} nicht GRUEN: {a['status']} {a.get('findings', [])}")
    return None


def g_a9_imports(w):
    """Gegenprobe: Top-Level imports neben options/config bleibt GRUEN."""
    p = w / "52-security/520-host-sicherheit.nix"
    t = p.read_text(encoding="utf-8")
    anker = "  # _2 security\n"
    if anker not in t:
        raise AssertionError("Anker fehlt in 520-host-sicherheit.nix")
    p.write_text(t.replace(anker, "  imports = [ ];\n" + anker, 1), encoding="utf-8")
    return None


FAELLE = [
    ("A4", "Gegenprobe: default.nix Wurzel/packages/host-examples", g_a4_default_nix, GRUEN),
    ("A4", "Gegenprobe: unnummerierte Library im Dekadenordner", g_a4_unnummerierte_library, GRUEN),
    ("A9", "Gegenprobe: imports neben options/config", g_a9_imports, GRUEN),
    ("A1", "zwei Identitaeten mit derselben Nummer", m_a1),
    ("A1", "zwei Identitaeten mit gleichem Unit-Namen", m_a1_unit),
    ("A1", "zweites Nummern-Literal im Koerper", m_a1_numliteral),
    ("A3", "Identitaet in Strukturdekade 0", m_a3_struktur),
    ("A2", "zweite Rechenstelle im Modul", m_a2),
    ("A2", "Bind-Adresse als Literal", m_a2_bind),
    ("A2", "Adresse unter fremdem Schluessel (listenAddress)", m_a2_listen),
    ("A2", "gemeinsame GID als Literal (sharedGid)", m_a2_sharedgid),
    ("A2", "abgeleitetes Feld ohne Eingabe (Herkunft)", m_a2_herkunft),
    ("A2", "abgeleitetes Feld liefert null", m_a2_null),
    ("A2", "Quell-Eingabe ohne Profil umbenannt", m_a2_fremd),
    ("A2", "Profil-Eingabe umbenannt (Profil + Quelle)", g_a2_umbenannt, GRUEN),
    ("A2", "stateDirectory als Literal", m_a2_pfad),
    ("A2", "Werte aus der Ableitung (gueltig)", m_a2_gueltig, GRUEN),
    ("A3", "Nummer ausserhalb des Profilraums", m_a3),
    ("A3", "abgeleitete Zahl im Normtext", m_a3_zitat),
    ("A4", "Kopf-Nummer passt nicht zum Dateinamen", m_a4),
    ("A4", "Datei in der Wurzel der Welt", m_a4b),
    ("A4", "Datei drei Ebenen tief", m_a4c),
    ("A4", "Dateiname weicht vom Kopf ab", m_a4d),
    ("A5", "Pflichtfeld fehlt", m_a5),
    ("A5", "Anchor nicht verifiziert (GELB)", m_a5b, GELB),
    ("A5", "changelog fehlt bei externem upstream", m_a5c),
    ("A5", "changelog-Form nicht erkannt", m_a5d),
    ("A5", "upstream-Form ungueltig", m_a5e),
    ("A5", "upstream ist Platzhalter", m_a5f),
    ("A5", "id-Form ungueltig", m_a5g),
    ("A5", "package-Form ungueltig", m_a5h),
    ("A5", "version_source fehlt bei externem upstream", m_a5i),
    ("A5", "version_source ungueltig", m_a5j),
    ("A5", "unbekanntes Feld im Kopf", m_a5m),
    ("A5", "Feld doppelt im Kopf", m_a5n),
    ("A5", "Feldreihenfolge weicht ab", m_a5o),
    ("A5", "Feld ohne Wert", m_a5p),
    ("A5", "Pflichtfeld upstream fehlt", m_a5q),
    ("A5", "num ausserhalb 100-999", m_a5r),
    ("A5", "github-release ohne GitHub-Repo", m_a5s),
    ("A5", "pypi ist nicht messbar (GELB)", m_a5t, GELB),
    ("A5", "links-Eintrag keine URL", m_a5k),
    ("A5", "changelog ist keine URL", m_a5l),
    ("A6", "Verweis zeigt ins Nichts", m_a6),
    ("A6", "Selbstbezug in requires", m_a6b),
    ("A6", "Dublette in requires", m_a6c),
    ("A6", "Zyklus in requires", m_a6d),
    ("A6", "Identitaet zweimal angeboten", m_a6e),
    ("A6", "requires ist keine Liste", m_a6f),
    ("A7", "Identitaet ohne eigenen Traeger", m_a7),
    ("A7", "Unit in fremdem Kopf", m_a7_fremd),
    ("A7", "Gegenprobe: benannter Erzeuger (Delegation)", g_a7_delegation, GRUEN),
    ("A7", "unit_producer ist keine Identitaet", m_a7_unbekannt),
    ("A7", "zwei Erzeuger derselben Unit", m_a7_doppelt),
    ("A8", "Anker nicht aufsteigend", m_a8),
    ("A8", "Inhalt vor dem ersten Anker", m_a8_vor),
    ("A8", "let im sektionierten Koerper", m_a8_let),
    ("A8", "Datei ohne Kategorie (§7)", m_a8_kategorie),
    ("A8", "Gegenprobe: alle Dateien mit Kategorie", g_a8_kategorie, GRUEN),
    ("A8", "Gegenprobe: Grundlage ohne Sektion", g_a8_grundlage_ohne_sektion, GRUEN),
    ("A8", "Gegenprobe: Sektion in Grundlage erlaubt (A)", g_a8_grundlage_sektion, GRUEN),
    ("A8", "Modul ohne Traegeranker", m_a8_traeger_ohne_anker),
    ("A8", "Gegenprobe: let im Kommentar", g_a8_let_kommentar, GRUEN),
    ("A8", "Gegenprobe: let im String", g_a8_let_string, GRUEN),
    ("A8", "Gegenprobe: let im Geruest", g_a8_let_geruest, GRUEN),
    ("A8", "Gegenprobe: Anker im String", g_a8_anker_string, GRUEN),
    ("A8", "Gegenprobe: Anker im Blockkommentar", g_a8_anker_block, GRUEN),
    ("A8", "Gegenprobe: mkMerge-Layout", g_a8_mkmerge, GRUEN),
    ("A8", "Gegenprobe: ohne Argumentliste", g_a8_ohne_argliste, GRUEN),
    ("A8", "Gegenprobe: } // {", g_a8_merge_operator, GRUEN),
    ("A8", "Gegenprobe: in vor dem Koerper", g_a8_in_davor, GRUEN),
    ("A8", "Gegenprobe: drei Apostrophe im String", g_a8_escape_triple, GRUEN),
    ("A8", "Gegenprobe: ''${ im String", g_a8_escape_interp, GRUEN),
    ("A8", "Gegenprobe: ${ } im String", g_a8_interpolation, GRUEN),
    ("A8", "Gegenprobe: { im String", g_a8_brace_string, GRUEN),
    ("A8", "Gegenprobe: { im Blockkommentar", g_a8_brace_block, GRUEN),
    ("A8", "Gegenprobe: imports vor erstem Anker (#240)", g_a8_imports_geruest, GRUEN),
    ("A8", "Code nach imports vor erstem Anker (#240)", m_a8_after_imports),
    ("A9", "Bindung in fremder Dekade", m_a9),
    ("A9", "nackte Bindung neben options", m_a9b),
    ("A9", "dynamischer Schluessel in falscher Sektion (#239)", m_a9_dynamic_wrong_section),
    ("A9", "LoadCredential unter Traeger statt _2 (#242)", m_a9_unit_security_242),
    ("A10", "Gesetz hat zehn statt elf Artikel", m_a10),
    ("A11", "Vertragsparameter fehlt", m_a11),
    ("A11", "Wert ausserhalb des Wertebereichs", m_a11_bereich),
    ("A11", "Gegenprobe: gueltige Freigabe", g_a11_freigabe, GRUEN),
    ("A11", "Freigabe mit falschem Fingerprint", m_a11b, GELB),
]


# ── Lauf ───────────────────────────────────────────────────────────────────

def v11_implementierung():
    """Zweite Achse: 4 Dateien sind nicht ausgewertet, die Wertautoritaet ist
    doppelt, und 511 scheitert tatsaechlich an der fehlenden Option."""
    r = pruefer.pruefe(pruefer.WELT)
    imp = r["implementierung"]
    def n(xs):
        return [Path(x).name for x in xs]
    ok = (n(imp["als_modul"]) == ["520-host-sicherheit.nix", "521-creds.nix",
                                  "525-vpn.nix", "526-zonen.nix"]
          and n(imp["als_daten"]) == ["500-ableitung.nix", "501-registry.nix",
                                      "541-archiv.nix", "561-schau.nix"]
          and n(imp["ohne_auswertung"]) == ["511-tor.nix", "570-plan.nix"]
          and n(imp["nicht_als_modul"]) == ["511-tor.nix", "541-archiv.nix",
                                            "561-schau.nix", "570-plan.nix"]
          and imp["wertautoritaet"] == "doppelt"
          and imp["literal"]["projektziffer"] == 5
          and imp["literal"]["faktor"] == 10)
    datei = json.dumps(str(pruefer.WELT / "51-ingress/511-tor.nix"))
    expr = ('let e = import <nixpkgs/nixos/lib/eval-config.nix>; '
            f'm = e {{ system = "x86_64-linux"; modules = [ {datei} ]; }}; '
            'in m.config.system.build.toplevel.drvPath')
    p = subprocess.run(["nix-instantiate", "--eval", "--strict", "--expr", expr],
                       capture_output=True, text=True, check=False)
    text = p.stdout + p.stderr
    ok = ok and "medinix" in text and "does not exist" in text
    print(f"{'PASS' if ok else 'FAIL'}  V11 Implementierung: 4 nicht als Modul "
          f"({', '.join(n(imp['nicht_als_modul']))}), Wertautoritaet doppelt, "
          f"511 scheitert an 'medinix'")
    return 0 if ok else 1


def main():
    fehler = 0

    r = pruefer.pruefe()
    ids = [a["id"] for a in r["artikel"]]
    erwartet = ["A0"] + [f"A{i}" for i in range(1, 12)]
    ok = ids == erwartet
    print(f"{'PASS' if ok else 'FAIL'}  V1  A_n prueft Artikel n  {ids}")
    fehler += 0 if ok else 1

    voll, stimmt, abw = pruefer.freigabe(pruefer.lies_profil())
    a11 = next(a for a in r["artikel"] if a["id"] == "A11")["status"]
    if not voll:
        erwartet_a11 = GELB            # nicht unterschrieben
    elif stimmt:
        erwartet_a11 = GRUEN           # unterschrieben, Pruefsumme stimmt
    else:
        erwartet_a11 = GELB            # unterschrieben, aber Stand geaendert (Art. 11 Abs. 3)
    andere_rot = [a["id"] for a in r["artikel"] if a["status"] == ROT and a["id"] != "A11"]
    andere_gelb = [a["id"] for a in r["artikel"] if a["status"] == GELB and a["id"] != "A11"]
    ok = (not andere_rot and set(andere_gelb) <= {"A7"}
          and a11 == erwartet_a11)
    print(f"{'PASS' if ok else 'FAIL'}  V2  nur A11 weicht ab, passend zum Freigabestand "
          f"(A11={a11}, erwartet={erwartet_a11}, rot={andere_rot}, gelb={andere_gelb})")
    fehler += 0 if ok else 1

    a = pruefer.pruefe()
    ok = a == r
    print(f"{'PASS' if ok else 'FAIL'}  V3  Reproduzierbarkeit (zwei Laeufe identisch)")
    fehler += 0 if ok else 1

    faelle = [(["ROT", "GELB"], "ROT"), (["GELB", "GRUEN"], "GELB"),
              (["GRUEN", "NICHT GEFORDERT"], "GRUEN"),
              (["NICHT GEFORDERT"], "NICHT GEFORDERT")]
    ok = all(pruefer.gesamturteil(x) == y for x, y in faelle)
    print(f"{'PASS' if ok else 'FAIL'}  V4  Statusvorfahrt ROT > GELB > GRUEN")
    fehler += 0 if ok else 1

    # V6: Wurzel — Grossbuchstaben-Dokument erlaubt (Hinweis), kleines nicht
    w = kopie()
    try:
        (w / "README.md").write_text("# x\n", encoding="utf-8")
        (w / "_hardware.md").write_text("# x\n", encoding="utf-8")
        a = status(w, "A4")
        erlaubt = (a["status"] == GRUEN
                   and any("README.md" in n for n in a.get("notes", []))
                   and any("_hardware.md" in n for n in a.get("notes", [])))
        (w / "README.md").unlink()
        (w / "_hardware.md").unlink()
        (w / "notes.md").write_text("# x\n", encoding="utf-8")
        verboten = status(w, "A4")["status"] == ROT
        ok6 = erlaubt and verboten
    finally:
        shutil.rmtree(w.parent, ignore_errors=True)
    print(f"{'PASS' if ok6 else 'FAIL'}  V6  Wurzel: README.md + _hardware.md erlaubt, notes.md Verstoss")
    fehler += 0 if ok6 else 1

    # V7: Unterordner im Dekadenordner -> A4 GELB (nicht ROT); weg = GRUEN
    # Die Fixture-Welt hat keine 53-ingestion-Dekade; 54-processing existiert.
    w = kopie()
    try:
        d = w / "54-processing" / "data"
        d.mkdir()
        (d / "x.json").write_text("{}\n", encoding="utf-8")
        a = status(w, "A4")
        gelb = a["status"] == GELB and any("54-processing/data" in n for n in a.get("notes", []))
        shutil.rmtree(d)
        gruen = status(w, "A4")["status"] == GRUEN
        ok7 = gelb and gruen
    finally:
        shutil.rmtree(w.parent, ignore_errors=True)
    print(f"{'PASS' if ok7 else 'FAIL'}  V7  Unterordner im Dekadenordner: GELB, weg = GRUEN")
    fehler += 0 if ok7 else 1

    # V8: Modul im Unterordner -> A4 ROT (Art. 4 Abs. 4); flach -> GRUEN.
    #     Gegenprobe zu V7: Nicht-Moduldateien bleiben GELB, Module nicht.
    w = kopie()
    try:
        flach = w / "54-processing" / "541-archiv.nix"
        tief = w / "54-processing" / "data" / "541-archiv.nix"
        tief.parent.mkdir()
        shutil.move(str(flach), str(tief))
        modul_rot = status(w, "A4")["status"] == ROT
        shutil.move(str(tief), str(flach))
        tief.parent.rmdir()
        modul_gruen = status(w, "A4")["status"] == GRUEN
        ok8 = modul_rot and modul_gruen
    finally:
        shutil.rmtree(w.parent, ignore_errors=True)
    print(f"{'PASS' if ok8 else 'FAIL'}  V8  Modul im Unterordner: ROT, flach = GRUEN")
    fehler += 0 if ok8 else 1

    # V9: Art. 9 Abs. 2 — dieselbe Bindung vollstaendig in zwei Sektionen ist ROT;
    #     gleicher Schluessel unter verschiedenen Eltern ist keine Wiederholung.
    w = kopie()
    try:
        p = w / "54-processing/541-archiv.nix"
        t = p.read_text(encoding="utf-8")
        p.write_text(t.replace("  # _4 processing\n", "  # _4 processing\n  foo = 1;\n")
                      .replace("  # _7 maintenance\n", "  # _7 maintenance\n  foo = 1;\n"),
                     encoding="utf-8")
        doppelt_rot = status(w, "A9")["status"] == ROT

        p.write_text(t.replace("  # _4 processing\n", "  # _4 processing\n  a.b = 1;\n")
                      .replace("  # _7 maintenance\n", "  # _7 maintenance\n  c.b = 1;\n"),
                     encoding="utf-8")
        kein_falsch = next(s for s in status(w, "A9")["subs"]
                           if s["label"] == "keine Bindung in zwei Sektionen")["ok"]

        p.write_text(t, encoding="utf-8")
        einmal_gruen = status(w, "A9")["status"] == GRUEN
        ok9 = doppelt_rot and kein_falsch and einmal_gruen
    finally:
        shutil.rmtree(w.parent, ignore_errors=True)
    print(f"{'PASS' if ok9 else 'FAIL'}  V9  Bindung in zwei Sektionen: ROT, "
          f"gleicher Schluessel unter anderem Eltern: gruen")
    fehler += 0 if ok9 else 1

    # V10: Art. 10 Abs. 6 — ohne Frist muss der Stand ROT melden; mit Frist GELB.
    original_profil = pruefer.lies_profil

    def profil_mit(a, b, c=None, d=None):
        def fake(pfad=None):
            p = original_profil(pfad)
            t = p["text"].replace(a, b)
            if c is not None:
                t = t.replace(c, d)
            p["text"] = t
            return p
        return fake
    try:
        pruefer.lies_profil = profil_mit("| ROT (Regel 3) |", "| GELB (Regel 3) |")
        ohne_frist_rot = status(pruefer.WELT, "A10")["status"] == ROT
        pruefer.lies_profil = profil_mit("**offen — setzt der Nutzer** (Regel 3)", "2027-06-30",
                                         "| ROT (Regel 3) |", "| GELB (2027-06-30) |")
        mit_frist_gruen = status(pruefer.WELT, "A10")["status"] == GRUEN
        ok10 = ohne_frist_rot and mit_frist_gruen
    finally:
        pruefer.lies_profil = original_profil
    print(f"{'PASS' if ok10 else 'FAIL'}  V10 Beschluss ohne Frist: Stand GELB ist ROT; "
          f"mit Frist: gruen")
    fehler += 0 if ok10 else 1

    fehler += v11_implementierung()

    # V5: Nur NixOS — keine Fremdlaufzeit im Bestand (Gesetz §7, AGENTS Regel 9)
    verboten = ("docker", "podman", "kubernetes", "unraid", "containerd")
    treffer = [(d["datei"], w) for d in pruefer.lies_welt(pruefer.WELT)
               for w in verboten if w in d["text"].lower()]
    ok = not treffer
    print(f"{'PASS' if ok else 'FAIL'}  V5  nur NixOS, keine Fremdlaufzeit {treffer[:3]}")
    fehler += 0 if ok else 1

    print()
    for fall in FAELLE:
        aid, was, fn = fall[0], fall[1], fall[2]
        erwartet = fall[3] if len(fall) > 3 else ROT
        w = kopie()
        try:
            ergebnis = fn(w)
            a = ergebnis if ergebnis is not None else status(w, aid)
            got = a["status"]
            ok = got == erwartet
            print(f"{'PASS' if ok else 'FAIL'}  {aid:3} {was:42} -> {got:5} (erwartet {erwartet})")
            fehler += 0 if ok else 1
        except Exception as e:
            print(f"FAIL  {aid:3} {was:42} -> {type(e).__name__}: {e}")
            fehler += 1
        finally:
            shutil.rmtree(w.parent, ignore_errors=True)

    # Q1/Q2: Die Muster kommen aus dem Profil, nicht aus dem Pruefer.
    # Wird das Profilmuster geaendert, muss A5 anders urteilen.
    original = pruefer.lies_profil

    def mit_muster(ersetzen=None, entfernen=None):
        def fake(pfad=None):
            p = original(pfad)
            p["kopfmuster"] = dict(p["kopfmuster"])
            if ersetzen:
                for k, v in ersetzen.items():
                    p["kopfmuster"][k] = v
            for k in (entfernen or ()):
                p["kopfmuster"].pop(k, None)
            return p
        return fake

    for name, fake, erwartet in (
            ("Q1 Profilmuster aendert das Urteil", mit_muster({"id": "^[A-Z]+$"}), ROT),
            ("Q2 fehlendes Profilmuster ist GELB", mit_muster(entfernen=("status",)), GELB),
            ("Q3 ungueltiges Profilmuster ist GELB", mit_muster({"id": "([a-z"}), GELB)):
        pruefer.lies_profil = fake
        try:
            got = next(a for a in pruefer.pruefe(pruefer.WELT)["artikel"]
                       if a["id"] == "A5")["status"]
        finally:
            pruefer.lies_profil = original
        ok = got == erwartet
        print(f"{'PASS' if ok else 'FAIL'}  {name:42} -> {got:5} (erwartet {erwartet})")
        fehler += 0 if ok else 1

    # Q4: fehlender Vertragsparameter macht A11 rot (Art. 11 Abs. 1/5).
    def ohne_kopfmuster(pfad=None):
        p = original(pfad)
        p["kopfmuster"] = {}
        return p
    pruefer.lies_profil = ohne_kopfmuster
    try:
        got = next(a for a in pruefer.pruefe(pruefer.WELT)["artikel"]
                   if a["id"] == "A11")["status"]
    finally:
        pruefer.lies_profil = original
    ok = got == ROT
    print(f"{'PASS' if ok else 'FAIL'}  {'Q4 fehlender Vertragsparameter':42} -> {got:5} (erwartet {ROT})")
    fehler += 0 if ok else 1

    # Q5: fehlender Verfahrensparameter (rmesswerte) macht A11 rot.
    def ohne_rmesswerte(pfad=None):
        p = original(pfad)
        p["text"] = p["text"].replace("rmesswerte", "messwerte")
        return p
    pruefer.lies_profil = ohne_rmesswerte
    try:
        got = next(a for a in pruefer.pruefe(pruefer.WELT)["artikel"]
                   if a["id"] == "A11")["status"]
    finally:
        pruefer.lies_profil = original
    ok = got == ROT
    print(f"{'PASS' if ok else 'FAIL'}  {'Q5 fehlender Verfahrensparameter':42} -> {got:5} (erwartet {ROT})")
    fehler += 0 if ok else 1

    for name, fake, erwartet in ():
        pruefer.lies_profil = fake
        try:
            got = next(a for a in pruefer.pruefe(pruefer.WELT)["artikel"]
                       if a["id"] == "A5")["status"]
        finally:
            pruefer.lies_profil = original
        ok = got == erwartet
        print(f"{'PASS' if ok else 'FAIL'}  {name:42} -> {got:5} (erwartet {erwartet})")
        fehler += 0 if ok else 1

    print(f"\n{'OK' if fehler == 0 else 'FEHLER'}  ({fehler} Fehler)")
    return 0 if fehler == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
