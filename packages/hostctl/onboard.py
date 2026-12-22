"""Workstation onboarding TUI for inventory.json and sealed host secrets.

Secrets are never written to the inventory, the Nix store, Git or the USB
stick.  The TUI collects non-secret host metadata into the private
inventory.json and, after first boot, streams secret values via stdin over SSH
to the existing ``hostctl secrets seal`` path (systemd-creds on the target).
"""

from __future__ import annotations

import copy
import curses
import difflib
import ipaddress
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
from pathlib import Path
from typing import Any

from .common import (
    EXIT_ERR,
    EXIT_OK,
    EXIT_USAGE,
    HostctlError,
    emit,
    host_lock,
    resolve_target,
)
from .secrets import _resolve_secret, _seal_upload, _validate_name

ALLOWED_ROLES = ("minimal", "server", "player", "observer")
ALLOWED_TIERS = ("lite", "standard", "full")
ALLOWED_GPU_VENDORS = ("none", "intel-legacy", "intel-modern", "amd", "nvidia")
HOST_KEY_RE = re.compile(r"[a-z][a-z0-9-]*")
USB_ID_RE = re.compile(r"[0-9A-Fa-f]{4}:[0-9A-Fa-f]{4}")
CRED_NAME_RE = re.compile(r"[a-zA-Z0-9._-]+")
HOSTISH_RE = re.compile(r"[A-Za-z0-9._:-]+")
HOST_FILE_NAMES = ("default.nix", "hardware-configuration.nix", "disko.nix")

HINTS = """Ablauf fuer einen neuen Host

1. Host-Modul im privaten Repo anlegen:
   hosts/<name>/default.nix, hardware-configuration.nix, disko.nix
   (Rolle, Tier und Kern-Hardware kommen aus inventory.json.)

2. Inventar pflegen:
   cd /home/moritz/repos/mediNix-hosts
   nix run .#onboard
   -> Host-Daten schrittweise bearbeiten, Diff pruefen, nix flake check.

3. Installer-USB:
   medinix-usb build
   medinix-usb flash /dev/sdX
   Optional nicht-geheime Medium-Daten (Public Keys, WLAN, GitHub-Token fuer
   den Build) mit medinix-usb ... auf MEDINIX_CFG legen.

4. Erstboot / SSH:
   Host booten, Installer-Menue nutzen, danach per SSH pruefen.

5. Secrets NUR nach dem Erstboot versiegeln (nicht auf USB/Git/Nix-Store):
   medinix-onboard -> "Secret nach Erstboot versiegeln"
   oder:
   medinix-secrets <host> seal <key> --cred-name <name>
   (Cloudflare-API-Token, Admin-Passwoerter usw.; Wert kommt ueber stdin.)

6. Deploy:
   nix run .#deploy -- <host> status
   nix run .#deploy -- <host> dry-activate
   nix run .#deploy -- <host> safe-switch
"""


def _is_nonempty_str(value: Any) -> bool:
    return isinstance(value, str) and value != ""


def _is_positive_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and value > 0


def _is_port(value: Any) -> bool:
    return (
        isinstance(value, int)
        and not isinstance(value, bool)
        and 1 <= value <= 65535
    )


