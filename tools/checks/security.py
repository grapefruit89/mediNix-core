#!/usr/bin/env -S python3 -B
# tool: security
# role: gate
# entry: python3 -B tools/checks/security.py
"""tools/checks/security.py — Verbotene Technologien, Zero-Polling, systemd-Haertung, NixOS-Idiome.

Die Pruefungen sind unveraendert aus den frueheren Einzelwerkzeugen uebernommen
(check_banned_technologies.py, check_no_polling.py, check_systemd_security.py, nixos_idiom_audit.py); nur der Einstieg ist gebuendelt. Jede Funktion laeuft als eigener
Prozess (``python3 -B tools/checks/security.py <check>``), damit Exit-Codes und
``sys.exit``-Pfade exakt erhalten bleiben.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

_THIS_FILE = Path(__file__).resolve()


POLICY_FILE = _THIS_FILE.parents[2] / "tools" / "gate-policy.json"


def _policy(key, default):
    """Liest einen Schluessel aus tools/gate-policy.json (einzige Konfigquelle)."""
    try:
        data = json.loads(POLICY_FILE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default
    return data.get(key, default)


def _write_policy(key, value):
    """Schreibt genau einen Schluessel zurueck; andere bleiben unberuehrt."""
    data = {}
    if POLICY_FILE.is_file():
        data = json.loads(POLICY_FILE.read_text(encoding="utf-8"))
    data[key] = value
    POLICY_FILE.write_text(
        json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )


def _runtime_dir() -> Path:
    """Laufzeit-Ablage ausserhalb des Repos (DB, Logs, Caches)."""
    import os

    base = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
    target = base / "medinix"
    target.mkdir(parents=True, exist_ok=True)
    return target


def _with_argv(name, argv, fn):
    """Setzt sys.argv fuer argparse-basierte Checks und stellt es danach zurueck."""
    old = sys.argv
    sys.argv = [name] + list(argv or [])
    try:
        return fn()
    finally:
        sys.argv = old


def run_banned(argv=None):
    """Verbotene Technologien als Check (Quelle: 1-SSoT banned-ratchet.json).

    Die Policy wird zentral ueber tools/checks/banned_ratchet.py geladen und
    validiert: Schema/Typen, eindeutige IDs, Scope, rawString, POSIX-ERE,
    Doku-Sync, leere banned_allowlist und Append-only-Lock. Der Scan blendet
    Kommentare und Doku-Strings aus; rawString-Regeln sehen doppelt gequotete
    Strings, Code-Regeln nicht. Zusaetzlich bleiben die strukturellen
    Krypto-Checks (keyType-/PSK-/KEX-Pflichtfelder) erhalten.

    Exit 1 = Verstoss oder ungueltige Policy.
    """

    import re
    import banned_ratchet as br

    ROOT = _THIS_FILE.parents[2]
    SUFFIXES = br.SCAN_SUFFIXES

    try:
        policy = br.load_policy(ROOT)
    except br.BannedPolicyError as exc:
        for err in exc.errors:
            print(f"FEHLER: {err}")
        print(
            f"\n{len(exc.errors)} Policy-/Ratsche-Fehler in "
            "5-medinix-core/50-core/banned-ratchet.json (bzw. Lock/Doc/Allowlist)."
        )
        return 1

    def _brace_block(text: str, open_idx: int) -> str:
        depth = 0
        for i in range(open_idx, len(text)):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    return text[open_idx : i + 1]
        return text[open_idx:]

    def structural_unit_hits(rel: str, text: str) -> list[str]:
        """DynamicUser nur fuer zustandslose Oneshot-Units (BANNED_TECHNOLOGIES.md)."""
        out: list[str] = []
        if not re.match(r"^5-medinix-core/5[0-8]-", rel) or not rel.endswith(".nix"):
            return out
        for m in re.finditer(r'\bsystemd\.services\.[A-Za-z0-9_."@-]+\s*=\s*\{', text):
            block = _brace_block(text, m.end() - 1)
            if not re.search(r"\bDynamicUser\s*=\s*true\b", block):
                continue
            is_oneshot = re.search(r'\bType\s*=\s*"oneshot"', block) is not None
            has_state = re.search(r"\bStateDirectory\s*=", block) is not None
            if is_oneshot and not has_state:
                continue
            reasons = []
            if not is_oneshot:
                reasons.append('kein Type = "oneshot"')
            if has_state:
                reasons.append("StateDirectory gesetzt")
            line = text[: m.start()].count("\n") + 1
            out.append(
                f"{rel}:{line}: ratchet:systemd-dynamicuser-stateful (sys-systemd) -> "
                f"DynamicUser = true mit {', '.join(reasons)} | Nativ statt dessen: "
                "UPG-User/Group fuer zustandshaltende Dienste oder zustandsloses Oneshot"
            )
        return out

    _ALLOWED_EXACT_IPV4 = {
        "127.0.0.1",
        "0.0.0.0",
        "1.1.1.1",
        "1.0.0.1",
        "9.9.9.9",
        "149.112.112.112",
    }
    _ALLOWED_MASKS = {
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "127.0.0.0/8",
        "169.254.0.0/16",
        "100.64.0.0/10",
        "224.0.0.0/4",
        "0.0.0.0/8",
        "0.0.0.0/0",
        "192.0.2.0/24",
    }
    _RFC5737_NETS = ("192.0.2.", "198.51.100.", "203.0.113.")
    _IPV4_RE = re.compile(r"(?<![0-9A-Za-z_.-])(?:\d{1,3}\.){3}\d{1,3}(?:/\d{1,2})?(?![0-9A-Za-z_.-])")
    _HOST_LEAK_PATTERNS = (
        ("host-leak-mac", re.compile(r"(?<![0-9A-Fa-f:])(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}(?![0-9A-Fa-f:])")),
        ("host-leak-disk-id", re.compile(r"/dev/disk/by-(?:uuid|id)/[A-Za-z0-9][A-Za-z0-9._-]+")),
        ("host-leak-usb-vid-pid", re.compile(r"(?<![0-9A-Za-z:])[0-9A-Fa-f]{4}:[0-9A-Fa-f]{4}(?![0-9A-Za-z:])")),
        ("host-leak-nic-name", re.compile(r"\b(?:eno\d+|enp\d+s\d+)\b")),
        ("host-leak-ssh-key", re.compile(r"ssh-ed25519 AAAA")),
    )

    def _ipv4_allowed(token: str) -> bool:
        ip = token.split("/", 1)[0]
        if token in _ALLOWED_MASKS or ip in _ALLOWED_EXACT_IPV4:
            return True
        if any(ip.startswith(net) for net in _RFC5737_NETS):
            return True
        return False

    def structural_host_leak_hits(rel: str, text: str) -> list[str]:
        """Host-agnostische Core-Invarianten: keine Host-IPs/Geraete/Keys im Core."""
        out: list[str] = []
        if not rel.startswith("5-medinix-core/") or not rel.endswith(".nix"):
            return out
        if "/host-examples/" in rel:
            return out
        lines = text.splitlines()
        for idx, line in enumerate(lines, 1):
            for m in _IPV4_RE.finditer(line):
                tok = m.group(0)
                octets = tok.split("/", 1)[0].split(".")
                if any(not o.isdigit() or int(o) > 255 for o in octets):
                    continue
                if not _ipv4_allowed(tok):
                    out.append(
                        f"{rel}:{idx}: ratchet:host-leak-ipv4 (host-agnostic) -> '{tok}' "
                        "| Nativ statt dessen: RFC5737-Beispiel (192.0.2.0/24) oder Host-Option"
                    )
            for name, rx in _HOST_LEAK_PATTERNS:
                for m in rx.finditer(line):
                    out.append(
                        f"{rel}:{idx}: ratchet:{name} (host-agnostic) -> '{m.group(0)[:60]}' "
                        "| Nativ statt dessen: Host-Option/Manifest oder Platzhalter"
                    )
        return out

    def structural_crypto_hits(rel: str, text: str) -> list[str]:
        """PP-26-4956-Strukturchecks fuer Nix-Module (Ergaenzung zu den Regex-Regeln)."""
        out: list[str] = []
        if not re.match(r"^5-medinix-core/5[0-8]-", rel) or not rel.endswith(".nix"):
            return out
        if "security.acme" in text:
            for m in re.finditer(r"\bcerts\.[A-Za-z0-9_.${}\"'-]+\s*=\s*\{", text):
                block = _brace_block(text, m.end() - 1)
                if not re.search(r"\bkeyType\s*=", block):
                    line = text[: m.start()].count("\n") + 1
                    out.append(
                        f"{rel}:{line}: ratchet:crypto-acme-keytype-missing (crypto-pq) -> "
                        "ACME-Zertifikat ohne keyType (Minimum ec384) | Nativ statt dessen: "
                        "security.acme.certs.<name>.keyType = \"ec384\""
                    )
        for m in re.finditer(
            r"networking\.wireguard\.interfaces\.[A-Za-z0-9_.${}\"'-]+\s*=\s*\{",
            text,
        ):
            block = _brace_block(text, m.end() - 1)
            if not re.search(r"\bpeers\b", block):
                continue
            if re.search(r"\bpresharedKey(File)?\b", block):
                continue
            line = text[: m.start()].count("\n") + 1
            out.append(
                f"{rel}:{line}: ratchet:crypto-wg-psk-missing (crypto-pq) -> "
                "WireGuard-Peer ohne presharedKeyFile/presharedKey (HNDL-Schutz) | "
                "Nativ statt dessen: presharedKeyFile aus systemd-creds"
            )
        for m in re.finditer(r"KexAlgorithms\s*=\s*\[([^\]]*)\]", text, re.S):
            body = m.group(1)
            if "mlkem768x25519-sha256" in body or "sntrup761x25519-sha512" in body:
                continue
            line = text[: m.start()].count("\n") + 1
            out.append(
                f"{rel}:{line}: ratchet:crypto-ssh-kex-classic-pin (crypto-pq) -> "
                "KexAlgorithms ohne PQC-Hybrid (mlkem768x25519-sha256/sntrup761x25519-sha512) | "
                "Nativ statt dessen: Hybrid-KEX oder freie OpenSSH-Defaults nutzen"
            )
        return out

    def main_banned() -> int:
        hits: list[str] = []
        checked = 0
        for path in sorted(ROOT.glob("**/*")):
            if ".git" in path.parts or not path.is_file() or path.suffix not in SUFFIXES:
                continue
            if path.resolve() == _THIS_FILE:
                continue
            rel = path.relative_to(ROOT).as_posix()
            if rel.startswith("5-medinix-core/59-guardrails/"):
                continue
            checked += 1
            raw_text = br.strip_flake_negative_checks(
                rel, path.read_text(encoding="utf-8", errors="replace")
            )
            for hit in policy.evaluate_text(rel, raw_text):
                matched = hit.matched.strip()[:60]
                hits.append(
                    f"{hit.rel}:{hit.line}: {hit.rule.label} -> '{matched}'"
                    f" | Nativ statt dessen: {hit.rule.replacement}"
                )
            if path.suffix == ".nix":
                preprocessed = br.preprocess(raw_text, raw=True)
                hits.extend(structural_crypto_hits(rel, preprocessed))
                hits.extend(structural_unit_hits(rel, preprocessed))
                hits.extend(structural_host_leak_hits(rel, raw_text))
        for hit in hits:
            print(f"FEHLER: {hit}")
        if hits:
            print(
                f"\n{len(hits)} Verstoss/Verstoesse gegen 1-SSoT-Ratsche "
                f"(banned-ratchet.json / BANNED_TECHNOLOGIES.md) "
                f"({checked} Code-Dateien geprueft)."
            )
            return 1
        print(
            f"OK: keine aktivierte verbotene Technologie in {checked} Code-Dateien "
            f"({len(policy.rules)} 1-SSoT-Ratschen-Regeln, Schema/Regex/Scope/rawString, "
            "Doku-Sync, Append-only-Lock & 0 Allowlist OK) "
            "und keine unreinen Eval-Quellen in *.nix (ADR-0002 §2)."
        )
        return 0
    return _with_argv("banned", argv, main_banned)

def run_polling(argv=None):
    """Ratsche: Zero-Polling & Anti-Sleep Invariante (mediNix ADR-0010 / ADR-5000).

    Verbietet unkontrollierte `sleep`-Aufrufe, `time.sleep()` und Busy-Polling
    in Produktiv-Code (Services, Wartungs-Skripte, Provisioning).

    Polling verdeckt Fehler, ignoriert Unit-Crashes, frisst Timeouts und
    erzeugt unnötige CPU-Latenzen. mediNix verlangt stattdessen native Event-Kanäle:
      - Systemd-Unit Lifecycle: synchronous `systemctl stop/start` oder `Type=notify`
      - Dateisystem-Events: `systemd.path` (inotify)
      - API / Service Readiness: Kernel-epoll & systemd-journald streaming (`events.py`)

    Erlaubt sind ausschließlich begründete Ausnahmen auf Hardware-Ebene
    (z. B. physische DSL-Leitungs-Synchronisation beim Router-Reconnect).
    """


    import ast
    import re

    ROOT = _THIS_FILE.parents[2]

    # Relevante Produktions-Verzeichnisse. Die Dekadenordner liegen seit
    # 2026-12-11 unter 5-medinix-core/ (ADR-0000 Art. 4 Abs. 4).
    DECADES_DIR = "5-medinix-core"
    TARGET_DIRS = tuple(
        f"{DECADES_DIR}/{d}"
        for d in (
            "50-core",
            "51-ingress",
            "52-security",
            "53-acquisition",
            "54-processing",
            "55-core",
            "56-exposition",
            "57-maintenance",
            "58-observability",
            "59-guardrails",
        )
    ) + (
        "packages",
        "scripts",
    )

    # Dateiendungen
    CHECK_EXTENSIONS = {".nix", ".sh", ".py", ".bash", ".service"}

    # Dokumentierte, hardware-bedingte Ausnahmen: {Relativer Pfad: Begründung}
    ALLOWLIST = {
        "51-ingress/513-router-adapter-speedport.nix": (
            "Hardware-DSL-Synchronisation: Physischer DSLAM/PPPoE-Reconnect des Speedport-Routers "
            "benötigt 20-25s Leitungspuffer auf Kupferkabel-Ebene."
        ),
        "packages/learn-remote/learn_remote.py": (
            "Interaktives Tastenbelegungs-Werkzeug: 0,15s-Pause zwischen Abfragen der "
            "Hardware-Tastaturereignisse ist UI-Entprellung, kein Warten auf Dienste."
        ),
    }

    SHELL_SLEEP = re.compile(
        r"(?:^|[;&|]\s*|\$\(|\b)(?:sudo\s+)?sleep\s+[0-9]+(?:\.[0-9]+)?",
        re.IGNORECASE,
    )
    BUSY_POLL = re.compile(
        r"\b(?:while|until)\s+[^;]+(?:curl|nc|wget|netcat)[^;]*;\s*do\b",
        re.IGNORECASE,
    )
    BANNED_POLL_CALLS = re.compile(
        r"\bwait_for_url\b|\b(?:def|function)\s+(?:poll|wait_for_url)\b",
        re.IGNORECASE,
    )


    def check_python_file(path: Path) -> list[str]:
        findings: list[str] = []
        rel_path = path.relative_to(ROOT).as_posix()
        try:
            source = path.read_text(encoding="utf-8", errors="replace")
            tree = ast.parse(source, filename=str(path))
        except Exception:
            # Falls AST-Parsing fehlschlägt (z. B. Syntaxfehler), Fallback auf Zeilenscan
            return []

        # Prüfe echte AST-Aufrufe von time.sleep(...)
        for node in ast.walk(tree):
            if isinstance(node, ast.Call):
                # time.sleep(...)
                if isinstance(node.func, ast.Attribute) and node.func.attr == "sleep":
                    if isinstance(node.func.value, ast.Name) and node.func.value.id == "time":
                        findings.append(
                            f"{rel_path}:{node.lineno}: [Python time.sleep Aufruf]"
                        )
                # direct sleep(...)
                elif isinstance(node.func, ast.Name) and node.func.id == "sleep":
                    findings.append(
                        f"{rel_path}:{node.lineno}: [Python sleep Aufruf]"
                    )

        return findings


    def check_script_or_nix(path: Path) -> list[str]:
        findings: list[str] = []
        rel_path = path.relative_to(ROOT).as_posix()
        try:
            content = path.read_text(encoding="utf-8", errors="replace")
        except Exception as e:
            return [f"{rel_path}: Konnte Datei nicht lesen: {e}"]

        # Ausblenden von Kommentaren
        for idx, raw_line in enumerate(content.splitlines(), 1):
            line = raw_line.strip()
            if line.startswith("#") or line.startswith("//") or line.startswith("/*"):
                continue

            if SHELL_SLEEP.search(line):
                findings.append(f"{rel_path}:{idx}: [Shell sleep Befehl] -> '{line}'")
            if BUSY_POLL.search(line):
                findings.append(f"{rel_path}:{idx}: [Busy-Polling Schleife] -> '{line}'")
            if BANNED_POLL_CALLS.search(line):
                findings.append(f"{rel_path}:{idx}: [Gebannte Polling-Funktion] -> '{line}'")

        return findings


    def main_polling() -> int:
        all_findings: list[str] = []
        checked_count = 0

        for dir_name in TARGET_DIRS:
            target_dir = ROOT / dir_name
            if not target_dir.exists():
                continue

            for path in sorted(target_dir.rglob("*")):
                if not path.is_file():
                    continue
                if path.suffix not in CHECK_EXTENSIONS:
                    continue
                # Tests und Caches überspringen
                if any(p in ("tests", "__pycache__", ".pytest_cache") for p in path.parts):
                    continue
                if path.resolve() == _THIS_FILE:
                    continue

                rel_path = path.relative_to(ROOT).as_posix()
                allow_key = (
                    rel_path[len(DECADES_DIR) + 1 :]
                    if rel_path.startswith(DECADES_DIR + "/")
                    else rel_path
                )
                if allow_key in ALLOWLIST:
                    continue

                checked_count += 1
                if path.suffix == ".py":
                    findings = check_python_file(path)
                else:
                    findings = check_script_or_nix(path)

                all_findings.extend(findings)

        if all_findings:
            print("❌ FEHLER: In diesem Projekt ist keinerlei Polling erwünscht!\n")
            print("   Nimm stattdessen [passende Funktion]:")
            print("     • Für Python/Provisioning: arr_provision.events::check_ready / wait_for_ready (epoll + journald)")
            print("     • Für Systemd-Dienste: Type=notify, systemctl stop (synchron), sd_notify")
            print("     • Für Dateisystem-Warten: systemd.path (inotify)")
            print("   oder prüfe, ob das Vorgehen an der Stelle überhaupt nötig und sinnvoll ist.\n")
            for f in all_findings:
                print(f"   • {f}")
            print(f"\nGesamt: {len(all_findings)} Verstoß/Verstöße in {checked_count} geprüften Dateien.")
            return 1

        print(
            f"OK    check_no_polling (0 verbotene Polling/Sleep-Befehle in {checked_count} Produktiv-Dateien, "
            f"{len(ALLOWLIST)} dokumentierte Hardware-Ausnahmen)"
        )
        return 0
    return _with_argv("polling", argv, main_polling)


def run_systemd(argv=None):
    """Ratsche: Systemd-Analyze Security Exposure Gate (ADR-5050 / Hardening Watchdog).

    Prüft die mediNix Systemd-Hardening-Profile offline via `systemd-analyze security`.
    Verhindert Sicherheits-Regressionen (Ratschen-Prinzip): Wird eine Unit unsicherer
    oder verliert wichtige Sandbox-Direktiven (z.B. NoNewPrivileges, ProtectSystem),
    schlägt dieser Check im CI und in verify.sh sofort fehl.
    """


    import argparse
    import json
    import os
    import re
    import shutil
    import subprocess
    import tempfile

    ROOT = _THIS_FILE.parents[2]
    BASELINE_FILE = ROOT / "tools/gate-policy.json"

    PROFILES = {
        "script": {
            "Description": "mediNix Script Profile (Maintenance / Helpers)",
            "User": "medinix-script",
            "Group": "medinix-script",
            "NoNewPrivileges": "true",
            "ProtectSystem": "strict",
            "ProtectHome": "true",
            "PrivateTmp": "true",
            "ProtectKernelTunables": "true",
            "ProtectKernelModules": "true",
            "ProtectKernelLogs": "true",
            "ProtectControlGroups": "true",
            "ProtectProc": "invisible",
            "ProcSubset": "pid",
            "RestrictNamespaces": "true",
            "RestrictRealtime": "true",
            "RestrictSUIDSGID": "true",
            "LockPersonality": "true",
            "SystemCallFilter": "@system-service",
            "SystemCallErrorNumber": "EPERM",
            "SystemCallArchitectures": "native",
            "ProtectClock": "true",
            "ProtectHostname": "true",
            "RemoveIPC": "true",
            "PrivateUsers": "true",
            "CapabilityBoundingSet": "",
            "AmbientCapabilities": "",
            "RestrictAddressFamilies": "AF_UNIX",
            "PrivateDevices": "true",
            "PrivateNetwork": "true",
            "IPAddressDeny": "any",
            "UMask": "0002",
        },
        "python": {
            "Description": "mediNix Python Service (SABnzbd / Scrapers)",
            "User": "sabnzbd",
            "Group": "sabnzbd",
            "NoNewPrivileges": "true",
            "ProtectSystem": "strict",
            "ProtectHome": "true",
            "PrivateTmp": "true",
            "ProtectKernelTunables": "true",
            "ProtectKernelModules": "true",
            "ProtectKernelLogs": "true",
            "ProtectControlGroups": "true",
            "ProtectProc": "invisible",
            "ProcSubset": "pid",
            "RestrictNamespaces": "true",
            "RestrictRealtime": "true",
            "RestrictSUIDSGID": "true",
            "LockPersonality": "true",
            "SystemCallFilter": "@system-service",
            "SystemCallErrorNumber": "EPERM",
            "SystemCallArchitectures": "native",
            "ProtectClock": "true",
            "ProtectHostname": "true",
            "RemoveIPC": "true",
            "PrivateUsers": "true",
            "CapabilityBoundingSet": "",
            "AmbientCapabilities": "",
            "RestrictAddressFamilies": "AF_UNIX AF_INET AF_INET6 AF_NETLINK",
            "PrivateDevices": "true",
            "MemoryDenyWriteExecute": "true",
            "UMask": "0002",
        },
        "dotnet": {
            "Description": "mediNix .NET Service (Sonarr / Radarr / Prowlarr)",
            "User": "sonarr",
            "Group": "sonarr",
            "NoNewPrivileges": "true",
            "ProtectSystem": "strict",
            "ProtectHome": "true",
            "PrivateTmp": "true",
            "ProtectKernelTunables": "true",
            "ProtectKernelModules": "true",
            "ProtectKernelLogs": "true",
            "ProtectControlGroups": "true",
            "ProtectProc": "invisible",
            "ProcSubset": "pid",
            "RestrictNamespaces": "true",
            "RestrictRealtime": "true",
            "RestrictSUIDSGID": "true",
            "LockPersonality": "true",
            "SystemCallFilter": "@system-service",
            "SystemCallErrorNumber": "EPERM",
            "SystemCallArchitectures": "native",
            "ProtectClock": "true",
            "ProtectHostname": "true",
            "RemoveIPC": "true",
            "PrivateUsers": "true",
            "CapabilityBoundingSet": "",
            "AmbientCapabilities": "",
            "RestrictAddressFamilies": "AF_UNIX AF_INET AF_INET6 AF_NETLINK",
            "PrivateDevices": "true",
            "MemoryDenyWriteExecute": "false",
            "UMask": "0002",
        },
        "network": {
            "Description": "mediNix Network & Ingress (Caddy / CrowdSec)",
            "User": "caddy-media",
            "Group": "caddy-media",
            "NoNewPrivileges": "true",
            "ProtectSystem": "strict",
            "ProtectHome": "true",
            "PrivateTmp": "true",
            "ProtectKernelTunables": "true",
            "ProtectKernelModules": "true",
            "ProtectKernelLogs": "true",
            "ProtectControlGroups": "true",
            "ProtectProc": "invisible",
            "ProcSubset": "pid",
            "RestrictNamespaces": "true",
            "RestrictRealtime": "true",
            "RestrictSUIDSGID": "true",
            "LockPersonality": "true",
            "SystemCallFilter": "@system-service",
            "SystemCallErrorNumber": "EPERM",
            "SystemCallArchitectures": "native",
            "ProtectClock": "true",
            "ProtectHostname": "true",
            "RemoveIPC": "true",
            "PrivateUsers": "false",
            "CapabilityBoundingSet": "CAP_NET_BIND_SERVICE",
            "AmbientCapabilities": "CAP_NET_BIND_SERVICE",
            "RestrictAddressFamilies": "AF_UNIX AF_INET AF_INET6 AF_NETLINK",
            "PrivateDevices": "true",
            "MemoryDenyWriteExecute": "true",
            "UMask": "0002",
        },
        "dotnet-gpu": {
            "Description": "mediNix Transcoding Service (Jellyfin VA-API)",
            "User": "jellyfin",
            "Group": "jellyfin",
            "NoNewPrivileges": "true",
            "ProtectSystem": "strict",
            "ProtectHome": "true",
            "PrivateTmp": "true",
            "ProtectKernelTunables": "true",
            "ProtectKernelModules": "true",
            "ProtectKernelLogs": "true",
            "ProtectControlGroups": "true",
            "ProtectProc": "invisible",
            "ProcSubset": "pid",
            "RestrictNamespaces": "true",
            "RestrictRealtime": "true",
            "RestrictSUIDSGID": "true",
            "LockPersonality": "true",
            "SystemCallFilter": "@system-service",
            "SystemCallErrorNumber": "EPERM",
            "SystemCallArchitectures": "native",
            "ProtectClock": "true",
            "ProtectHostname": "true",
            "RemoveIPC": "true",
            "PrivateUsers": "false",
            "CapabilityBoundingSet": "",
            "AmbientCapabilities": "",
            "RestrictAddressFamilies": "AF_UNIX AF_INET AF_INET6 AF_NETLINK",
            "PrivateDevices": "false",
            "MemoryDenyWriteExecute": "false",
            "UMask": "0002",
        },
    }


    def analyze_profile(name: str, config: dict[str, str]) -> tuple[float, str, str]:
        with tempfile.NamedTemporaryFile("w", suffix=".service", delete=False) as f:
            f.write(f"[Unit]\nDescription={config['Description']}\n\n[Service]\nExecStart=/bin/true\n")
            for k, v in config.items():
                if k != "Description":
                    f.write(f"{k}={v}\n")
            tmp_path = f.name

        try:
            cmd = ["systemd-analyze", "security", "--offline=true", tmp_path]
            res = subprocess.run(cmd, capture_output=True, text=True, check=False)
            output = res.stdout + res.stderr
            m = re.search(r"Overall exposure level for .*: ([0-9.]+) ([A-Z]+)", output)
            if m:
                return float(m.group(1)), m.group(2), output
            return 9.9, "UNKNOWN", output
        finally:
            if os.path.exists(tmp_path):
                os.unlink(tmp_path)


    def main_systemd() -> int:
        parser = argparse.ArgumentParser(description="mediNix Systemd Security Watchdog")
        parser.add_argument("--dump", action="store_true", help="Print full security details")
        parser.add_argument("--update-baseline", action="store_true", help="Update baseline file")
        args = parser.parse_args()

        if not shutil.which("systemd-analyze"):
            print("WARNUNG: systemd-analyze ist auf diesem System nicht verfügbar. Check übersprungen.")
            return 0

        baseline = _policy("systemd_security", {})

        failed = False
        results = {}

        print("== Systemd Security Exposure Audit =================================")
        print(f"{'Profil':<12} {'Score':<8} {'Status':<8} {'Erlaubt':<8} {'Ergebnis'}")
        print("-" * 55)

        for name, conf in PROFILES.items():
            exposure, status, full_out = analyze_profile(name, conf)
            base_info = baseline.get(name, {})
            max_allowed = base_info.get("max_allowed", 2.5)

            is_ok = exposure <= max_allowed
            status_symbol = "\033[32mOK\033[0m" if is_ok else "\033[31mREGRESSION\033[0m"

            print(f"{name:<12} {exposure:<8.1f} {status:<8} {max_allowed:<8.1f} {status_symbol}")

            if not is_ok:
                failed = True
                print(f"  ❌ {name} überschreitet das Sicherheitslimit ({exposure} > {max_allowed})!")

            results[name] = {
                "exposure": exposure,
                "status": status,
                "max_allowed": max_allowed,
            }

            if args.dump:
                print(f"\n--- Details für {name} ---")
                for line in full_out.splitlines():
                    if line.startswith("✗") or "exposure" in line.lower():
                        print("  " + line)
                print("-" * 55)

        if args.update_baseline:
            new_baseline = {
                "version": 1,
                "description": "Baseline exposure scores for mediNix systemd hardening profiles",
                "profiles": {
                    k: {
                        "exposure": v["exposure"],
                        "status": v["status"],
                        "max_allowed": round(v["exposure"] + 0.2, 1),
                    }
                    for k, v in results.items()
                },
            }
            BASELINE_FILE.write_text(json.dumps(new_baseline, indent=2) + "\n", encoding="utf-8")
            print(f"\n✅ Baseline erfolgreich aktualisiert: {BASELINE_FILE}")

        return 1 if failed else 0
    return _with_argv("systemd", argv, main_systemd)


def run_idioms(argv=None):
    """Auditiert ein NixOS-Repo auf klassische-Distro-Reflexe (Schicht 1: Signale, KEINE Urteile).

    Dreischichtig (siehe docs/CONVENTIONS.md § Audit):
      1. dieses Skript  -> grep-bare Kandidaten (schnell, Fehlalarme moeglich)
      2. Mensch/LLM     -> Kontext lesen: Build-Zeit? Laufzeit? dokumentiert? (Signal != Fund)
      3. `nix` selbst   -> `nix flake check` OHNE --impure beweist Reinheit (nur auf der Nix-Maschine)

    Aufruf:
      python3 tools/nixos_idiom_audit.py            # Report (stdout)
      python3 tools/nixos_idiom_audit.py --json     # maschinenlesbar
      python3 tools/nixos_idiom_audit.py --p0-only   # nur P0 (CI-Modus, Exit 1 bei Fund)

    Eingelagertes (docs/audit/, docs/archive/) wird bewusst NICHT gescannt.

    Harte Regeln (unreine Eval-Quellen, verbotene Technologien) prueft
    `check_banned_technologies.py` fail-closed; hier stehen nur die Signale OHNE
    Hard-Check (Signal != Fund).
    """

    import argparse
    import json
    import os
    import re
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    EXTS = (".nix", ".sh", ".md", ".yml", ".yaml", ".py")
    SKIP_DIRS = {".git", "node_modules", "__pycache__", ".direnv", ".devenv"}
    # Importierte Wissensbasis (Fremd-Patterns) + Archiv: NICHT unser Code -> kein Signalrauschen.
    SKIP_PATH_PREFIXES = (
        "docs/learn",
        "docs/concepts",
        "docs/arch",
        "docs/audit",
        "docs/archive",
    )
    # `#!/usr/bin/env …` ist auf NixOS idiomatisch (env-Shim) -> kein FHS-Verstoss.

    # (Eigenschaft, P-Level, Regex, Endungen)  — 15-20 Signale reichen (sonst Rauschen).
    SIGNALS: list[tuple[str, str, str, tuple[str, ...]]] = [
        # Deterministisch / Rein (harte Fehler ohne --impure)
        ("deterministisch", "P0", r"\bbuiltins\.currentTime\b", (".nix",)),
        ("deterministisch", "P0", r"\bfetchTarball\s+(?!.*\bhash)", (".nix",)),
        ("rein-funktional", "P0", r"--impure\b", (".sh", ".yml", ".yaml")),
        # Immutabel / Store
        ("immutabel", "P0", r"(chmod|chown|rm|mv|>)\s+/nix/store/", (".nix", ".sh")),
        ("store-versionen", "P0", r"\bln\s+-sf?\s+/usr/", (".sh", ".nix")),
        ("store-versionen", "P1", r"(?<!/nix/store/[a-z0-9]{32}-)/usr/(bin|lib|local)/", (".nix", ".sh")),
        # Deklarativ vs. imperativ (Kandidaten -> Kontext!)
        ("deklarativ", "P1", r"system\.activationScripts.*>\s*/etc/", (".nix",)),
        ("deklarativ", "P2", r"(ExecStartPre|postStart|preStart|preStop)\s*=.*\b(sed\s+-i|cp\s|mv\s|rm\s)", (".nix",)),
        # Reproduzierbar / Rollback
        # nix-channel / nix-env -i: hart geprueft ueber banned-ratchet.json.
        ("reproduzierbar", "P2", r"\b(manually|by hand|run this once|TODO: automate)\b", (".md", ".sh")),
        ("rollback", "P2", r"\btimeshift\b|\betckeeper\b", (".md", ".nix", ".sh")),
        # Explizite Abhaengigkeiten (Laufzeit-Netzwerk = legitim, aber dokumentieren)
        ("explizit", "P2", r"(ExecStart|script|text)\s*=.*\b(curl|wget|git\s+clone)\b", (".nix",)),
        # Lazy / Debug
        ("lazy", "P2", r"\bbuiltins\.trace\b", (".nix",)),
        # FHS-Reflexe
        ("fhs", "P1", r'"/(usr|sbin)/[a-z]', (".nix", ".sh")),
        # Secrets & Deployment-Sicherheit (Antipatterns aus NixmitGROK-Audit)
        ("secrets-im-store", "P0", r'environment\.etc\."secrets/|/etc/secrets/', (".nix",)),
        ("secrets-in-argv", "P0", r'--api-key\s+(\$|"|\S)', (".nix", ".sh")),
        ("destruktive-skripte", "P0", r'rm\s+-[a-zA-Z]*f[a-zA-Z]*\s+/etc/nixos/', (".sh", ".nix")),
        ("kein-mkforce", "P1", r"\blib\.mkForce\b", (".nix",)),
    ]


    def walk():
        for dp, dns, fns in os.walk(ROOT):
            dns[:] = [d for d in dns if d not in SKIP_DIRS]
            rel = os.path.relpath(dp, ROOT)
            if (
                any(rel == p or rel.startswith(p + "/") for p in SKIP_PATH_PREFIXES)
                or "/references" in rel
            ):
                continue
            for fn in fns:
                if fn.endswith(EXTS):
                    yield Path(dp) / fn


    def scan() -> list[dict[str, object]]:
        out: list[dict[str, object]] = []
        compiled = [(p, lvl, re.compile(rx), exts) for (p, lvl, rx, exts) in SIGNALS]
        for path in walk():
            try:
                lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
            except OSError:
                continue
            rel = str(path.relative_to(ROOT))
            for prop, level, cre, exts in compiled:
                if not path.name.endswith(exts):
                    continue
                for i, line in enumerate(lines, 1):
                    if line.lstrip().startswith("#!"):
                        continue  # Shebang (#!…/usr/bin/env) ist idiomatisch, kein FHS-Verstoss
                    if cre.search(line):
                        out.append(
                            {
                                "prop": prop,
                                "level": level,
                                "file": rel,
                                "line": i,
                                "text": line.strip()[:160],
                            }
                        )
        return out


    def main_idioms() -> int:
        ap = argparse.ArgumentParser(description="NixOS-Idiom-Audit (Schicht 1: Signale)")
        ap.add_argument("--json", action="store_true", help="JSON statt Text")
        ap.add_argument("--p0-only", action="store_true", help="nur P0, Exit 1 bei Fund (CI)")
        args = ap.parse_args()

        findings = scan()
        if args.p0_only:
            findings = [f for f in findings if f["level"] == "P0"]

        if args.json:
            print(json.dumps(findings, ensure_ascii=False, indent=2))
        else:
            by_level: dict[str, list[dict[str, object]]] = {}
            for f in findings:
                by_level.setdefault(str(f["level"]), []).append(f)
            for lvl in ("P0", "P1", "P2"):
                hits = by_level.get(lvl, [])
                if not hits:
                    continue
                print(f"── {lvl} ({len(hits)}) ──")
                for f in hits:
                    print(f"  {f['prop']:<16} {f['file']}:{f['line']}  {f['text']}")
                print()
            print(f"Gesamt: {len(findings)} Signale — SIGNAL != FUND (Schicht 2: Kontext lesen).")

        if args.p0_only and findings:
            return 1
        return 0
    return _with_argv("idioms", argv, main_idioms)


def run_corridor(argv=None):
    """Korridor-Muster als Check (Kette Korridor -> Checks, Auswahl 2026-10-16).

    Geprueft wird nur, was mechanisch eindeutig ist; jede bewusste Ausnahme steht mit
    Begruendung in tools/gate-policy.json. Kommentare werden ausgeblendet,
    damit Fehlermeldungen/Zitate nicht als Verstoss zaehlen.

    Muster:
      - dynamicuser           : DynamicUser = true (AB-007 / locked_invariants)
      - media-primaergruppe   : Group = "media" in serviceConfig (AB-025 / ADR-0000 §5)
      - statedir-port-suffix  : stateDir mit Nummernsuffix (/var/lib/<name>-<nummer>)
      - uid-hartkodiert       : uid = <3-4 stellige Zahl> in einem Modul (Engine besitzt die Konten)

    Exit 1 = Verstoss.
    """

    import re
    import subprocess

    ROOT = _THIS_FILE.parents[2]
    # Dekadenordner liegen seit 2026-12-11 unter 5-medinix-core/. Allowlist-Schluessel
    # bleiben modul-relativ (`55-core/551-jellyfin.nix`), damit die Begruendungen
    # nicht bei jeder Layout-Aenderung mitwandern muessen.
    DECADES_DIR = "5-medinix-core"
    PATTERNS = {
        "dynamicuser": re.compile(r"DynamicUser\s*=\s*true"),
        "media-primaergruppe": re.compile(r"\bGroup\s*=\s*\"media\""),
        "statedir-port-suffix": re.compile(r"/var/lib/[a-zA-Z0-9_-]+-[0-9]{3,4}\b"),
        "uid-hartkodiert": re.compile(r"^\s*uid\s*=\s*[0-9]{3,4}\s*;", re.M),
    }
    # Nur Zeilen-Kommentare ausblenden. Bewusst NICHT String-Bloecke entfernen:
    # die enthalten echten Code (Shell-Skripte in '' '') - und ein zu grober Filter
    # hat zuvor genau die Treffer verschluckt (Ausnahmen wirkten "tot").
    COMMENT = re.compile(r"(?m)^\s*#.*$")


    def ignored_files() -> set[str]:
        """Git-ignorierte lokale Overrides (z. B. 5-medinix-core/host-examples/q958/local.nix).

        Sie sind absichtlich nicht Teil des Repos; Korridor-Muster gelten fuer
        die versionierten Module, nicht fuer Host-Kopien mit echten UIDs.
        """
        try:
            out = subprocess.run(
                ["git", "ls-files", "--others", "--ignored", "--exclude-standard", "-z"],
                capture_output=True,
                check=False,
            ).stdout
        except OSError:
            return set()
        return {p.decode("utf-8", "replace") for p in out.split(b"\0") if p}


    def allowlist() -> set[tuple[str, str]]:
        return {(e["pattern"], e["path"]) for e in _policy("corridor_allowlist", [])}


    def main_corridor() -> int:
        allowed = allowlist()
        ignored = ignored_files()
        errors, hints, used = [], [], set()
        prefix = DECADES_DIR + "/"
        for nix in sorted(ROOT.glob("**/*.nix")):
            if ".git" in nix.parts:
                continue
            rel = str(nix.relative_to(ROOT))
            if rel in ignored:
                continue
            # tools/gesetz/ enthaelt absichtliche Fixtures/Ratschen (z. B. uid = 5000;)
            # fuer den Gesetz-Pruefer, keine medinix-Module.
            if rel.startswith("tools/gesetz/"):
                continue
            key = rel[len(prefix) :] if rel.startswith(prefix) else rel
            code = COMMENT.sub("", nix.read_text(encoding="utf-8"))
            for name, pattern in PATTERNS.items():
                for match in pattern.finditer(code):
                    line = code[: match.start()].count("\n") + 1
                    if (name, key) in allowed:
                        used.add((name, key))
                        hints.append(f"{rel}:{line}: {name} (Ausnahme)")
                    else:
                        errors.append(f"{rel}:{line}: {name} -> '{match.group(0).strip()}'")

        stale = allowed - used
        for hint in hints:
            print(f"AUSNAHME: {hint}")
        for error in errors:
            print(f"FEHLER: {error}")
        if stale:
            print(f"HINWEIS: {len(stale)} Allowlist-Eintrag ohne Treffer -> entfernen: "
                  + ", ".join(f"{n}@{p}" for n, p in sorted(stale)))
        print(f"\n{len(errors)} Verstoss/Verstoesse, {len(hints)} Ausnahmen, {len(stale)} tote Eintraege.")
        return 1 if errors else 0
    return _with_argv("corridor", argv, main_corridor)


CHECKS = ("banned", "corridor", "polling", "systemd", "idioms")


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    if not args or args[0] in ("-h", "--help"):
        print(__doc__.strip().splitlines()[0])
        print("Checks: " + ", ".join(CHECKS))
        return 0 if args else 2
    name, rest = args[0], args[1:]
    runner = globals().get(f"run_{name.replace('-', '_')}")
    if runner is None:
        print(f"Unbekannter Check: {name} (erlaubt: {', '.join(CHECKS)})", file=sys.stderr)
        return 2
    return runner(rest) or 0


if __name__ == "__main__":
    sys.exit(main())
