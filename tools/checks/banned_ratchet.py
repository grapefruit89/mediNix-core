#!/usr/bin/env -S python3 -B
"""Zentrale Auswertung der 1-SSoT-Verbotsratsche (5-medinix-core/50-foundation/banned-ratchet.json).

Die JSON-Datei bleibt die einzige Datenquelle fuer Muster, Scope, rawString und
Doku-Token. Dieses Modul:

* liest und validiert die Policy genau einmal pro Check-Lauf,
* prueft Pflichtfelder, Typen, eindeutige IDs, Scope, rawString und POSIX-ERE-Reinheit,
* uebersetzt POSIX-ERE deterministisch nach Python-re (inkl. POSIX-Zeichenklassen),
* prueft Doku-Sync und die leere banned_allowlist,
* sichert die Append-only-Regel ueber einen generierten SHA-256-Eintragslock,
* wendet jede Regel nur im passenden Modus (code/rawString) und Scope an.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

REQUIRED_ENTRY_KEYS = (
    "category",
    "docToken",
    "id",
    "pattern",
    "rawString",
    "reason",
    "replacement",
    "scope",
)
ALLOWED_SCOPES = ("all", "core", "nix")
SCAN_SUFFIXES = (".nix", ".sh", ".py", ".yml", ".yaml", ".bash", ".service")
POLICY_REL = Path("5-medinix-core/50-foundation/banned-ratchet.json")
DOC_REL = Path("5-medinix-core/50-foundation/BANNED_TECHNOLOGIES.md")
LOCK_REL = Path("5-medinix-core/50-foundation/banned-ratchet.lock.json")
GATE_POLICY_REL = Path("tools/gate-policy.json")

# POSIX-Zeichenklassen, deterministisch in ASCII/C-Locale-Semantik.
_POSIX_CLASSES = {
    "alnum": "0-9A-Za-z",
    "alpha": "A-Za-z",
    "blank": r" \t",
    "cntrl": r"\x00-\x1f\x7f",
    "digit": "0-9",
    "graph": r"\x21-\x7e",
    "lower": "a-z",
    "print": r"\x20-\x7e",
    "punct": r"!-/:-@\[-`{-~",
    "space": r" \t\r\n\f\v",
    "upper": "A-Z",
    "xdigit": "0-9A-Fa-f",
}

_TEXT_ASSIGN = re.compile(
    r"\b(?:message|description|help|warning|example)\s*=\s*''.*?''", re.S
)
_PY_DOC = re.compile(r'"""(?:.|\n)*?"""|\'\'\'(?:.|\n)*?\'\'\'')
_QUOTED = re.compile(r'"(?:[^"\\]|\\.)*"')
_COMMENT = re.compile(r"(?m)^[ \t]*#.*$")


class BannedPolicyError(Exception):
    """Policy-/Schema-/Append-only-Fehler mit vollstaendiger Fehlerliste."""

    def __init__(self, errors: list[str]):
        self.errors = errors
        super().__init__("; ".join(errors))


@dataclass(frozen=True)
class Rule:
    id: str
    category: str
    doc_token: str
    pattern: str
    raw_string: bool
    scope: str
    reason: str
    replacement: str
    compiled: re.Pattern[str]

    @property
    def label(self) -> str:
        return f"ratchet:{self.id} ({self.category})"

    def applies(self, rel: str) -> bool:
        if self.scope == "all":
            return True
        is_core = re.match(r"^5-medinix-core/5[0-8]-", rel) is not None
        if self.scope == "core":
            return is_core
        if self.scope == "nix":
            return rel.endswith(".nix")
        return False


@dataclass(frozen=True)
class Hit:
    rel: str
    line: int
    rule: Rule
    matched: str


@dataclass(frozen=True)
class Policy:
    rules: tuple[Rule, ...]

    def evaluate_text(self, rel: str, text: str) -> list[Hit]:
        code_text = preprocess(text, raw=False)
        raw_text = preprocess(text, raw=True)
        rules = [r for r in self.rules if r.applies(rel)]
        hits: list[Hit] = []
        # Text einmal je Modus scannen; kompilierte Muster sind wiederverwendbar.
        for rule in rules:
            source = raw_text if rule.raw_string else code_text
            for match in rule.compiled.finditer(source):
                line = source.count("\n", 0, match.start()) + 1
                hits.append(Hit(rel, line, rule, match.group(0)))
        return hits


def _blank(match: re.Match[str]) -> str:
    return "\n" * match.group(0).count("\n")


def _blank_quoted(match: re.Match[str]) -> str:
    # Inhalt entfernen, Zeilenstruktur fuer Datei:Zeile erhalten.
    return '""' + "\n" * match.group(0).count("\n")


def preprocess(text: str, *, raw: bool) -> str:
    """Blendet Doku-Strings, Kommentare und (im Code-Modus) Strings aus.

    Lineare Zeilenzahl bleibt erhalten, damit Fundstellen exakt dieselbe Zeile
    melden. raw=True laesst doppelt gequotete Strings sichtbar (rawString-Regeln).
    """
    text = _TEXT_ASSIGN.sub(_blank, text)
    if not raw:
        text = _PY_DOC.sub(_blank, text)
        text = _QUOTED.sub(_blank_quoted, text)
    return _COMMENT.sub("", text)


def strip_flake_negative_checks(rel: str, text: str) -> str:
    """Blendet in flake.nix ausschliesslich bewusste checks.mediNix-negative-* Fixtures aus."""
    if rel != "flake.nix":
        return text
    lines = text.splitlines(keepends=True)
    out: list[str] = []
    in_neg = False
    neg_indent = 0
    for line in lines:
        m = re.match(r"^(\s*)checks\.mediNix-negative-[A-Za-z0-9_-]+\s*=", line)
        if m:
            in_neg = True
            neg_indent = len(m.group(1))
        elif in_neg:
            stripped = line.lstrip(" ")
            indent = len(line) - len(stripped)
            if (
                stripped
                and indent <= neg_indent
                and (
                    stripped.startswith("checks.")
                    or stripped.startswith("# ──")
                    or stripped.startswith("};")
                )
                and not stripped.startswith("checks.mediNix-negative-")
            ):
                in_neg = False
        out.append("\n" if in_neg else line)
    return "".join(out)


def translate_posix_ere(pattern: str) -> str:
    """Validiert reine POSIX-ERE und uebersetzt POSIX-Klassen nach Python-re."""
    if not isinstance(pattern, str) or not pattern:
        raise ValueError("leeres Muster")
    out: list[str] = []
    i = 0
    n = len(pattern)
    while i < n:
        ch = pattern[i]
        if ch == "\\":
            if i + 1 >= n:
                raise ValueError("abschliessender Backslash")
            nxt = pattern[i + 1]
            if nxt in "sdwbSDWB":
                raise ValueError(f"PCRE-Kurzklasse \\{nxt} ist kein POSIX-ERE")
            if nxt in "123456789":
                raise ValueError(f"Backreference \\{nxt} ist kein POSIX-ERE")
            if nxt in "AZzGpPQE":
                raise ValueError(f"PCRE-Escape \\{nxt} ist kein POSIX-ERE")
            out.append("\\" + nxt)
            i += 2
            continue
        if ch == "[":
            j = i + 1
            cls: list[str] = ["["]
            if j < n and pattern[j] == "^":
                cls.append("^")
                j += 1
            if j < n and pattern[j] == "]":
                cls.append("]")
                j += 1
            closed = False
            while j < n:
                if pattern[j] == "\\" and j + 1 < n:
                    cls.append("\\" + pattern[j + 1])
                    j += 2
                    continue
                if pattern[j] == "[" and j + 1 < n and pattern[j + 1] in ":=.":
                    marker = pattern[j + 1]
                    if marker != ":":
                        raise ValueError("Collating/Equivalence-Klassen sind nicht unterstuetzt")
                    end = pattern.find(":]", j + 2)
                    if end == -1:
                        raise ValueError("nicht abgeschlossene POSIX-Zeichenklasse")
                    name = pattern[j + 2 : end]
                    if name not in _POSIX_CLASSES:
                        raise ValueError(f"unbekannte POSIX-Zeichenklasse [:{name}:]")
                    cls.append(_POSIX_CLASSES[name])
                    j = end + 2
                    continue
                if pattern[j] == "]":
                    cls.append("]")
                    j += 1
                    closed = True
                    break
                cls.append(pattern[j])
                j += 1
            if not closed:
                raise ValueError("nicht abgeschlossene Zeichenklasse")
            out.append("".join(cls))
            i = j
            continue
        if ch == "(" and i + 1 < n and pattern[i + 1] == "?":
            raise ValueError("PCRE-Gruppenkonstrukt (?...) ist kein POSIX-ERE")
        if ch in "*+?" and i + 1 < n and pattern[i + 1] == "?":
            raise ValueError("Lazy-Quantor ist kein POSIX-ERE")
        if ch == "}" and i + 1 < n and pattern[i + 1] == "?":
            raise ValueError("Lazy-Intervall ist kein POSIX-ERE")
        out.append(ch)
        i += 1
    return "".join(out)


def _validate_regex(pattern: str) -> re.Pattern[str] | None:
    translated = translate_posix_ere(pattern)
    return re.compile(translated, re.MULTILINE)


def _entry_fingerprint(entry: dict[str, object]) -> str:
    canonical = {key: entry[key] for key in REQUIRED_ENTRY_KEYS}
    payload = json.dumps(
        canonical, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def write_lock(root: Path | None = None) -> Path:
    """Schreibt den generierten Append-only-Fingerprint-Lock aus der Policy."""
    root = Path(root) if root is not None else Path(__file__).resolve().parents[2]
    policy, _ = _validate(root, check_lock=False)
    lock_path = root / LOCK_REL
    data = {
        "version": 1,
        "algorithm": "sha256",
        "entries": [_entry_fingerprint(entry) for entry in policy],
    }
    lock_path.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return lock_path


def _validate(root: Path, *, check_lock: bool) -> tuple[list[dict[str, object]], list[str]]:
    errors: list[str] = []
    policy_path = root / POLICY_REL
    doc_path = root / DOC_REL
    gate_policy_path = root / GATE_POLICY_REL

    if not policy_path.is_file():
        return [], [f"{POLICY_REL}: Datei fehlt"]
    try:
        data = json.loads(policy_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        return [], [f"{POLICY_REL}: nicht lesbares JSON: {exc}"]
    if not isinstance(data, dict):
        return [], [f"{POLICY_REL}: Wurzel muss ein JSON-Objekt sein"]

    expected_top = {"version", "policy", "syntax", "entries"}
    extra_top = sorted(set(data) - expected_top)
    missing_top = sorted(expected_top - set(data))
    if extra_top:
        errors.append(f"{POLICY_REL}: unbekannte Top-Level-Felder: {', '.join(extra_top)}")
    if missing_top:
        errors.append(f"{POLICY_REL}: fehlende Top-Level-Felder: {', '.join(missing_top)}")
    if type(data.get("version")) is not int or data.get("version") != 1:
        errors.append(f"{POLICY_REL}: version muss int 1 sein")
    for field in ("policy", "syntax"):
        value = data.get(field)
        if not isinstance(value, str) or not value.strip():
            errors.append(f"{POLICY_REL}: {field} muss ein nichtleerer String sein")
    entries_raw = data.get("entries")
    if not isinstance(entries_raw, list) or not entries_raw:
        errors.append(f"{POLICY_REL}: entries muss eine nichtleere Liste sein")
        entries_raw = []

    doc_text = doc_path.read_text(encoding="utf-8", errors="replace").lower() if doc_path.is_file() else ""
    if not doc_path.is_file():
        errors.append(f"{DOC_REL}: Datei fehlt (Doc-Sync nicht pruefbar)")

    try:
        gate_policy = json.loads(gate_policy_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        errors.append(f"{GATE_POLICY_REL}: nicht lesbar (Allowlist-Pruefung): {exc}")
    else:
        allow = gate_policy.get("banned_allowlist") if isinstance(gate_policy, dict) else None
        if not isinstance(allow, dict) or allow:
            errors.append(
                f"{GATE_POLICY_REL}: banned_allowlist muss leer sein (Zero-Exception), gefunden: {allow!r}"
            )

    seen_ids: dict[str, int] = {}
    valid_entries: list[dict[str, object]] = []
    for idx, raw_entry in enumerate(entries_raw):
        loc = f"{POLICY_REL}[Eintrag {idx}]"
        if not isinstance(raw_entry, dict):
            errors.append(f"{loc}: Eintrag muss ein JSON-Objekt sein")
            continue
        eid = raw_entry.get("id")
        eid_txt = eid if isinstance(eid, str) and eid else f"<ungueltig@{idx}>"
        cat = raw_entry.get("category")
        cat_txt = cat if isinstance(cat, str) and cat else "<ohne-kategorie>"
        prefix = f"{POLICY_REL}[{eid_txt} ({cat_txt})]"
        keys = set(raw_entry)
        extra = sorted(keys - set(REQUIRED_ENTRY_KEYS))
        missing = sorted(set(REQUIRED_ENTRY_KEYS) - keys)
        if extra:
            errors.append(f"{prefix}: unbekannte Felder: {', '.join(extra)}")
        if missing:
            errors.append(f"{prefix}: fehlende Pflichtfelder: {', '.join(missing)}")
        ok = not extra and not missing

        for field in ("id", "category", "docToken", "pattern", "reason", "replacement"):
            value = raw_entry.get(field)
            if not isinstance(value, str) or not value.strip():
                errors.append(f"{prefix}: Feld {field} muss ein nichtleerer String sein")
                ok = False
        if isinstance(eid, str) and eid:
            if eid in seen_ids:
                errors.append(
                    f"{prefix}: doppelte ID (zuerst Eintrag {seen_ids[eid]}, jetzt {idx})"
                )
                ok = False
            else:
                seen_ids[eid] = idx
        if "rawString" in raw_entry and type(raw_entry.get("rawString")) is not bool:
            errors.append(f"{prefix}: rawString muss bool (true/false) sein")
            ok = False
        scope = raw_entry.get("scope")
        if not isinstance(scope, str) or scope not in ALLOWED_SCOPES:
            errors.append(
                f"{prefix}: scope muss einer von {', '.join(ALLOWED_SCOPES)} sein, gefunden: {scope!r}"
            )
            ok = False

        pat = raw_entry.get("pattern")
        if isinstance(pat, str) and pat:
            try:
                _validate_regex(pat)
            except (ValueError, re.error) as exc:
                errors.append(f"{prefix}: ungueltige POSIX-ERE: {exc} (Muster: {pat})")
                ok = False
        tok = raw_entry.get("docToken")
        if isinstance(tok, str) and tok and doc_text and tok.lower() not in doc_text:
            errors.append(
                f"{prefix}: docToken '{tok}' fehlt in {DOC_REL} (Doc-Sync)"
            )
            ok = False
        if ok:
            valid_entries.append(raw_entry)

    if check_lock:
        lock_path = root / LOCK_REL
        if not lock_path.is_file():
            errors.append(f"{LOCK_REL}: Append-only-Lock fehlt")
        else:
            try:
                lock = json.loads(lock_path.read_text(encoding="utf-8"))
            except (OSError, ValueError) as exc:
                errors.append(f"{LOCK_REL}: nicht lesbares JSON: {exc}")
            else:
                if (
                    not isinstance(lock, dict)
                    or set(lock) != {"version", "algorithm", "entries"}
                    or lock.get("version") != 1
                    or lock.get("algorithm") != "sha256"
                    or not isinstance(lock.get("entries"), list)
                    or not all(isinstance(h, str) and re.fullmatch(r"[0-9a-f]{64}", h) for h in lock.get("entries", []))
                ):
                    errors.append(f"{LOCK_REL}: ungueltiges Lock-Schema")
                else:
                    locked = lock["entries"]
                    if len(entries_raw) != len(locked):
                        errors.append(
                            f"{LOCK_REL}: Append-only verletzt: {len(entries_raw)} Eintraege, Lock erwartet {len(locked)}"
                        )
                    shared = min(len(entries_raw), len(locked))
                    for idx in range(shared):
                        raw_entry = entries_raw[idx]
                        if not isinstance(raw_entry, dict):
                            break
                        try:
                            fp = _entry_fingerprint(raw_entry)
                        except KeyError:
                            errors.append(f"{LOCK_REL}: Eintrag {idx} unvollstaendig, Fingerprint nicht pruefbar")
                            continue
                        if fp != locked[idx]:
                            eid = raw_entry.get("id", f"#{idx}")
                            errors.append(
                                f"{LOCK_REL}: Append-only verletzt: bestehender Eintrag {eid} (Index {idx}) wurde geaendert oder entfernt"
                            )
    return valid_entries, errors


def load_policy(root: Path | None = None) -> Policy:
    """Laedt und validiert Policy + Lock + Doc-Sync + Allowlist; wirft BannedPolicyError."""
    root = Path(root) if root is not None else Path(__file__).resolve().parents[2]
    entries, errors = _validate(root, check_lock=True)
    if errors:
        raise BannedPolicyError(errors)
    rules: list[Rule] = []
    for entry in entries:
        compiled = _validate_regex(str(entry["pattern"]))
        assert compiled is not None
        rules.append(
            Rule(
                id=str(entry["id"]),
                category=str(entry["category"]),
                doc_token=str(entry["docToken"]),
                pattern=str(entry["pattern"]),
                raw_string=bool(entry["rawString"]),
                scope=str(entry["scope"]),
                reason=str(entry["reason"]),
                replacement=str(entry["replacement"]),
                compiled=compiled,
            )
        )
    return Policy(tuple(rules))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--update-lock", action="store_true", help="Append-only-Lock neu generieren")
    args = parser.parse_args(argv)
    root = Path(__file__).resolve().parents[2]
    if args.update_lock:
        try:
            lock = write_lock(root)
        except BannedPolicyError as exc:
            for err in exc.errors:
                print(f"FEHLER: {err}")
            return 1
        print(f"OK: Lock geschrieben: {lock.relative_to(root)}")
        return 0
    try:
        policy = load_policy(root)
    except BannedPolicyError as exc:
        for err in exc.errors:
            print(f"FEHLER: {err}")
        return 1
    print(f"OK: {len(policy.rules)} Ratchet-Regeln geladen/validiert.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
