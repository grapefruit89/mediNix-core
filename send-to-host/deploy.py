#!/usr/bin/env -S python3 -B
"""send-to-host/deploy.py — Q958-Deployment von Nobara aus (Richtung: Nobara -> Q958).

Entwurf nach dem Grundsatz "keine Artefakte im Repo":
  * Build-Ausgabe (`result`), Sperrdatei und Closure-Export liegen ausschliesslich
    unter ``/tmp/medinix-send-to-host/`` (bzw. ``$XDG_RUNTIME_DIR/medinix-send-to-host``)
    und werden am Ende des Laufs entfernt.
  * Es wird keine Nix-Datei gestaged: der Build-Ausdruck geht als ``--expr`` an
    ``nix build``, nicht als Datei.
  * Im Repo wird nichts geschrieben, nichts verschoben, nichts geloescht.

Sicherheitsfunktionen aus der Vorlage (``Obsidian/Nix Drama/tools-q958``):
  * ``flock`` auf einer gemeinsamen Sperre (GUI und CLI teilen sie),
  * Argumentlisten statt Shell (kein ``shell=True``), Remote-Teile mit
    ``shlex.quote``,
  * Exit-Codes 0 = OK, 1 = Fehler, 2 = Sperre/Usage, 3 = degraded,
  * Status ist ausschliesslich lesend; "unbekannt" wird nie zu "in Ordnung".
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import shlex
import shutil
import subprocess
import sys
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HOST = os.environ.get("Q958_HOST", "")
if not HOST:
    raise SystemExit("Q958_HOST muss gesetzt sein")
PORT = os.environ.get("Q958_PORT", "22")
SSH_OPTS = (
    "-o",
    "BatchMode=yes",
    "-o",
    "LogLevel=ERROR",
    "-o",
    "ConnectTimeout=8",
    "-p",
    PORT,
)
SSH_TIMEOUT = 20.0
BUILD_TIMEOUT = 3600.0
TRANSFER_TIMEOUT = 1800.0
ACTIVATE_TIMEOUT = 600.0
DEADMAN_GRACE = 90

EXIT_OK = 0
EXIT_FAIL = 1
EXIT_USAGE_OR_BUSY = 2
EXIT_DEGRADED = 3

CORE_UNITS = (
    "caddy-media",
    "jellyfin",
    "sonarr",
    "radarr",
    "prowlarr",
    "sabnzbd",
    "blocky",
    "wireguard-wg-medinix",
    "nftables",
    "sshd",
)


# ── Ausfuehrung ─────────────────────────────────────────────────────────────
@dataclass(frozen=True)
class Result:
    returncode: int | None
    stdout: str = ""
    stderr: str = ""
    timed_out: bool = False

    @property
    def ok(self) -> bool:
        return not self.timed_out and self.returncode == 0

    def describe(self) -> str:
        if self.timed_out:
            return "Timeout"
        text = (self.stderr or self.stdout).strip()
        line = text.splitlines()[-1].strip() if text else ""
        if len(line) > 200:
            line = line[:197] + "..."
        if self.returncode is None:
            return f"kein Exit-Code: {line}" if line else "kein Exit-Code"
        return f"Exit {self.returncode}: {line}" if line else f"Exit {self.returncode}"


def run(argv, *, timeout=None, stdin_bytes=None, stdout_to=None) -> Result:
    """Fuehrt eine Argumentliste aus (kein ``shell=True``)."""
    try:
        completed = subprocess.run(
            [str(a) for a in argv],
            input=stdin_bytes,
            stdout=stdout_to if stdout_to is not None else subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return Result(None, timed_out=True)
    except FileNotFoundError as exc:
        return Result(127, "", f"{argv[0]}: {exc.strerror}")
    return Result(
        completed.returncode,
        "" if stdout_to is not None else (completed.stdout or b"").decode("utf-8", "replace"),
        (completed.stderr or b"").decode("utf-8", "replace"),
    )


def remote_command(argv) -> str:
    """Quotet eine Remote-Argumentliste fuer die eine ssh-Befehlsposition."""
    return " ".join(shlex.quote(str(a)) for a in argv)


def ssh_argv(remote) -> list[str]:
    return ["ssh", *SSH_OPTS, HOST, remote_command(remote)]


def ssh(remote, *, timeout=SSH_TIMEOUT, stdin_bytes=None) -> Result:
    return run(ssh_argv(remote), timeout=timeout, stdin_bytes=stdin_bytes)


# ── Sperre ──────────────────────────────────────────────────────────────────
class JobLock:
    """Gemeinsame Sperre fuer alle schreibenden Vorgaenge (GUI und CLI)."""

    def __init__(self, path: Path) -> None:
        self.path = path
        self._fd: int | None = None

    def __enter__(self) -> "JobLock":
        self.path.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(self.path, os.O_CREAT | os.O_RDWR, 0o600)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            os.close(fd)
            raise RuntimeError(
                f"Es laeuft bereits ein Vorgang (Sperre: {self.path})."
            ) from None
        os.ftruncate(fd, 0)
        os.write(fd, f"{os.getpid()}\n".encode())
        self._fd = fd
        return self

    def __exit__(self, *_exc) -> None:
        if self._fd is None:
            return
        try:
            fcntl.flock(self._fd, fcntl.LOCK_UN)
        finally:
            os.close(self._fd)
            self._fd = None


# ── Pfade ───────────────────────────────────────────────────────────────────
def runtime_dir() -> Path:
    base = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    return Path(base) / "medinix-send-to-host"


def build_expr(repo: Path) -> str:
    """Build-Ausdruck als String — es entsteht keine .nix-Datei im Repo."""
    path = json.dumps(str(repo))
    example = json.dumps(str(repo / "5-medinix-core/host-examples/q958/default.nix"))
    return f"""
