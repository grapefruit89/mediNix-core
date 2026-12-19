"""USB installer media helpers for medinix-hostctl."""

from __future__ import annotations

import getpass
import json
import os
import secrets
import subprocess
import sys
import tempfile
from pathlib import Path

from .common import (
    EXIT_ERR,
    EXIT_OK,
    EXIT_USAGE,
    HostctlError,
    emit,
    host_lock,
    require_mutation_confirm,
)

CFG_LABEL = "MEDINIX_CFG"
ESP_LABEL = "MEDINIX_ESP"
JOIN_KEY_FILENAME = "cluster-join.key"
DEFAULT_IMAGE = "/tmp/medinix-installer-result/medinix-installer.raw"


def _sudo_prefix() -> list[str]:
    return ["sudo"] if sys.stdin.isatty() else ["sudo", "-n"]


def _run_capture(cmd: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, capture_output=True, text=True, check=False)


def ensure_join_key(cfg_dir: Path, rotate: bool = False) -> tuple[Path, bool]:
    """Ensure a 256-bit cluster join key exists in cfg_dir without logging it."""
    cfg_dir = Path(cfg_dir)
    cfg_dir.mkdir(parents=True, exist_ok=True)
    key_path = cfg_dir / JOIN_KEY_FILENAME
    if key_path.exists() and not rotate:
        return key_path, False
    key_data = (secrets.token_hex(32) + "\n").encode("ascii")
    fd, tmp_name = tempfile.mkstemp(prefix=".cluster-join.key.", dir=cfg_dir)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as handle:
            handle.write(key_data)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_name, key_path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise
    return key_path, True


def _assert_usb_device(dev_path: str) -> str:
    if not Path(dev_path).exists():
        raise HostctlError(EXIT_USAGE, f"Refusing missing or non-USB device: {dev_path}")
    tran = _run_capture(["lsblk", "-dn", "-o", "TRAN", dev_path])
    dtype = _run_capture(["lsblk", "-dn", "-o", "TYPE", dev_path])
    tran_val = (tran.stdout or "").strip()
    type_val = (dtype.stdout or "").strip()
    if tran.returncode != 0 or dtype.returncode != 0 or tran_val.lower() != "usb" or type_val.lower() != "disk":
        raise HostctlError(
            EXIT_USAGE,
            f"Refusing non-USB device (TRAN={tran_val or 'unknown'}, TYPE={type_val or 'unknown'}): {dev_path}",
        )
    return dev_path


def _find_cfg_partition(dev_path: str) -> str:
    _assert_usb_device(dev_path)
    proc = _run_capture(["lsblk", "-nrp", "-o", "NAME,LABEL", dev_path])
    if proc.returncode != 0:
        raise HostctlError(EXIT_ERR, f"lsblk failed for {dev_path}")
    for line in (proc.stdout or "").splitlines():
        parts = line.split(None, 1)
        if len(parts) == 2 and parts[1].strip() == CFG_LABEL:
            return parts[0].strip()
    raise HostctlError(EXIT_ERR, f"MEDINIX_CFG partition not found on {dev_path}")


def _write_cfg_file(dev_path: str, filename: str, content_bytes: bytes) -> str:
    cfg_part = _find_cfg_partition(dev_path)
    with host_lock("usb"):
        mnt = tempfile.mkdtemp(prefix="medinix-usb-cfg-", dir="/tmp")
        mounted = False
        try:
            subprocess.run([*_sudo_prefix(), "mount", "-o", "rw", cfg_part, mnt], check=True)
            mounted = True
            target = os.path.join(mnt, filename)
            subprocess.run(
                [*_sudo_prefix(), "tee", target],
                input=content_bytes,
                stdout=subprocess.DEVNULL,
                check=True,
            )
            subprocess.run(["sync"], check=False)
        except subprocess.CalledProcessError as exc:
            raise HostctlError(EXIT_ERR, f"Command failed while writing {filename}: {exc.returncode}") from exc
        finally:
            if mounted:
                subprocess.run([*_sudo_prefix(), "umount", mnt], check=False)
            try:
                os.rmdir(mnt)
            except OSError:
                pass
    return cfg_part


