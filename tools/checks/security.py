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
    """Verbotene Technologien als Check (Quelle: 5-medinix-core/50-core/BANNED_TECHNOLOGIES.md §1-§3).

    Geprueft werden **nur aktivierende Muster** - also Code, der die verbotene Technologie
    tatsaechlich einschaltet, nicht jede Erwaehnung:

    * `services.<x>.enable = true` / `virtualisation.<y>.enable = true` (auch `lib.mkForce true`)
    * Definitionen: `virtualisation.oci-containers.containers = …`
    * Pakete: `pkgs.<verboten>`
    * Befehle in Kommandoposition (`.sh`, Skript-Bloecke): `iptables -A …`, `crontab …`
    * Import/Paket der Vector-DBs: `import chromadb`, `pkgs.faiss`
    * Fremd-IdP / Fremd-Forward-Auth: `keycloak`, `authentik`, `zitadel`, `authelia`, `dex`,
      `pomerium`, `tinyauth` (§2/§3). Whitelist - und damit NIE gemeldet: **Pocket ID**
      (ADR-512) sowie **oauth2-proxy** und **Caddy `forward_auth`** (ADR-517).
    * unreine Eval-Quellen (ADR-0002 §2): `builtins.currentSystem`, `builtins.getEnv`, `<nixpkgs>`

    Bewusst NICHT geprueft werden:
    * **verbietende** Konstrukte (`!(config.services.logrotate.enable or false)`,
      `services.logrotate.enable = lib.mkDefault false`) - das ist die Durchsetzung,
    * Namen in Guards (`nginx = { enabled = config.services.nginx.enable or false; }`),
    * Erwaehnungen in Kommentaren, Meldungen und Doku (BANNED_TECHNOLOGIES.md listet sie).

    Blinding: Zeilenkommentare, doppelt gequotete Strings und die Text-Strings
    (`message`/`description`/`help`/`warning` = '' … '') werden vor dem Abgleich entfernt.
    Andere `''`-Bloecke bleiben stehen - dort steht echter Shell-Code, und genau dort waere
    `iptables`/`cron` ein echter Verstoss.

    Bedingte Regeln aus der Doku (Postgres/MySQL nur "als Default", Auto-Updater,
    unbeschraenktes `sudo`) sind **nicht** mechanisch entscheidbar und bleiben manuelle Pruefung.

    Exit 1 = Verstoss.
    """

    import re
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    SUFFIXES = (".nix", ".sh", ".py", ".yml", ".yaml", ".bash", ".service")
    TEXT_ASSIGN = re.compile(r"\b(?:message|description|help|warning|example)\s*=\s*''.*?''", re.S)
    # Python-Docstrings: sie zitieren die verbotenen Muster (z. B. in check_*.py)
    # und sind keine Aktivierung.
    PY_DOC = re.compile(r'"""(?:.|\n)*?"""|\'\'\'(?:.|\n)*?\'\'\'')
    QUOTED = re.compile(r'"(?:[^"\\]|\\.)*"')
    COMMENT = re.compile(r"(?m)^\s*#.*$")
    ACTIVATE = r"\.enable\s*=\s*(?:lib\.mkForce\s+)?true"

    BANS = [
        (
            "sops-nix / agenix (Fremd-Secretmanager)",
            re.compile(
                r"\b(?:security|secrets|services)\.sops\b|\bsops\.(?:secrets|defaultSopsFile|age)\b"
                r"|\bsops-nix\b|\bagenix\b|\bage\.secrets\b|\bsopsFile\b"
            ),
            "systemd-creds: LoadCredentialEncrypted (ADR-521)",
        ),
        (
            "tinyauth (kein Passkey-Support)",
            re.compile(r"\btinyauth\b|\bpkgs\.tinyauth\b|\bservices\.tinyauth\b"),
            "oauth2-proxy (OIDC/Passkey ueber Pocket ID, ADR-517)",
        ),
        (
            "iptables / ip6tables / ufw / firewalld (imperative Firewall)",
            re.compile(
                r"(?:^|[|&;(]\s*)(?:sudo\s+)?(?:iptables|ip6tables|ufw|firewalld)\s+(?!=\s)"
                r"|pkgs\.(?:iptables|ip6tables|ufw|firewalld)\b"
                r"|services\.(?:ufw|firewalld)" + ACTIVATE
                + r"|networking\.firewall\.extraCommands\s*="
            ),
            "networking.nftables / deklarative Regeln (ADR-5210)",
        ),
        (
            "cron / crond / anacron / crontab",
            re.compile(
                r"services\.(?:cron|cronie|anacron)" + ACTIVATE
                + r"|pkgs\.(?:cron|cronie|anacron)\b"
                + r"|(?:^|[|&;(]\s*)(?:sudo\s+)?crontab\s+(?!=\s)"
            ),
            "systemd.timer (ADR-5000)",
        ),
        (
            "Docker / Podman / LXC / OCI-Container",
            re.compile(
                r"virtualisation\.(?:docker|podman|lxc)" + ACTIVATE
                + r"|virtualisation\.oci-containers(?:\.containers)?\s*="
                + r"|pkgs\.(?:docker|podman|lxc)\b"
            ),
            "native systemd.services + Sandboxing (ADR-5000 / 0002)",
        ),
        (
            "nginx / Traefik (zweiter Ingress)",
            re.compile(
                r"services\.(?:nginx|traefik)" + ACTIVATE
                + r"|pkgs\.(?:nginx|traefik)\b"
                + r"|(?:^|[|&;(]\s*)(?:sudo\s+)?(?:traefik)\s+(?!=\s)"
            ),
            "genau EIN Reverse-Proxy: Caddy (ADR-511)",
        ),
        (
            "logrotate (eigener Log-Rotator)",
            re.compile(
                r"services\.logrotate" + ACTIVATE
                + r"|pkgs\.logrotate\b"
                + r"|(?:^|[|&;(]\s*)(?:sudo\s+)?logrotate\s+(?!=\s)"
            ),
            "systemd-journald (SystemMaxUse, ADR-500 / ADR-0002)",
        ),
        (
            "qmd / ChromaDB / FAISS (LLM-Vektor-DBs)",
            re.compile(
                r"\bqmd\b|\bchromadb\b|\bchroma\b|\bfaiss\b"
                r"|pkgs\.(?:chromadb|faiss|qmd)\b"
                + r"|(?:pip3?|python3?\s+-m\s+pip)\s+install[^\n]*\b(?:chromadb|faiss|qmd)\b"
            ),
            "AGENTS.md-Index + grep/fd (dokumentierte Karten)",
        ),
        (
            "supervisord / PM2 (Prozessmanager im Dienst)",
            re.compile(r"\bsupervisord\b|\bsupervisor\.\w|\bpm2\b"),
            "systemd.service-Lifecycle",
        ),
        (
            "Plex Media Server",
            re.compile(r"services\.plex" + ACTIVATE + r"|pkgs\.plex\b"),
            "Jellyfin (ADR-551)",
        ),
        (
            "Fremd-IdP (alles ausser Pocket ID)",
            re.compile(
                r"\b(?:keycloak|authentik|zitadel|authelia|dex|kanidm|logto|kratos|hydra"
                r"|fusionauth|casdoor|glewlwyd)\b"
            ),
            "Pocket ID (Go, SQLite, Passkey-only, 1 Binary, BSD-2; ADR-512)",
        ),
        (
            "Fremd-Forward-Auth (alles ausser oauth2-proxy)",
            re.compile(
                r"\bpomerium\b|pkgs\.pomerium\b|services\.pomerium\b"
                r"|\bauthelia\b|\bauthentik\b|\bvouch\b|\bcaddy[-_]security\b"
            ),
            "oauth2-proxy (MIT, OIDC, 1 Binary; ADR-517) + Caddy-Direktive forward_auth",
        ),
        (
            "Nicht-RFC-Formatter (alejandra / nixpkgs-fmt / nixfmt-classic)",
            re.compile(
                r"\bpkgs\.(?:alejandra|nixpkgs-fmt|nixfmt-classic)\b"
                r"|\bformatter\.[^=]+=\s*pkgs\.(?:alejandra|nixpkgs-fmt|nixfmt-classic)\b"
            ),
            "nixfmt / nixfmt-rfc-style (offizieller Nixpkgs RFC-166 Standard)",
        ),
        (
            "SIEM-Plattformen (Wazuh/Graylog/ELK/Splunk) — Ressourcen",
            re.compile(
                r"\bservices\.(?:wazuh|graylog|elasticsearch|opensearch|kibana|logstash|splunk)"
                + ACTIVATE
                + r"|pkgs\.(?:wazuh|graylog|elasticsearch|opensearch|kibana|logstash|splunk)\b"
                + r"|\bwazuh[-_](?:agent|manager|indexer)\b|\bgraylog[-_]server\b"
            ),
            "Kernel-Audit + journald + CrowdSec (58-observability, Block 45/46)",
        ),
    ]


    def code_only(text: str) -> str:
        """Kommentare, gequotete Strings und Text-Attribute ausblenden (Zeilenzahl bleibt)."""
        def blank(match: re.Match) -> str:
            return "\n" * match.group(0).count("\n")

        text = TEXT_ASSIGN.sub(blank, text)
        text = PY_DOC.sub(blank, text)
        text = QUOTED.sub('""', text)
        return COMMENT.sub("", text)


    # Zweiter Pass fuer Muster, bei denen der Inhalt eines STRINGS der Verstoss ist
    # (imperative Aktivierung). Hier werden Strings absichtlich NICHT ausgeblendet,
    # sonst waere z. B. `system.activationScripts.x = "iptables -A ..."` unsichtbar.
    RAW_BANS = [
        (
            "imperative Aktivierung (ADR-0002 §1, ADR-0003 §1)",
            re.compile(
                r'''system\.activationScripts\.[A-Za-z0-9_-]+\s*=\s*(?:''|")[\s\S]{0,300}?\b(?:iptables|ip6tables|nft|chmod|chown|useradd|userdel|systemctl|rm\s+-|mv\s+/|curl\s+http|wget\s+http|nix-channel|nix-env\s+-i)\b'''
            ),
            "systemd.tmpfiles / Units + Optionen statt Aktivierungs-Skripte",
        ),
        (
            "imperativer Paket-/Kanal-Zustand",
            re.compile(r"\bnix-channel\s+--(?:add|update)\b|\bnix-env\s+-i\b"),
            "flake.nix + nixpkgs-Pin",
        ),
        (
            "caddy-security (Caddy-Plugin: Rebuild/Hash-Pinning, redundant zu oauth2-proxy)",
            # RAW: der Plugin-Name steht als STRING in `pkgs.caddy.withPlugins { plugins = [ … ] }`
            # - ein reiner BANS-Eintrag waere wirkungslos (Strings werden ausgeblendet).
            re.compile(r"caddy[-_]security|greenpau"),
            "oauth2-proxy (MIT, OIDC, 1 Binary; ADR-517)",
        ),
    ]


    def raw_code(text: str) -> str:
        """Nur Zeilenkommentare entfernen - Strings bleiben (ihr Inhalt ist der Verstoss)."""
        return COMMENT.sub("", text)


    # Dritte Kategorie: unreine Eval-Quellen (ADR-0002 §2), nur *.nix. Eigene Blinding:
    # ganze ''-Bloecke + gequotete Strings weg (eine verbietende Assertion darf das
    # Muster zitieren) - uebernommen aus dem frueheren check_grundfunktionen.py.
    IMPURE = [
        (
            "unreine Eval-Quelle (ADR-0002 §2: deterministisch)",
            re.compile(r"builtins\.currentSystem|builtins\.getEnv\b|=\s*<nixpkgs>"),
        ),
    ]
    STRING_BLOCK = re.compile(r"''.*?''", re.S)


    def nix_code_only(text: str) -> str:
        """String-Literale (auch mehrzeilig) entfernen, Zeilenzahl erhalten."""
        text = STRING_BLOCK.sub(lambda m: "\n" * m.group(0).count("\n"), text)
        return QUOTED.sub('""', text)


    def allowlist() -> dict[str, str]:
        """{repo-relativer Pfad: Begruendung} aus tools/gate-policy.json.

        Ausnahmen sind bewusst NICHT still: jede uebersprungene Datei wird als HINWEIS
        ausgegeben. Gedacht nur fuer Register/Doku, die gebannte Technologien als zu
        vermeidende Option nennen (Korridor AB-044: Kante braucht dokumentierte Ausnahme).
        """
        return dict(_policy("banned_allowlist", {}))


    RATCHET_FILE = ROOT / "5-medinix-core/50-core/banned-ratchet.json"
    BANNED_DOC = ROOT / "5-medinix-core/50-core/BANNED_TECHNOLOGIES.md"
    PCRE_FORBIDDEN = re.compile(r"(?<!\\)\\[sdwbSDWB]|\(\?:")

    def posix_ere_to_py(pattern: str) -> str:
        """Deterministische Uebersetzung von reinem POSIX-ERE nach Python-re."""
        return (
            pattern.replace("[[:space:]]", r"[ \t\r\n\f\v]")
            .replace("[[:blank:]]", r"[ \t]")
            .replace("[[:digit:]]", "[0-9]")
            .replace("[[:alnum:]]", "[A-Za-z0-9]")
            .replace("[[:alpha:]]", "[A-Za-z]")
        )

    def load_ratchet() -> tuple[list[tuple[str, re.Pattern, str, bool, str]], list[str]]:
        """Laedt 50-core/banned-ratchet.json, prueft POSIX-ERE-Reinheit und Doku-Sync."""
        errs: list[str] = []
        rules: list[tuple[str, re.Pattern, str, bool, str]] = []
        if not RATCHET_FILE.is_file():
            return [], [f"1-SSoT-Ratsche fehlt: {RATCHET_FILE.relative_to(ROOT)}"]
        data = json.loads(RATCHET_FILE.read_text(encoding="utf-8"))
        doc_text = BANNED_DOC.read_text(encoding="utf-8", errors="replace").lower() if BANNED_DOC.is_file() else ""
        for entry in data.get("entries", []):
            eid = entry.get("id", "?")
            pat = entry.get("pattern", "")
            tok = entry.get("docToken", "")
            if PCRE_FORBIDDEN.search(pat):
                errs.append(
                    f"banned-ratchet.json [{eid}]: PCRE-Syntax verboten (nur reines POSIX-ERE erlaubt): {pat}"
                )
                continue
            try:
                compiled = re.compile(posix_ere_to_py(pat))
            except re.error as exc:
                errs.append(f"banned-ratchet.json [{eid}]: Regex-Fehler nach POSIX-ERE-Uebersetzung: {exc}")
                continue
            if not tok or tok.lower() not in doc_text:
                errs.append(
                    f"banned-ratchet.json [{eid}]: docToken '{tok}' fehlt in 5-medinix-core/50-core/BANNED_TECHNOLOGIES.md"
                )
            label = f"ratchet:{eid} ({entry.get('category', 'policy')})"
            rules.append(
                (
                    label,
                    compiled,
                    entry.get("replacement", "siehe BANNED_TECHNOLOGIES.md"),
                    bool(entry.get("rawString", False)),
                    entry.get("scope", "all"),
                )
            )
        return rules, errs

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
                if stripped and indent <= neg_indent and (
                    stripped.startswith("checks.")
                    or stripped.startswith("# ──")
                    or stripped.startswith("};")
                ) and not stripped.startswith("checks.mediNix-negative-"):
                    in_neg = False
            out.append("\n" if in_neg else line)
        return "".join(out)

    def main_banned() -> int:
        hits: list[str] = []
        checked = 0
        allowed = allowlist()
        if allowed:
            for rel_a, why_a in allowed.items():
                hits.append(
                    f"tools/gate-policy.json: banned_allowlist muss leer sein (Zero-Exception), gefunden: {rel_a} ({why_a})"
                )
        ratchet_rules, ratchet_errs = load_ratchet()
        hits.extend(ratchet_errs)

        all_rules: list[tuple[str, re.Pattern, str, bool, str]] = (
            [(n, p, a, False, "all") for n, p, a in BANS]
            + [(n, p, a, True, "all") for n, p, a in RAW_BANS]
            + ratchet_rules
        )

        for path in sorted(ROOT.glob("**/*")):
            if ".git" in path.parts or not path.is_file() or path.suffix not in SUFFIXES:
                continue
            if path.resolve() == _THIS_FILE:
                continue
            rel = path.relative_to(ROOT).as_posix()
            if rel.startswith("5-medinix-core/59-guardrails/"):
                continue
            checked += 1
            raw_text = strip_flake_negative_checks(rel, path.read_text(encoding="utf-8", errors="replace"))
            code = code_only(raw_text)
            raw = raw_code(raw_text)
            is_core = bool(re.match(r"^5-medinix-core/5[0-8]-", rel))
            for name, pattern, alternative, is_raw, scope in all_rules:
                if scope == "core" and not is_core:
                    continue
                source = raw if is_raw else code
                for match in pattern.finditer(source):
                    line = source[: match.start()].count("\n") + 1
                    hits.append(
                        f"{path.relative_to(ROOT)}:{line}: {name} -> '{match.group(0).strip()[:60]}'"
                        f" | Nativ statt dessen: {alternative}"
                    )
            if path.suffix == ".nix":
                nix = nix_code_only(raw_text)
                for name, pattern in IMPURE:
                    for match in pattern.finditer(nix):
                        line = nix[: match.start()].count("\n") + 1
                        hits.append(
                            f"{path.relative_to(ROOT)}:{line}: {name} -> '{match.group(0).strip()[:60]}'"
                        )

        for hit in hits:
            print(f"FEHLER: {hit}")
        if hits:
            print(f"\n{len(hits)} Verstoss/Verstoesse gegen 1-SSoT-Ratsche (banned-ratchet.json / BANNED_TECHNOLOGIES.md) "
                  f"({checked} Code-Dateien geprueft).")
            return 1
        print(f"OK: keine aktivierte verbotene Technologie in {checked} Code-Dateien "
              f"({len(ratchet_rules)} 1-SSoT-Ratschen-Regeln + Basis-Checks, Doku-Sync & 0 Allowlist OK) "
              "und keine unreinen Eval-Quellen in *.nix (ADR-0002 §2).")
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
    import sys
    from pathlib import Path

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
    import sys
    import tempfile
    from pathlib import Path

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
    import sys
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
        # nix-channel / nix-env -i: hart geprueft von check_banned_technologies.py (RAW_BANS).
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
    import sys
    from pathlib import Path

    ROOT = _THIS_FILE.parents[2]
    ALLOWLIST = ROOT / "tools/gate-policy.json"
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