def validate_inventory(
    inventory: Any, repo_dir: Path | None = None
) -> list[str]:
    """Spiegelt die Flake-Inventarvalidierung fuer sofortiges TUI-Feedback."""
    if not isinstance(inventory, dict):
        return ["Inventarwurzel muss ein JSON-Objekt sein."]
    if not inventory:
        return ["Inventar enthaelt keine Hosts."]
    errors: list[str] = []
    for name, spec in sorted(inventory.items()):
        prefix = f"host '{name}': "
        if not HOST_KEY_RE.fullmatch(name):
            errors.append(prefix + "Name muss dem Muster [a-z][a-z0-9-]* entsprechen.")
        if not isinstance(spec, dict):
            errors.append(prefix + "Eintrag muss ein JSON-Objekt sein.")
            continue
        host_name = spec.get("hostName", name)
        if not _is_nonempty_str(host_name):
            errors.append(prefix + "hostName muss ein nichtleerer String sein.")
        if spec.get("role") not in ALLOWED_ROLES:
            errors.append(
                prefix
                + f"role muss einer von {', '.join(ALLOWED_ROLES)} sein."
            )
        if spec.get("tier") not in ALLOWED_TIERS:
            errors.append(
                prefix
                + f"tier muss einer von {', '.join(ALLOWED_TIERS)} sein."
            )

        hardware = spec.get("hardware")
        if not isinstance(hardware, dict):
            errors.append(prefix + "hardware muss ein JSON-Objekt sein.")
        else:
            if not _is_nonempty_str(hardware.get("model")):
                errors.append(prefix + "hardware.model muss ein nichtleerer String sein.")
            if hardware.get("gpuVendor") not in ALLOWED_GPU_VENDORS:
                errors.append(
                    prefix
                    + "hardware.gpuVendor muss einer von "
                    + f"{', '.join(ALLOWED_GPU_VENDORS)} sein."
                )
            if "ramGb" in hardware and hardware["ramGb"] is not None:
                if not _is_positive_int(hardware["ramGb"]):
                    errors.append(prefix + "hardware.ramGb muss eine positive Ganzzahl sein.")
            wake = hardware.get("usbWakeupDevices", [])
            if wake not in ([], None):
                if not isinstance(wake, list) or not all(isinstance(x, str) for x in wake):
                    errors.append(
                        prefix + "hardware.usbWakeupDevices muss eine Liste von Strings sein."
                    )

        network = spec.get("network", {})
        if not isinstance(network, dict):
            errors.append(prefix + "network muss ein JSON-Objekt sein.")
        else:
            for field in ("domain", "lanIp", "lanGateway", "collectorHost"):
                if field in network and network[field] is not None:
                    if not _is_nonempty_str(network[field]):
                        errors.append(
                            prefix + f"network.{field} muss, wenn gesetzt, ein nichtleerer String sein."
                        )
            if _is_nonempty_str(network.get("domain")) and network["domain"].endswith(
                ".local"
            ):
                errors.append(prefix + "network.domain darf nicht auf .local enden.")
            if _is_nonempty_str(network.get("lanIp")):
                try:
                    ipaddress.ip_address(network["lanIp"])
                except ValueError:
                    errors.append(prefix + "network.lanIp muss eine gueltige IP-Adresse sein.")
            if _is_nonempty_str(network.get("lanGateway")):
                try:
                    ipaddress.ip_address(network["lanGateway"])
                except ValueError:
                    errors.append(prefix + "network.lanGateway muss eine gueltige IP-Adresse sein.")
            nameservers = network.get("lanNameservers", [])
            if nameservers not in ([], None):
                if not isinstance(nameservers, list) or not all(
                    _is_nonempty_str(x) for x in nameservers
                ):
                    errors.append(
                        prefix + "network.lanNameservers muss eine Liste nichtleerer Strings sein."
                    )

        deploy = spec.get("deploy")
        if not isinstance(deploy, dict):
            errors.append(prefix + "deploy muss ein JSON-Objekt sein (aktive Hosts brauchen ein Deploy-Ziel).")
        else:
            targets = deploy.get("targets")
            if not (
                isinstance(targets, list)
                and targets
                and all(_is_nonempty_str(t) for t in targets)
            ):
                errors.append(prefix + "deploy.targets muss eine nichtleere Liste von Strings sein.")
            if not _is_nonempty_str(deploy.get("user")):
                errors.append(prefix + "deploy.user muss ein nichtleerer String sein.")
            if not _is_port(deploy.get("port")):
                errors.append(prefix + "deploy.port muss ein gueltiger TCP-Port sein.")
            if not isinstance(deploy.get("signedDeploy"), bool):
                errors.append(prefix + "deploy.signedDeploy muss bool sein.")
            if deploy.get("signedDeploy") is True:
                if not _is_nonempty_str(deploy.get("signingKeyEncrypted")):
                    errors.append(
                        prefix + "deploy.signingKeyEncrypted muss bei signedDeploy gesetzt sein."
                    )
                if not _is_nonempty_str(deploy.get("signingKeyName")):
                    errors.append(
                        prefix + "deploy.signingKeyName muss bei signedDeploy gesetzt sein."
                    )
            if "sshKey" in deploy and deploy["sshKey"] is not None:
                if not _is_nonempty_str(deploy["sshKey"]):
                    errors.append(prefix + "deploy.sshKey muss ein nichtleerer Pfad-String sein.")

        installer = spec.get("installer")
        if installer is not None:
            if not isinstance(installer, dict):
                errors.append(prefix + "installer muss null oder JSON-Objekt sein.")
            else:
                if not _is_nonempty_str(installer.get("label")):
                    errors.append(prefix + "installer.label muss ein nichtleerer String sein.")
                if installer.get("defaultDisk") is not None and not isinstance(
                    installer.get("defaultDisk"), str
                ):
                    errors.append(prefix + "installer.defaultDisk muss null oder String sein.")
                if spec.get("role") not in ("server", "player"):
                    errors.append(
                        prefix + "installer ist nur fuer die Rollen server/player unterstuetzt."
                    )

        if repo_dir is not None:
            for filename in HOST_FILE_NAMES:
                if not (repo_dir / "hosts" / name / filename).is_file():
                    errors.append(prefix + f"hosts/{name}/{filename} fehlt.")
    return errors


def render_inventory(data: dict) -> str:
    return json.dumps(data, indent=2, ensure_ascii=False) + "\n"


def load_inventory(path: Path) -> dict:
    if not path.is_file():
        raise HostctlError(EXIT_USAGE, f"Inventar nicht gefunden: {path}")
    try:
        with path.open(encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, json.JSONDecodeError) as exc:
        raise HostctlError(EXIT_ERR, f"Inventar nicht lesbar: {path}: {exc}") from exc
    if not isinstance(data, dict):
        raise HostctlError(EXIT_ERR, "Inventarwurzel muss ein JSON-Objekt sein.")
    return data