def _ensure_join_key_on_device(dev_path: str, rotate: bool = False) -> tuple[str, bool]:
    cfg_part = _find_cfg_partition(dev_path)
    with host_lock("usb"):
        mnt = tempfile.mkdtemp(prefix="medinix-usb-join-", dir="/tmp")
        mounted = False
        try:
            subprocess.run([*_sudo_prefix(), "mount", "-o", "rw", cfg_part, mnt], check=True)
            mounted = True
            target = os.path.join(mnt, JOIN_KEY_FILENAME)
            exists = subprocess.run([*_sudo_prefix(), "test", "-f", target], check=False).returncode == 0
            if exists and not rotate:
                return cfg_part, False
            local_dir = tempfile.mkdtemp(prefix="medinix-join-key-", dir="/tmp")
            try:
                key_path, created = ensure_join_key(Path(local_dir), rotate=rotate)
                subprocess.run(
                    [*_sudo_prefix(), "tee", target],
                    input=key_path.read_bytes(),
                    stdout=subprocess.DEVNULL,
                    check=True,
                )
                subprocess.run(["sync"], check=False)
                return cfg_part, created
            finally:
                for name in os.listdir(local_dir):
                    try:
                        os.unlink(os.path.join(local_dir, name))
                    except OSError:
                        pass
                try:
                    os.rmdir(local_dir)
                except OSError:
                    pass
        except subprocess.CalledProcessError as exc:
            raise HostctlError(EXIT_ERR, f"Command failed while installing join key: {exc.returncode}") from exc
        finally:
            if mounted:
                subprocess.run([*_sudo_prefix(), "umount", mnt], check=False)
            try:
                os.rmdir(mnt)
            except OSError:
                pass


def _usb_by_id_map() -> dict[str, list[str]]:
    mapping: dict[str, list[str]] = {}
    base = "/dev/disk/by-id"
    try:
        entries = os.listdir(base)
    except OSError:
        return mapping
    for entry in sorted(entries):
        if not entry.startswith("usb-") or "-part" in entry:
            continue
        real = os.path.realpath(os.path.join(base, entry))
        mapping.setdefault(real, []).append(entry)
    return mapping


def _read_secret(prompt: str) -> str:
    if not sys.stdin.isatty():
        return sys.stdin.read().strip()
    return getpass.getpass(prompt).strip()


def _action_list(args) -> int:
    proc = _run_capture(["lsblk", "-J", "-o", "NAME,TRAN,SIZE,MODEL,SERIAL,MOUNTPOINTS"])
    if proc.returncode != 0:
        raise HostctlError(EXIT_ERR, "lsblk failed to enumerate block devices")
    try:
        data = json.loads(proc.stdout or "{}")
    except json.JSONDecodeError as exc:
        raise HostctlError(EXIT_ERR, f"Invalid lsblk JSON output: {exc}") from exc
    by_id = _usb_by_id_map()
    devices = []
    for dev in data.get("blockdevices", []):
        if (dev.get("tran") or "").lower() != "usb":
            continue
        name = dev.get("name") or ""
        ids = by_id.get(os.path.realpath(f"/dev/{name}"), [])
        devices.append({
            "name": name,
            "path": f"/dev/{name}",
            "size": dev.get("size") or "",
            "model": dev.get("model") or "",
            "serial": dev.get("serial") or "",
            "mountpoints": dev.get("mountpoints") or [],
            "by_id": ids,
        })
    text_lines = [
        f"{d['path']} {d['size']} {d['model']} {d['serial']} by_id={','.join(d['by_id'])}"
        for d in devices
    ] or ["No USB block devices found."]
    emit({"devices": devices}, as_json=args.json, text_lines=text_lines)
    return EXIT_OK