let
  flake = builtins.getFlake {path};
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
in
(flake.inputs.nixpkgs.lib.nixosSystem {{
  system = "x86_64-linux";
  specialArgs = {{ inputs = {{ mediNix-core = flake; }}; }};
  modules = [
    {example}
    {{
      system.stateVersion = "26.05";
      nixpkgs.config.allowUnfreePredicate =
        p: builtins.elem (pkgs.lib.getName p) [ "unrar" ];
    }}
  ];
}}).config.system.build.toplevel
"""


# ── Preflight ───────────────────────────────────────────────────────────────
def preflight() -> list[str]:
    problems: list[str] = []
    if not (REPO / "flake.nix").is_file():
        problems.append(f"flake.nix fehlt: {REPO / 'flake.nix'}")
    example = REPO / "5-medinix-core/host-examples/q958"
    if not (example / "default.nix").is_file():
        problems.append(f"Beispiel fehlt: {example / 'default.nix'}")
    if not (example / "local.nix").is_file():
        problems.append(
            f"local.nix fehlt: {example / 'local.nix'} "
            "(aus local.nix.example kopieren und echte Host-Werte eintragen)"
        )
    for tool in ("nix", "nix-store", "ssh"):
        if shutil.which(tool) is None:
            problems.append(f"Programm nicht gefunden: {tool}")
    return problems


def git_hint() -> str | None:
    """Nur ein Hinweis: bauen darf man auch mit unruhigem Arbeitsbaum."""
    res = run(["git", "-C", str(REPO), "status", "--porcelain"], timeout=15)
    if not res.ok:
        return "git status nicht lesbar"
    lines = [ln for ln in res.stdout.splitlines() if ln.strip()]
    if not lines:
        return None
    return f"{len(lines)} ungetrackte/geaenderte Pfade (Build erlaubt, Herkunft beachten)"


# ── Build & Transfer ────────────────────────────────────────────────────────
def build(runtime: Path, *, emit=print) -> str:
    runtime.mkdir(parents=True, exist_ok=True)
    out_link = runtime / "result"
    if out_link.is_symlink() or out_link.exists():
        out_link.unlink()
    emit(f"[1/3] Build: 5-medinix-core/host-examples/q958 -> {out_link}")
    res = run(
        [
            "nix",
            "build",
            "--impure",
            "--expr",
            build_expr(REPO),
            "--out-link",
            str(out_link),
        ],
        timeout=BUILD_TIMEOUT,
    )
    if not res.ok:
        raise RuntimeError(f"Build fehlgeschlagen ({res.describe()})")
    toplevel = os.path.realpath(out_link)
    if not Path(toplevel, "bin", "switch-to-configuration").is_file():
        raise RuntimeError(f"Kein switch-to-configuration unter {toplevel}")
    emit(f"      toplevel: {toplevel}")
    return toplevel


def missing_paths(toplevel: str) -> list[str]:
    req = run(["nix-store", "-qR", toplevel], timeout=TRANSFER_TIMEOUT)
    if not req.ok:
        raise RuntimeError(f"nix-store -qR fehlgeschlagen ({req.describe()})")
    requisites = [ln for ln in req.stdout.splitlines() if ln.startswith("/nix/store/")]
    script = 'while read -r p; do [ -e "$p" ] || echo "$p"; done'
    # Trailing newline ist Pflicht: `while read` verwirft die letzte Zeile
    # ohne Zeilenende. `nix-store -qR` listet den Toplevel zuletzt — ohne
    # newline wurde genau er nie geprueft ("nichts fehlend") und die
    # Aktivierung scheiterte mit "Befehl nicht gefunden".
    payload = ("\n".join(requisites) + "\n").encode()
    res = ssh(["sh", "-c", script], stdin_bytes=payload)
    if not res.ok:
        raise RuntimeError(f"Store-Pruefung auf {HOST} fehlgeschlagen ({res.describe()})")
    return [ln for ln in res.stdout.splitlines() if ln.startswith("/nix/store/")]


def transfer(toplevel: str, runtime: Path, *, emit=print) -> int:
    missing = missing_paths(toplevel)
    if not missing:
        emit("[2/3] Transfer: nichts fehlend, Store ist aktuell")
        return 0
    emit(f"[2/3] Transfer: {len(missing)} fehlende Store-Pfade")
    nar = runtime / "closure.nar"
    with open(nar, "wb") as fh:
        res = run(
            ["nix-store", "--export", *missing], timeout=TRANSFER_TIMEOUT, stdout_to=fh
        )
    if not res.ok:
        raise RuntimeError(f"nix-store --export fehlgeschlagen ({res.describe()})")
    with open(nar, "rb") as fh:
        completed = subprocess.run(
            ssh_argv(["sudo", "-n", "nix-store", "--import"]),
            stdin=fh,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=TRANSFER_TIMEOUT,
            check=False,
        )
    if completed.returncode != 0:
        raise RuntimeError(
            "nix-store --import fehlgeschlagen: "
            + (completed.stderr or b"").decode("utf-8", "replace").strip()
        )
    size = nar.stat().st_size
    nar.unlink()
    emit(f"      {size} Bytes NAR uebertragen")
    return len(missing)


def set_profile(toplevel: str, step: str, *, emit=print) -> Result:
    """Setzt die System-Generation. `switch-to-configuration` allein tut das nicht.

    Genau wie `nixos-rebuild switch`: erst `nix-env --set`, dann aktivieren.
    Ohne diesen Schritt zeigt /nix/var/nix/profiles/system weiter auf die alte
    Generation und der Bootloader bekommt keinen Eintrag fuer den neuen Pfad.
    """
    emit(f"[{step}] Profil setzen: /nix/var/nix/profiles/system -> {toplevel}")
    return ssh(
        ["sudo", "-n", "nix-env", "-p", "/nix/var/nix/profiles/system", "--set", toplevel],
        timeout=ACTIVATE_TIMEOUT,
    )


def activate(toplevel: str, mode: str, step: str, *, emit=print) -> Result:
    emit(f"[{step}] Aktivierung: switch-to-configuration {mode}")
    return ssh(
        ["sudo", "-n", f"{toplevel}/bin/switch-to-configuration", mode],
        timeout=ACTIVATE_TIMEOUT,
    )


# ── Dead-Man (Ein-Schuss, kein Polling) ─────────────────────────────────────
# Warum ein Timer und kein Loop: wenn die Aktivierung das Netz kappt, kann
# KEIN Client mehr eingreifen. Nur der Host selbst kann sich zurueckrollen.
# Die Zuendschnur feuert genau einmal und wird bei Erfolg entschaerft; sie
# pollt nichts und laeuft nicht periodisch.
ROLLBACK_CMD = (
    "nix-env -p /nix/var/nix/profiles/system --rollback && "
    "/nix/var/nix/profiles/system/bin/switch-to-configuration boot"
)


def arm_deadman(grace: int, *, emit=print) -> Result:
    emit(f"[deadman] Zuendschnur {grace}s scharf: ohne Bestaetigung rollt der Host zurueck")
    return ssh(
        [
            "sudo",
            "-n",
            "systemd-run",
            f"--on-active={grace}",
            "--unit=nixos-autorevert",
            "--collect",
            "--property=Type=oneshot",
            "/bin/sh",
            "-c",
            ROLLBACK_CMD,
        ],
        timeout=SSH_TIMEOUT,
    )


def disarm_deadman(*, emit=print) -> Result:
    emit("[deadman] entschaerft (Aktivierung bestaetigt)")
    return ssh(["sudo", "-n", "systemctl", "stop", "nixos-autorevert.timer"], timeout=SSH_TIMEOUT)


def rollback(*, emit=print) -> int:
    emit("[rollback] eine Generation zurueck")
    res = ssh(
        ["sudo", "-n", "nix-env", "-p", "/nix/var/nix/profiles/system", "--rollback"],
        timeout=ACTIVATE_TIMEOUT,
    )
    if not res.ok:
        print(f"Rollback (Profil) fehlgeschlagen: {res.describe()}", file=sys.stderr)
        return EXIT_FAIL
    res = ssh(
        [
            "sudo",
            "-n",
            "/nix/var/nix/profiles/system/bin/switch-to-configuration",
            "boot",
        ],
        timeout=ACTIVATE_TIMEOUT,
    )
    if not res.ok:
        print(f"Rollback (Aktivierung) fehlgeschlagen: {res.describe()}", file=sys.stderr)
        return EXIT_FAIL
    emit("[rollback] Bootloader zeigt wieder auf die vorherige Generation")
    return EXIT_OK


# ── Health ──────────────────────────────────────────────────────────────────
def health(*, emit=print) -> bool:
    state = ssh(["systemctl", "is-system-running"])
    status = (state.stdout or state.stderr).strip()
    emit(f"  System:  {status or '?'}")
    units_ok = True
    for unit in CORE_UNITS:
        load = ssh(["systemctl", "show", "-p", "LoadState", "--value", unit]).stdout.strip()
        if load == "not-found":
            # Bewusst nicht aktiviert (z. B. radarr/prowlarr in local.nix) - kein Fehler.
            emit(f"  {unit:<24} nicht aktiviert (keine Unit)")
            continue
        res = ssh(["systemctl", "is-active", unit])
        active = res.stdout.strip() or "?"
        if active != "active":
            units_ok = False
        emit(f"  {unit:<24} {active}")
    failed = ssh(["systemctl", "--failed", "--no-legend", "--plain"])
    failed_lines = [ln.strip() for ln in failed.stdout.splitlines() if ln.strip()]
    if failed_lines:
        units_ok = False
        emit(f"  Failed Units: {len(failed_lines)}")
        for line in failed_lines[:10]:
            emit(f"    {line}")
    wg = ssh(["sudo", "-n", "wg", "show", "interfaces"])
    interfaces = wg.stdout.split()
    if interfaces:
        hs = ssh(["sudo", "-n", "wg", "show", "all", "latest-handshakes"])
        stamps = [
            int(parts[2])
            for parts in (ln.split() for ln in hs.stdout.splitlines())
            if len(parts) >= 3 and parts[2].isdigit()
        ]
        stamp = max(stamps) if stamps and max(stamps) else None
        age = (
            f"{int(datetime.now().timestamp() - stamp)} s"
            if stamp
            else "nie"
        )
        emit(f"  WireGuard: {', '.join(interfaces)}, Handshake vor {age}")
    else:
        emit("  WireGuard: keine Schnittstelle")
        units_ok = False
    return status == "running" and units_ok


# ── Status (9 Read-Only-Proben) ─────────────────────────────────────────────
PROBES = (
    ("hostname", ("hostname",)),
    ("system", ("systemctl", "is-system-running")),
    ("current_system", ("readlink", "-f", "/run/current-system")),
    ("generation", ("readlink", "-f", "/nix/var/nix/profiles/system")),
    ("failed_units", ("systemctl", "--failed", "--no-legend", "--plain")),
    ("secrets", ("sudo", "-n", "ls", "-1", "/var/lib/medinix/secrets")),
    ("wireguard", ("sudo", "-n", "wg", "show", "interfaces")),
    ("handshakes", ("sudo", "-n", "wg", "show", "all", "latest-handshakes")),
    ("disk", ("df", "-P", "/")),
)


def status(as_json: bool) -> int:
    data: dict[str, object] = {}
    reachable = True
    for name, argv in PROBES:
        res = ssh(argv)
        if not res.ok:
            if name == "hostname":
                reachable = False
                if as_json:
                    print(json.dumps({"host": HOST, "reachable": False}, indent=2))
                else:
                    print(f"Q958 — {HOST}\n  SSH:        nicht erreichbar ({res.describe()})")
                return EXIT_FAIL
            data[name] = None
            continue
        out = res.stdout.strip()
        if name == "failed_units":
            data[name] = [ln.strip() for ln in out.splitlines() if ln.strip()]
        elif name == "secrets":
            data[name] = sorted(
                Path(ln.strip()).name[: -len(".encrypted")]
                for ln in out.splitlines()
                if ln.strip().endswith(".encrypted")
            )
        elif name == "wireguard":
            data[name] = out.split()
        elif name == "handshakes":
            stamps = [
                int(parts[2])
                for parts in (ln.split() for ln in out.splitlines())
                if len(parts) >= 3 and parts[2].isdigit()
            ]
            data[name] = max(stamps) if stamps and max(stamps) else None
        elif name == "disk":
            lines = [ln for ln in out.splitlines() if ln.strip()]
            parts = lines[-1].split() if len(lines) >= 2 else []
            data[name] = (
                {"capacity": parts[4], "available": parts[3], "mount": parts[5]}
                if len(parts) >= 6
                else None
            )
        else:
            data[name] = out

    healthy = (
        data.get("system") == "running" and not (data.get("failed_units") or [])
    )
    if as_json:
        print(
            json.dumps(
                {"host": HOST, "reachable": True, "healthy": healthy, "data": data},
                indent=2,
                ensure_ascii=False,
            )
        )
    else:
        print(f"Q958 — {HOST}")
        print(f"  SSH:        erreichbar")
        print(f"  Hostname:   {data.get('hostname', '?')}")
        print(f"  System:     {data.get('system', '?')}")
        print(f"  Systempfad: {data.get('current_system', '?')}")
        print(f"  Boot-Gen:   {data.get('generation', '?')}")
        failed = data.get("failed_units") or []
        print(f"  Failed:     {len(failed)}")
        for unit in failed:
            print(f"              {unit}")
        secrets = data.get("secrets") or []
        print(f"  Secrets:    {len(secrets)} ({', '.join(secrets) if secrets else 'keine'})")
        interfaces = data.get("wireguard") or []
        stamp = data.get("handshakes")
        if interfaces:
            age = f"{int(datetime.now().timestamp() - stamp)} s" if stamp else "nie"
            print(f"  WireGuard:  {', '.join(interfaces)}, Handshake vor {age}")
        else:
            print("  WireGuard:  keine Schnittstelle")
        disk = data.get("disk") or {}
        if disk:
            print(
                f"  Disk {disk.get('mount', '/')}:   "
                f"{disk.get('capacity', '?')} belegt, {disk.get('available', '?')} frei"
            )
        if not healthy:
            print("  BEFUND:     System nicht gesund (degraded oder failed units)")
    return EXIT_OK if healthy else EXIT_DEGRADED


# ── Ablauf ──────────────────────────────────────────────────────────────────
def deploy(mode: str, *, yes: bool, grace: int = DEADMAN_GRACE) -> int:
    problems = preflight()
    if problems:
        print("Vorpruefung fehlgeschlagen:", file=sys.stderr)
        for problem in problems:
            print(f"  - {problem}", file=sys.stderr)
        return EXIT_FAIL
    hint = git_hint()
    if hint:
        print(f"Hinweis: Arbeitsbaum nicht sauber — {hint}")

    if mode == "switch" and not yes:
        if not sys.stdin.isatty():
            print(
                "switch braucht ausdrueckliche Bestaetigung: --yes oder ein Terminal.",
                file=sys.stderr,
            )
            return EXIT_USAGE_OR_BUSY
        answer = input("Bootloader-Eintrag wirklich schreiben? [ja/NEIN] ").strip().lower()
        if answer not in {"ja", "j", "yes", "y"}:
            print("Abgebrochen, nichts veraendert.")
            return EXIT_OK

    runtime = runtime_dir()
    try:
        with JobLock(runtime / "deploy.lock"):
            toplevel = build(runtime)
            transfer(toplevel, runtime)
            total = 4 if mode == "switch" else 3
            armed = False
            if mode == "switch":
                if grace > 0:
                    dm = arm_deadman(grace)
                    if not dm.ok:
                        print(
                            f"Dead-Man nicht scharf zu bekommen: {dm.describe()}",
                            file=sys.stderr,
                        )
                        print("Switch abgebrochen, nichts veraendert.", file=sys.stderr)
                        return EXIT_FAIL
                    armed = True
                profile = set_profile(toplevel, f"3/{total}")
                if not profile.ok:
                    print(f"Profil setzen fehlgeschlagen: {profile.describe()}", file=sys.stderr)
                    if armed:
                        print("Dead-Man rollt in wenigen Minuten zurueck.", file=sys.stderr)
                    return EXIT_FAIL
            result = activate(toplevel, mode, f"{total}/{total}")
            output = (result.stderr or result.stdout).strip()
            if output:
                for line in output.splitlines():
                    print(f"      {line}")
            if not result.ok:
                print(f"Aktivierung fehlgeschlagen: {result.describe()}", file=sys.stderr)
                return EXIT_FAIL
            if mode == "dry-activate":
                print("Vorschau abgeschlossen, nichts aktiviert.")
                return EXIT_OK

            # SSH-Selbsttest VOR dem Entschaerfen: der einzige Beweis, dass
            # der neue Zustand den Zugang nicht gekappt hat.
            if mode == "switch":
                probe = ssh(["true"], timeout=10)
                if not probe.ok:
                    print(
                        "SSH antwortet nach der Aktivierung nicht. "
                        f"Dead-Man bleibt scharf und rollt in <= {grace}s zurueck.",
                        file=sys.stderr,
                    )
                    return EXIT_FAIL

            print("Aktivierung OK. Health-Check:")
            healthy = health()
            if armed:
                if healthy:
                    if not disarm_deadman().ok:
                        print("Warnung: Dead-Man liess sich nicht entschaerfen.", file=sys.stderr)
                else:
                    print("Health rot — Dead-Man bleibt scharf und rollt zurueck.", file=sys.stderr)
        return EXIT_OK if healthy else EXIT_DEGRADED
    except RuntimeError as exc:
        print(f"Fehler: {exc}", file=sys.stderr)
        return EXIT_FAIL
    finally:
        shutil.rmtree(runtime, ignore_errors=True)


def main(argv=None) -> int:
    global HOST
    parser = argparse.ArgumentParser(
        prog="deploy.py",
        description="Q958-Deployment von Nobara aus (Build lokal, Transfer, Aktivierung).",
    )
    parser.add_argument("--host", help=f"SSH-Ziel (Default: {HOST})")
    sub = parser.add_subparsers(dest="command", required=True)

    p_status = sub.add_parser("status", help="9 Read-Only-Proben vom Q958")
    p_status.add_argument("--json", action="store_true", help="JSON ausgeben")

    sub.add_parser("dry-activate", help="Bauen, transferieren, Vorschau (nichts umschalten)")
    sub.add_parser("test", help="Im RAM aktivieren, Boot-Generation bleibt")
    p_switch = sub.add_parser("switch", help="Aktivieren und Bootloader-Eintrag schreiben")
    p_switch.add_argument("--yes", action="store_true", help="Bestaetigung ohne Rueckfrage")
    p_switch.add_argument(
        "--grace",
        type=int,
        default=DEADMAN_GRACE,
        help=f"Dead-Man-Fenster in Sekunden (Default {DEADMAN_GRACE}, 0 = aus)",
    )
    sub.add_parser("rollback", help="Eine Generation zurueckrollen (Profil + Bootloader)")

    args = parser.parse_args(argv)
    if getattr(args, "host", None):
        HOST = args.host

    try:
        if args.command == "status":
            return status(args.json)
        if args.command == "rollback":
            return rollback()
        return deploy(
            args.command,
            yes=getattr(args, "yes", False),
            grace=getattr(args, "grace", DEADMAN_GRACE),
        )
    except RuntimeError as exc:
        print(str(exc), file=sys.stderr)
        return EXIT_USAGE_OR_BUSY


if __name__ == "__main__":
    raise SystemExit(main())