def inventory_diff(before: dict, after: dict) -> str:
    before_lines = render_inventory(before).splitlines(keepends=True)
    after_lines = render_inventory(after).splitlines(keepends=True)
    return "".join(
        difflib.unified_diff(
            before_lines,
            after_lines,
            fromfile="inventory.json (vorher)",
            tofile="inventory.json (nachher)",
        )
    )


def atomic_write_inventory(path: Path, data: dict) -> None:
    mode = path.stat().st_mode & 0o777 if path.exists() else 0o644
    text = render_inventory(data)
    tmp_name = ""
    try:
        fd, tmp_name = tempfile.mkstemp(
            prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
        )
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_name, mode)
        os.replace(tmp_name, path)
        directory_fd = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(directory_fd)
        finally:
            os.close(directory_fd)
    except OSError as exc:
        if tmp_name and os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise HostctlError(EXIT_ERR, f"Inventar konnte nicht gespeichert werden: {exc}") from exc


def _default_inventory_path() -> Path:
    env = os.environ.get("MEDINIX_HOSTS_INVENTORY") or os.environ.get(
        "MEDINIX_INVENTORY"
    )
    if env:
        return Path(env).expanduser()
    repo = os.environ.get("MEDINIX_HOSTS_REPO")
    if repo:
        return Path(repo).expanduser() / "inventory.json"
    cwd = Path.cwd() / "inventory.json"
    if cwd.is_file():
        return cwd
    return Path("inventory.json")