def _action_build(manifest: dict, args) -> int:
    attr = manifest.get("installerImageAttr") or ".#packages.x86_64-linux.installer-img"
    out_link = "/tmp/medinix-installer-result"
    proc = subprocess.run(
        ["nix", "build", attr, "-o", out_link],
        capture_output=bool(args.json),
        text=bool(args.json),
        check=False,
    )
    if proc.returncode != 0:
        detail = f": {proc.stderr.strip()}" if args.json and proc.stderr else ""
        raise HostctlError(EXIT_ERR, f"nix build failed{detail}")
    raw = Path(out_link) / "medinix-installer.raw"
    if not raw.exists():
        raise HostctlError(EXIT_ERR, f"Built installer image missing: {raw}")
    size = raw.stat().st_size
    text_lines = [
        f"Attr: {attr}",
        f"Symlink: {raw}",
        f"Path: {os.path.realpath(raw)}",
        f"Size: {size} bytes",
    ]
    emit(
        {"attr": attr, "symlink": str(raw), "path": os.path.realpath(raw), "size_bytes": size},
        as_json=args.json,
        text_lines=text_lines,
    )
    return EXIT_OK


def _action_flash(args) -> int:
    if not args.device:
        raise HostctlError(EXIT_USAGE, "Argument --device is required for flash")
    dev = _assert_usb_device(args.device)
    image = args.image or DEFAULT_IMAGE
    if not Path(image).is_file():
        raise HostctlError(EXIT_ERR, f"Installer image not found: {image}")
    require_mutation_confirm(f"flash {image} to USB device {dev}", yes=args.yes)
    with host_lock("usb"):
        proc = _run_capture(["lsblk", "-nrp", "-o", "NAME,MOUNTPOINTS", dev])
        if proc.returncode == 0:
            for line in (proc.stdout or "").splitlines():
                parts = line.split(None, 1)
                if len(parts) == 2 and parts[1].strip():
                    part = parts[0].strip()
                    unmount = subprocess.run([*_sudo_prefix(), "umount", part], check=False)
                    if unmount.returncode != 0:
                        raise HostctlError(EXIT_ERR, f"Failed to unmount {part}")
        dd_cmd = [
            *_sudo_prefix(),
            "dd",
            f"if={image}",
            f"of={dev}",
            "bs=4M",
            "status=progress",
            "conv=fsync",
            "oflag=sync",
        ]
        if args.json:
            dd = subprocess.run(dd_cmd, capture_output=True, text=True, check=False)
        else:
            dd = subprocess.run(dd_cmd, check=False)
        if dd.returncode != 0:
            detail = f": {dd.stderr.strip()}" if args.json and dd.stderr else ""
            raise HostctlError(EXIT_ERR, f"dd failed{detail}")
        subprocess.run([*_sudo_prefix(), "partprobe", dev], check=False)
        try:
            subprocess.run([*_sudo_prefix(), "udevadm", "settle", "--timeout=10"], check=False)
        except OSError:
            pass
        label_proc = _run_capture(["lsblk", "-nr", "-o", "LABEL", dev])
        labels = {line.strip() for line in (label_proc.stdout or "").splitlines() if line.strip()}
        missing = [lbl for lbl in (ESP_LABEL, CFG_LABEL) if lbl not in labels]
        if label_proc.returncode != 0 or missing:
            raise HostctlError(EXIT_ERR, f"Missing expected labels {', '.join(missing) or 'unknown'} on {dev}")
    _ensure_join_key_on_device(dev, rotate=bool(getattr(args, "rotate_join_key", False)))
    sorted_labels = sorted(labels)
    text_lines = [
        f"Flashed {image} to {dev}",
        f"Labels: {', '.join(sorted_labels)}",
        "Status: FLASHED",
    ]
    emit(
        {"device": dev, "image": image, "labels": sorted_labels, "status": "FLASHED"},
        as_json=args.json,
        text_lines=text_lines,
    )
    return EXIT_OK


