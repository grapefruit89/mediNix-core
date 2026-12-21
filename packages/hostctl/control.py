"""Desktop-entry installer and thin launcher for medinix-hostctl."""

import os
import shutil
import subprocess
import sys
from pathlib import Path

from .common import EXIT_ERR, EXIT_OK, emit

USB_LABEL = "USB-Installer (bauen / flashen / WLAN / Token)"
ONBOARD_LABEL = "Host-Onboarding (Inventar + Secrets)"

ACTIONS = (
    ("deploy status", ("deploy", "status")),
    ("deploy dry-activate", ("deploy", "dry-activate")),
    ("deploy safe-switch", ("deploy", "safe-switch")),
    ("secrets list", ("secrets", "list")),
    ("diag uid-check", ("diag", "uid-check")),
    ("diag security-audit", ("diag", "security-audit")),
    (ONBOARD_LABEL, None),
    (USB_LABEL, None),
)


def _pick(prompt, choices):
    gui = bool(os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY"))
    if gui and shutil.which("kdialog"):
        pairs = [x for i, (key, _label) in enumerate(choices) for x in (str(i), key)]
        proc = subprocess.run(
            ["kdialog", "--title", prompt, "--menu", prompt, *pairs],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            return None
        try:
            return choices[int(proc.stdout.strip())][0]
        except (ValueError, IndexError):
            return None
    if shutil.which("gum"):
        proc = subprocess.run(
            ["gum", "choose", "--header", prompt, *[key for key, _ in choices]],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            return None
        return proc.stdout.strip() or None
    print(prompt)
    for idx, (key, _label) in enumerate(choices, 1):
        print(f"  {idx}) {key}")
    try:
        return choices[int(input("Auswahl: ").strip()) - 1][0]
    except (EOFError, ValueError, IndexError, KeyboardInterrupt):
        return None


def run_control(manifest: dict, args) -> int:
    as_json = bool(getattr(args, "json", False))
    action = getattr(args, "action", None)
    if action == "install-desktop":
        base = os.environ.get("XDG_DATA_HOME") or os.path.join(
            os.environ.get("HOME", str(Path.home())), ".local", "share"
        )
        path = Path(base) / "applications" / "medinix-control.desktop"
        path.parent.mkdir(parents=True, exist_ok=True)
        exec_bin = os.environ.get("MEDINIX_HOSTCTL_CONTROL_BIN") or sys.argv[0]
        path.write_text(
            "[Desktop Entry]\n"
            "Type=Application\n"
            "Name=mediNix Control\n"
            f"Exec={exec_bin}\n"
            "Terminal=false\n"
            "Categories=System;\n",
            encoding="utf-8",
        )
        emit({"path": str(path), "exec": exec_bin, "status": "INSTALLED"}, as_json=as_json)
        return EXIT_OK

    hosts = sorted(manifest.get("hosts", {}).keys())
    if not hosts:
        emit({"error": "Keine Hosts im Manifest", "code": EXIT_ERR}, as_json=as_json)
        return EXIT_ERR
    label = _pick("Aktion auswaehlen", [(name, name) for name, _ in ACTIONS])
    if label is None:
        return EXIT_OK
    if label == ONBOARD_LABEL:
        return subprocess.run(
            [sys.executable, "-m", "hostctl", "onboard"],
            check=False,
        ).returncode
    if label == USB_LABEL:
        verb = _pick(
            "USB-Aktion auswaehlen",
            [(a, a) for a in ("list", "build", "flash", "wifi", "token", "authorized-keys")],
        )
        if verb is None:
            return EXIT_OK
        return subprocess.run(
            [sys.executable, "-m", "hostctl", "usb", verb],
            check=False,
        ).returncode
    host = _pick("Host auswaehlen", [(h, h) for h in hosts])
    if host is None:
        return EXIT_OK
    group, verb = dict(ACTIONS)[label]
    return subprocess.run(
        [sys.executable, "-m", "hostctl", group, host, verb],
        check=False,
    ).returncode