def run_nix_check(repo_dir: Path, timeout: int = 240) -> tuple[bool | None, str]:
    if not (repo_dir / "flake.nix").is_file():
        return None, "Kein flake.nix im Inventar-Verzeichnis; Nix-Pruefung uebersprungen."
    nix = shutil.which("nix")
    if nix is None:
        return None, "nix nicht gefunden; nur JSON-Schema geprueft."
    try:
        proc = subprocess.run(
            [nix, "flake", "check", "--no-build", "--no-write-lock-file"],
            cwd=str(repo_dir),
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return False, f"nix flake check fehlgeschlagen: {exc}"
    output = (proc.stdout or "") + (proc.stderr or "")
    if proc.returncode != 0:
        return False, output.strip() or f"nix flake check Exit-Code {proc.returncode}"
    return True, output.strip() or "nix flake check OK"


# ── curses helpers ─────────────────────────────────────────────────────────


def _put(win: Any, y: int, x: int, text: Any, attr: int = 0) -> None:
    max_y, max_x = win.getmaxyx()
    if y < 0 or y >= max_y or x < 0 or x >= max_x:
        return
    try:
        win.addnstr(y, x, str(text).replace("\t", " "), max_x - x - 1, attr)
    except curses.error:
        pass


def _draw_header(
    win: Any, title: str, step: str | None = None, subtitle: str | None = None
) -> int:
    win.erase()
    max_y, max_x = win.getmaxyx()
    line = f" mediNix Onboarding - {title} "
    if step:
        line += f"[{step}] "
    try:
        win.attron(curses.A_REVERSE)
        _put(win, 0, 0, line.ljust(max_x - 1))
        win.attroff(curses.A_REVERSE)
    except curses.error:
        pass
    y = 2
    if subtitle:
        for raw in subtitle.splitlines() or [""]:
            for wrapped in textwrap.wrap(raw, max(20, max_x - 4)) or [""]:
                _put(win, y, 2, wrapped)
                y += 1
            if y >= max_y - 2:
                break
    return y + 1


def _footer(win: Any, text: str) -> None:
    max_y, _max_x = win.getmaxyx()
    try:
        win.attron(curses.A_DIM)
        _put(win, max_y - 2, 2, text)
        win.attroff(curses.A_DIM)
    except curses.error:
        pass


def _show_text(win: Any, title: str, body: str, step: str | None = None) -> None:
    lines: list[str] = []
    max_y, max_x = win.getmaxyx()
    for raw in body.splitlines() or [""]:
        lines.extend(textwrap.wrap(raw, max(20, max_x - 4)) or [""])
    offset = 0
    page = max(1, max_y - 7)
    while True:
        _draw_header(win, title, step)
        for idx, line in enumerate(lines[offset : offset + page]):
            _put(win, 4 + idx, 2, line)
        _footer(
            win,
            "Up/Down PgUp/PgDn scrollen - Enter/ESC zurueck",
        )
        win.refresh()
        ch = win.getch()
        if ch in (curses.KEY_UP, ord("k")):
            offset = max(0, offset - 1)
        elif ch in (curses.KEY_DOWN, ord("j")):
            offset = min(max(0, len(lines) - page), offset + 1)
        elif ch == curses.KEY_PPAGE:
            offset = max(0, offset - page)
        elif ch == curses.KEY_NPAGE:
            offset = min(max(0, len(lines) - page), offset + page)
        else:
            return


def _prompt_text(
    win: Any,
    title: str,
    label: str,
    current: str = "",
    step: str | None = None,
    help_text: str = "",
    optional: bool = False,
    secret: bool = False,
    validator: Any = None,
) -> str | None:
    chars = list(current) if not secret else []
    pos = len(chars)
    error = ""
    while True:
        subtitle = help_text
        if optional:
            subtitle = (subtitle + " " if subtitle else "") + "(optional, leer lassen zum Entfernen)"
        if secret:
            subtitle = (subtitle + " " if subtitle else "") + "(wird nicht angezeigt)"
        y = _draw_header(win, title, step, subtitle)
        max_y, max_x = win.getmaxyx()
        _put(win, max(3, y), 2, label, curses.A_BOLD)
        input_y = min(max_y - 4, max(5, y + 2))
        _put(win, input_y, 2, "> ")
        shown = ("*" * len(chars)) if secret else "".join(chars)
        width = max(10, max_x - 6)
        start = max(0, len(shown) - width)
        _put(win, input_y, 4, shown[start:])
        if error:
            _put(win, input_y + 1, 2, error, curses.A_BOLD)
        _footer(win, "Enter bestaetigen - ESC abbrechen - Backspace loeschen - Ctrl-U leeren")
        try:
            win.move(input_y, min(max_x - 2, 4 + min(len(shown), width)))
        except curses.error:
            pass
        win.refresh()
        ch = win.getch()
        error = ""
        if ch in (10, 13, curses.KEY_ENTER):
            value = "".join(chars)
            if not secret:
                value = value.strip()
            if not value and not optional:
                error = "Dieses Feld ist erforderlich."
                continue
            if value and validator is not None:
                message = validator(value)
                if message:
                    error = message
                    continue
            if secret:
                chars = [""] * len(chars)
            return value
        if ch == 27:
            chars = [""] * len(chars)
            return None
        if ch in (curses.KEY_BACKSPACE, 127, 8):
            if chars and pos > 0:
                chars.pop(pos - 1)
                pos -= 1
        elif ch == curses.KEY_LEFT:
            pos = max(0, pos - 1)
        elif ch == curses.KEY_RIGHT:
            pos = min(len(chars), pos + 1)
        elif ch == curses.KEY_HOME or ch == 1:
            pos = 0
        elif ch == curses.KEY_END or ch == 5:
            pos = len(chars)
        elif ch == 21:
            chars = []
            pos = 0
        elif ch in (curses.KEY_DC,):
            if pos < len(chars):
                chars.pop(pos)
        elif 32 <= ch <= 126:
            chars.insert(pos, chr(ch))
            pos += 1


def _select_choice(
    win: Any,
    title: str,
    label: str,
    choices: list[tuple[str, str]],
    current: str | None = None,
    step: str | None = None,
    help_text: str = "",
    extra_footer: str = "",
) -> str | None:
    index = 0
    if current is not None:
        for idx, (value, _text) in enumerate(choices):
            if value == current:
                index = idx
                break
    offset = 0
    while True:
        y = _draw_header(win, title, step, help_text)
        max_y, max_x = win.getmaxyx()
        _put(win, max(3, y), 2, label, curses.A_BOLD)
        list_y = max(5, y + 2)
        visible = max(1, max_y - list_y - 3)
        if index < offset:
            offset = index
        elif index >= offset + visible:
            offset = index - visible + 1
        for row, (_value, text) in enumerate(choices[offset : offset + visible]):
            idx = offset + row
            attr = curses.A_REVERSE if idx == index else 0
            prefix = "> " if idx == index else "  "
            line = f"{prefix}{text}"
            _put(win, list_y + row, 2, line[: max_x - 4], attr)
        footer = "Up/Down auswaehlen - Enter bestaetigen - ESC abbrechen"
        if extra_footer:
            footer += " · " + extra_footer
        _footer(win, footer)
        win.refresh()
        ch = win.getch()
        if ch in (curses.KEY_UP, ord("k")):
            index = (index - 1) % len(choices)
        elif ch in (curses.KEY_DOWN, ord("j")):
            index = (index + 1) % len(choices)
        elif ch == curses.KEY_PPAGE:
            index = max(0, index - visible)
        elif ch == curses.KEY_NPAGE:
            index = min(len(choices) - 1, index + visible)
        elif ch in (10, 13, curses.KEY_ENTER):
            return choices[index][0]
        elif ch == 27:
            return None


def _confirm(
    win: Any,
    title: str,
    question: str,
    step: str | None = None,
    default: bool = False,
) -> bool | None:
    choices = [("yes", "Ja"), ("no", "Nein")]
    picked = _select_choice(
        win,
        title,
        question,
        choices,
        current="yes" if default else "no",
        step=step,
    )
    if picked is None:
        return None
    return picked == "yes"


def _new_host_template(key: str) -> dict:
    return {
        "hostName": key,
        "role": "minimal",
        "tier": "standard",
        "hardware": {"model": "", "gpuVendor": "none"},
        "deploy": {
            "targets": [],
            "user": "medinix",
            "port": 22,
            "signedDeploy": False,
        },
        "installer": None,
    }


def _validate_host_key(value: str, inventory: dict) -> str | None:
    if not HOST_KEY_RE.fullmatch(value):
        return "Muster: [a-z][a-z0-9-]*"
    if value in inventory:
        return "Host existiert bereits."
    return None


def _parse_csv_list(value: str) -> list[str]:
    return [item.strip() for item in re.split(r"[\s,]+", value) if item.strip()]


def _parse_ip_or_host(value: str) -> str | None:
    if not HOSTISH_RE.fullmatch(value):
        return "Nur Hostname/IP-Zeichen erlaubt."
    return None


def _validate_pathish(value: str) -> str | None:
    if "PRIVATE KEY" in value.upper() or "\n" in value:
        return "Nur einen Dateipfad angeben, niemals Schluesselmaterial."
    if not value.startswith(("/", "~", "./")):
        return "Bitte einen Pfad angeben (z.B. /home/... oder ~/...)."
    return None


def _edit_host_wizard(
    win: Any,
    inventory: dict,
    inventory_path: Path,
    repo_dir: Path,
    no_nix_check: bool,
) -> None:
    original = copy.deepcopy(inventory)
    names = sorted(inventory)
    choices = [(name, name) for name in names] + [("__new__", "+ Neuer Host")]
    picked = _select_choice(
        win,
        "Host bearbeiten",
        "Host auswaehlen",
        choices,
        step="Host",
        help_text="Nur nicht-geheime Host-Metadaten. Keine Schluessel, Tokens oder Passwoerter.",
    )
    if picked is None:
        return
    if picked == "__new__":
        name = _prompt_text(
            win,
            "Neuer Host",
            "Host-Key (Attributname / Flake-Host)",
            step="Host",
            validator=lambda v: _validate_host_key(v, inventory),
        )
        if name is None:
            return
        spec = _new_host_template(name)
    else:
        name = picked
        spec = copy.deepcopy(inventory[name])

    steps = 0

    def next_step() -> str:
        nonlocal steps
        steps += 1
        return f"Schritt {steps}"

    host_name = _prompt_text(
        win,
        "Host bearbeiten",
        "hostName (networking.hostName)",
        str(spec.get("hostName", name)),
        step=next_step(),
    )
    if host_name is None:
        return
    spec["hostName"] = host_name

    role = _select_choice(
        win,
        "Host bearbeiten",
        "Rolle",
        [(r, r) for r in ALLOWED_ROLES],
        current=spec.get("role"),
        step=next_step(),
    )
    if role is None:
        return
    spec["role"] = role

    tier = _select_choice(
        win,
        "Host bearbeiten",
        "Observability-Tier",
        [(t, t) for t in ALLOWED_TIERS],
        current=spec.get("tier"),
        step=next_step(),
    )
    if tier is None:
        return
    spec["tier"] = tier

    hardware = spec.setdefault("hardware", {})
    if not isinstance(hardware, dict):
        hardware = {}
        spec["hardware"] = hardware

    model = _prompt_text(
        win,
        "Hardware",
        "Modell",
        str(hardware.get("model", "")),
        step=next_step(),
    )
    if model is None:
        return
    hardware["model"] = model

    gpu = _select_choice(
        win,
        "Hardware",
        "GPU-Vendor",
        [(g, g) for g in ALLOWED_GPU_VENDORS],
        current=hardware.get("gpuVendor"),
        step=next_step(),
    )
    if gpu is None:
        return
    hardware["gpuVendor"] = gpu

    ram_raw = _prompt_text(
        win,
        "Hardware",
        "RAM in GB",
        "" if hardware.get("ramGb") is None else str(hardware["ramGb"]),
        step=next_step(),
        optional=True,
        validator=lambda v: None if v.isdigit() and int(v) > 0 else "Positive Ganzzahl erwartet.",
    )
    if ram_raw is None:
        return
    if ram_raw:
        hardware["ramGb"] = int(ram_raw)
    else:
        hardware.pop("ramGb", None)

    wake_raw = _prompt_text(
        win,
        "Hardware",
        "USB-Wakeup-IDs (z.B. 2017:1688, 2357:0604)",
        ", ".join(hardware.get("usbWakeupDevices", []) or []),
        step=next_step(),
        optional=True,
        validator=lambda v: None
        if all(USB_ID_RE.fullmatch(x) for x in _parse_csv_list(v))
        else "IDs im Format VID:PID (4 Hex-Zeichen je Seite) angeben.",
    )
    if wake_raw is None:
        return
    wake = _parse_csv_list(wake_raw)
    if wake:
        hardware["usbWakeupDevices"] = wake
    else:
        hardware.pop("usbWakeupDevices", None)

    network = spec.get("network", {})
    if not isinstance(network, dict):
        network = {}

    domain = _prompt_text(
        win,
        "Netzwerk",
        "Domain (z.B. example.com; leer = keine L2-vHosts)",
        str(network.get("domain", "")),
        step=next_step(),
        optional=True,
        validator=lambda v: "Domain darf nicht auf .local enden."
        if v.endswith(".local")
        else (None if HOSTISH_RE.fullmatch(v) else "Nur Hostname-Zeichen erlaubt."),
    )
    if domain is None:
        return
    if domain:
        network["domain"] = domain
    else:
        network.pop("domain", None)

    lan_ip = _prompt_text(
        win,
        "Netzwerk",
        "LAN-IP (statisch, optional)",
        str(network.get("lanIp", "")),
        step=next_step(),
        optional=True,
        validator=lambda v: None
        if _valid_ip(v)
        else "Gueltige IP-Adresse erwartet (z.B. 192.168.2.50).",
    )
    if lan_ip is None:
        return
    if lan_ip:
        network["lanIp"] = lan_ip
    else:
        network.pop("lanIp", None)

    gateway = _prompt_text(
        win,
        "Netzwerk",
        "LAN-Gateway (optional)",
        str(network.get("lanGateway", "")),
        step=next_step(),
        optional=True,
        validator=lambda v: None
        if _valid_ip(v)
        else "Gueltige IP-Adresse erwartet (z.B. 192.168.2.1).",
    )
    if gateway is None:
        return
    if gateway:
        network["lanGateway"] = gateway
    else:
        network.pop("lanGateway", None)

    ns_raw = _prompt_text(
        win,
        "Netzwerk",
        "LAN-Nameserver (kommagetrennt, optional)",
        ", ".join(network.get("lanNameservers", []) or []),
        step=next_step(),
        optional=True,
    )
    if ns_raw is None:
        return
    nameservers = _parse_csv_list(ns_raw)
    if nameservers:
        network["lanNameservers"] = nameservers
    else:
        network.pop("lanNameservers", None)

    collector = _prompt_text(
        win,
        "Netzwerk",
        "Collector-Host fuer Server/Player (leer = lokaler Collector)",
        str(network.get("collectorHost", "")),
        step=next_step(),
        optional=True,
        validator=_parse_ip_or_host,
    )
    if collector is None:
        return
    if collector:
        network["collectorHost"] = collector
    else:
        network.pop("collectorHost", None)

    if network:
        spec["network"] = network
    else:
        spec.pop("network", None)

    deploy = spec.get("deploy", {})
    if not isinstance(deploy, dict):
        deploy = {}
    targets_raw = _prompt_text(
        win,
        "Deploy",
        "Deploy-Ziele (kommagetrennt, z.B. 192.168.2.50 oder host.local)",
        ", ".join(deploy.get("targets", []) or []),
        step=next_step(),
        validator=lambda v: None
        if _parse_csv_list(v)
        else "Mindestens ein Ziel angeben.",
    )
    if targets_raw is None:
        return
    deploy["targets"] = _parse_csv_list(targets_raw)
    deploy["user"] = deploy.get("user") or "medinix"
    user = _prompt_text(
        win,
        "Deploy",
        "SSH-Benutzer",
        str(deploy["user"]),
        step=next_step(),
    )
    if user is None:
        return
    deploy["user"] = user

    port_raw = _prompt_text(
        win,
        "Deploy",
        "SSH-Port",
        str(deploy.get("port", 22)),
        step=next_step(),
        validator=lambda v: None
        if v.isdigit() and 1 <= int(v) <= 65535
        else "Port 1-65535 erwartet.",
    )
    if port_raw is None:
        return
    deploy["port"] = int(port_raw)

    ssh_key = _prompt_text(
        win,
        "Deploy",
        "Pfad zum privaten SSH-Key auf der Workstation (optional)",
        str(deploy.get("sshKey", "")),
        step=next_step(),
        optional=True,
        validator=_validate_pathish,
    )
    if ssh_key is None:
        return
    if ssh_key:
        deploy["sshKey"] = ssh_key
    else:
        deploy.pop("sshKey", None)

    signed = _confirm(
        win,
        "Deploy",
        "Signierter Deploy aktiv?",
        step=next_step(),
        default=bool(deploy.get("signedDeploy", False)),
    )
    if signed is None:
        return
    deploy["signedDeploy"] = signed
    if signed:
        enc = _prompt_text(
            win,
            "Deploy",
            "Pfad zur verschluesselten Signing-Key-Datei",
            str(deploy.get("signingKeyEncrypted", "")),
            step=next_step(),
            validator=_validate_pathish,
        )
        if enc is None:
            return
        deploy["signingKeyEncrypted"] = enc
        key_name = _prompt_text(
            win,
            "Deploy",
            "Signing-Key-Name (z.B. q958-deploy-1)",
            str(deploy.get("signingKeyName", "")),
            step=next_step(),
            validator=lambda v: None
            if CRED_NAME_RE.fullmatch(v)
            else "Nur [a-zA-Z0-9._-] erlaubt.",
        )
        if key_name is None:
            return
        deploy["signingKeyName"] = key_name
    else:
        deploy.pop("signingKeyEncrypted", None)
        deploy.pop("signingKeyName", None)
    spec["deploy"] = deploy

    if spec.get("role") in ("server", "player"):
        existing = spec.get("installer") if isinstance(spec.get("installer"), dict) else {}
        wants_installer = _confirm(
            win,
            "Installer",
            "USB-Installer-Preset fuer diesen Host anbieten?",
            step=next_step(),
            default=spec.get("installer") is not None,
        )
        if wants_installer is None:
            return
        if wants_installer:
            label = _prompt_text(
                win,
                "Installer",
                "Preset-Anzeigename",
                str(existing.get("label", f"{name} ({spec['role']})")),
                step=next_step(),
            )
            if label is None:
                return
            disk = _prompt_text(
                win,
                "Installer",
                "Vorschlag Ziel-Disk (z.B. /dev/disk/by-id/...; optional)",
                str(existing.get("defaultDisk", "") or ""),
                step=next_step(),
                optional=True,
            )
            if disk is None:
                return
            spec["installer"] = {"label": label, "defaultDisk": disk or None}
        else:
            spec["installer"] = None
    else:
        spec["installer"] = None

    updated = copy.deepcopy(inventory)
    updated[name] = spec

    errors = validate_inventory(updated, repo_dir)
    if errors:
        _show_text(
            win,
            "Inventar ungueltig",
            "Bitte korrigieren:\n\n" + "\n".join(f"- {err}" for err in errors),
        )
        return

    diff = inventory_diff(original, updated)
    if not diff:
        _show_text(win, "Keine Aenderungen", "Das Inventar ist unveraendert.")
        return
    _show_text(win, "Diff-Vorschau", diff)
    save = _confirm(win, "Speichern", "Aenderungen in inventory.json speichern?", default=False)
    if not save:
        return

    if not no_nix_check:
        ok, output = run_nix_check(repo_dir)
        if ok is False:
            _show_text(
                win,
                "Nix-Pruefung fehlgeschlagen",
                "inventory.json wurde NICHT gespeichert.\n\n" + output,
            )
            return
        if ok is None:
            _show_text(win, "Hinweis", output)

    atomic_write_inventory(inventory_path, updated)
    inventory.clear()
    inventory.update(updated)
    _show_text(
        win,
        "Gespeichert",
        f"Host '{name}' gespeichert.\nPfad: {inventory_path}\n\n"
        "Naechster Schritt: Deploy-Status pruefen oder nach Erstboot Secrets versiegeln.",
    )


def _valid_ip(value: str) -> bool:
    try:
        ipaddress.ip_address(value)
    except ValueError:
        return False
    return True


def _check_inventory_screen(win: Any, inventory: dict, repo_dir: Path, no_nix_check: bool) -> None:
    errors = validate_inventory(inventory, repo_dir)
    if errors:
        _show_text(
            win,
            "Inventar rot",
            "\n".join(f"- {err}" for err in errors),
        )
        return
    if no_nix_check:
        _show_text(win, "Inventar OK", "JSON-Schema gueltig (Nix-Pruefung per --no-nix-check uebersprungen).")
        return
    _draw_header(win, "Inventar pruefen", "nix", "nix flake check --no-build --no-write-lock-file laeuft ...")
    win.refresh()
    ok, output = run_nix_check(repo_dir)
    if ok is True:
        _show_text(win, "Inventar OK", "Schema gueltig.\n\n" + output)
    elif ok is False:
        _show_text(win, "Inventar rot", "Schema gueltig, aber Nix-Pruefung fehlgeschlagen:\n\n" + output)
    else:
        _show_text(win, "Inventar OK", "Schema gueltig.\n\n" + output)


def _secret_wizard(win: Any, manifest: dict) -> None:
    hosts = manifest.get("hosts")
    if not isinstance(hosts, dict) or not hosts:
        _show_text(win, "Secrets", "Keine Hosts im hostctl-Manifest.")
        return
    host_choices = [(h, h) for h in sorted(hosts)]
    host = _select_choice(
        win,
        "Secret versiegeln",
        "Zielhost (nur erreichbare, konfigurierte Hosts)",
        host_choices,
        current=host_choices[0][0] if host_choices else None,
        help_text="Secret wird per stdin ueber SSH uebertragen und auf dem Ziel mit systemd-creds versiegelt. Nichts wird lokal gespeichert.",
    )
    if host is None:
        return
    host_cfg = hosts.get(host)
    if not isinstance(host_cfg, dict):
        _show_text(win, "Secrets", f"Host-Konfiguration fuer {host} fehlt im Manifest.")
        return
    required = sorted(
        set((host_cfg.get("secretsRequired") or {}).keys())
        | set((host_cfg.get("secretsCatalog") or {}).keys())
    )
    secret_choices = [(key, key) for key in required] + [("__custom__", "+ Eigener Name")]
    secret_key = _select_choice(
        win,
        "Secret versiegeln",
        f"Secret fuer {host}",
        secret_choices,
        current=secret_choices[0][0] if secret_choices else None,
        help_text="Bekannte Pflicht-Secrets aus der Host-Konfiguration oder ein eigener Name.",
    )
    if secret_key is None:
        return
    if secret_key == "__custom__":
        secret_key = _prompt_text(
            win,
            "Secret versiegeln",
            "Secret-Name (z.B. cloudflare-api-token)",
            step="Secret",
            validator=lambda v: None
            if CRED_NAME_RE.fullmatch(v)
            else "Nur [a-zA-Z0-9._-] erlaubt.",
        )
        if secret_key is None:
            return
    value = _prompt_text(
        win,
        f"Secret fuer {host}",
        f"Wert fuer {secret_key}",
        step="Secret",
        help_text="Eingabe bleibt verborgen und wird nur per stdin an den Host gesendet.",
        secret=True,
    )
    if value is None:
        return
    if not value:
        return
    confirm = _confirm(
        win,
        "Secret versiegeln",
        f"{secret_key} auf {host} versiegeln?",
        step="Bestaetigung",
        default=False,
    )
    if not confirm:
        value = ""
        return
    _draw_header(win, "Secret versiegeln", "SSH", f"Versiegele {secret_key} auf {host} ...")
    win.refresh()
    try:
        target_ip = resolve_target(host_cfg)
        with host_lock(host):
            path, cred_name = _resolve_secret(host_cfg, secret_key, None)
            _validate_name(cred_name)
            _seal_upload(host_cfg, target_ip, path, cred_name, value.encode("utf-8"))
        value = ""
        _show_text(
            win,
            "Secret versiegelt",
            f"SEALED {secret_key} auf {host}\nPfad: {path}\nCredential: {cred_name}\n\n"
            "Der Wert wurde nicht in Inventar, Git, Nix-Store oder USB geschrieben.",
        )
    except HostctlError as exc:
        value = ""
        _show_text(win, "Secret fehlgeschlagen", exc.message)


def _run_tui(manifest: dict, inventory_path: Path, no_nix_check: bool) -> int:
    inventory = load_inventory(inventory_path)
    repo_dir = inventory_path.parent

    def _main(stdscr: Any) -> int:
        try:
            curses.curs_set(0)
        except curses.error:
            pass
        stdscr.keypad(True)
        while True:
            picked = _select_choice(
                stdscr,
                "Hauptmenue",
                "Aktion auswaehlen",
                [
                    ("edit", "Host-Daten bearbeiten / neuen Host anlegen"),
                    ("check", "Inventar pruefen (Schema + nix flake check)"),
                    ("secrets", "Secret nach Erstboot versiegeln (SSH)"),
                    ("hints", "USB-/Deploy-/Onboarding-Hinweise"),
                    ("quit", "Beenden"),
                ],
                step=inventory_path.name,
                help_text=f"Inventar: {inventory_path}",
            )
            if picked in (None, "quit"):
                return EXIT_OK
            try:
                if picked == "edit":
                    _edit_host_wizard(
                        stdscr, inventory, inventory_path, repo_dir, no_nix_check
                    )
                elif picked == "check":
                    _check_inventory_screen(stdscr, inventory, repo_dir, no_nix_check)
                elif picked == "secrets":
                    _secret_wizard(stdscr, manifest)
                elif picked == "hints":
                    _show_text(stdscr, "Hinweise", HINTS)
            except HostctlError as exc:
                _show_text(stdscr, "Fehler", exc.message)

    return curses.wrapper(_main)


def run_onboard(manifest: dict, args: Any) -> int:
    raw_path = getattr(args, "inventory", None)
    inventory_path = Path(raw_path).expanduser() if raw_path else _default_inventory_path()
    inventory_path = inventory_path.resolve()
    no_nix_check = bool(getattr(args, "no_nix_check", False))
    if getattr(args, "check", False):
        inventory = load_inventory(inventory_path)
        errors = validate_inventory(inventory, inventory_path.parent)
        nix_ok: bool | None = None
        nix_output = ""
        if not errors and not no_nix_check:
            nix_ok, nix_output = run_nix_check(inventory_path.parent)
        ok = not errors and nix_ok is not False
        payload = {
            "inventory": str(inventory_path),
            "valid": not errors,
            "errors": errors,
            "nixCheck": nix_ok,
            "nixOutput": nix_output,
        }
        text = []
        if errors:
            text.extend(f"FEHLER: {e}" for e in errors)
        else:
            text.append("OK: JSON-Schema gueltig.")
        if nix_ok is True:
            text.append("OK: " + nix_output)
        elif nix_ok is False:
            text.append("FEHLER: " + nix_output)
        elif nix_output:
            text.append("HINWEIS: " + nix_output)
        emit(payload, as_json=getattr(args, "json", False), text_lines=text)
        return EXIT_OK if ok else EXIT_ERR
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        raise HostctlError(
            EXIT_USAGE,
            "Onboarding-TUI braucht ein Terminal; nutze '--check' fuer nicht-interaktive Pruefung.",
        )
    return _run_tui(manifest, inventory_path, no_nix_check)