def _action_wifi(args) -> int:
    if not args.device or not args.ssid:
        raise HostctlError(EXIT_USAGE, "Arguments --device and --ssid are required for wifi")
    if "/" in args.ssid or "\x00" in args.ssid:
        raise HostctlError(EXIT_USAGE, f"Invalid SSID: {args.ssid!r}")
    _find_cfg_partition(args.device)
    psk = _read_secret(f"Passphrase for {args.ssid}: ")
    if not psk:
        raise HostctlError(EXIT_USAGE, "Empty passphrase")
    filename = f"{args.ssid}.psk"
    content = f"[Security]\nPassphrase={psk}\n".encode("utf-8")
    part = _write_cfg_file(args.device, filename, content)
    _ensure_join_key_on_device(args.device, rotate=bool(getattr(args, "rotate_join_key", False)))
    text_lines = [
        f"Device: {args.device}",
        f"Partition: {part}",
        f"SSID: {args.ssid}",
        f"File: {filename}",
        "Status: WRITTEN",
    ]
    emit(
        {"device": args.device, "partition": part, "ssid": args.ssid, "file": filename, "status": "WRITTEN"},
        as_json=args.json,
        text_lines=text_lines,
    )
    return EXIT_OK


def _action_token(args) -> int:
    if not args.device:
        raise HostctlError(EXIT_USAGE, "Argument --device is required for token")
    _find_cfg_partition(args.device)
    tok = _read_secret("GitHub Read-Only PAT: ")
    if not tok:
        raise HostctlError(EXIT_USAGE, "Empty token")
    filename = "github-token"
    content = f"{tok}\n".encode("utf-8")
    part = _write_cfg_file(args.device, filename, content)
    _ensure_join_key_on_device(args.device, rotate=bool(getattr(args, "rotate_join_key", False)))
    text_lines = [
        f"Device: {args.device}",
        f"Partition: {part}",
        f"File: {filename}",
        "Status: WRITTEN",
    ]
    emit(
        {"device": args.device, "partition": part, "file": filename, "status": "WRITTEN"},
        as_json=args.json,
        text_lines=text_lines,
    )
    return EXIT_OK


def _action_authorized_keys(args) -> int:
    if not args.device:
        raise HostctlError(EXIT_USAGE, "Argument --device is required for authorized-keys")
    key_file = getattr(args, "authorized_keys_file", None)
    if not key_file:
        raise HostctlError(EXIT_USAGE, "Argument --authorized-keys-file is required for authorized-keys")
    _find_cfg_partition(args.device)
    src = Path(key_file)
    if not src.is_file():
        raise HostctlError(EXIT_USAGE, f"Authorized-keys file not found: {src}")
    data = src.read_text(encoding="utf-8").strip()
    if not data:
        raise HostctlError(EXIT_USAGE, "Authorized-keys file is empty")
    content = (data + "\n").encode("utf-8")
    part = _write_cfg_file(args.device, "authorized_keys", content)
    _ensure_join_key_on_device(args.device, rotate=bool(getattr(args, "rotate_join_key", False)))
    text_lines = [
        f"Device: {args.device}",
        f"Partition: {part}",
        "File: authorized_keys",
        "Status: WRITTEN",
    ]
    emit(
        {
            "device": args.device,
            "partition": part,
            "file": "authorized_keys",
            "status": "WRITTEN",
        },
        as_json=args.json,
        text_lines=text_lines,
    )
    return EXIT_OK


def _action_join_key(args) -> int:
    if not args.device:
        raise HostctlError(EXIT_USAGE, "Argument --device is required for join-key")
    rotate = bool(getattr(args, "rotate_join_key", False))
    part, created = _ensure_join_key_on_device(args.device, rotate=rotate)
    text_lines = [
        f"Device: {args.device}",
        f"Partition: {part}",
        f"File: {JOIN_KEY_FILENAME}",
        f"Created: {created}",
    ]
    emit(
        {"device": args.device, "partition": part, "file": JOIN_KEY_FILENAME, "created": created},
        as_json=args.json,
        text_lines=text_lines,
    )
    return EXIT_OK


def run_usb(manifest: dict, args) -> int:
    action = args.action
    if action == "list":
        return _action_list(args)
    if action == "build":
        return _action_build(manifest, args)
    if action == "flash":
        return _action_flash(args)
    if action == "wifi":
        return _action_wifi(args)
    if action == "token":
        return _action_token(args)
    if action == "join-key":
        return _action_join_key(args)
    if action == "authorized-keys":
        return _action_authorized_keys(args)
    raise HostctlError(EXIT_USAGE, f"Unknown usb action: {action}")
