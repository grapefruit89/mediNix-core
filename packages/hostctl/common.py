"""Shared helpers for the medinix host control CLI."""

import fcntl
import json
import os
import subprocess
import sys
from contextlib import contextmanager
from pathlib import Path
from typing import Any, Iterable, Optional

EXIT_OK = 0
EXIT_ERR = 1
EXIT_USAGE = 2
EXIT_DEGRADED = 3


class HostctlError(Exception):
    def __init__(self, code: int, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


def load_manifest() -> dict:
    path = os.environ.get("MEDINIX_HOSTCTL_MANIFEST")
    if not path:
        raise HostctlError(EXIT_USAGE, "MEDINIX_HOSTCTL_MANIFEST is not set")
    try:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, json.JSONDecodeError) as exc:
        raise HostctlError(EXIT_ERR, f"Unable to load manifest: {exc}") from exc
    if not isinstance(data, dict):
        raise HostctlError(EXIT_ERR, "Manifest root must be an object")
    return data


def get_host(manifest: dict, host_name: str) -> dict:
    hosts = manifest.get("hosts")
    if not isinstance(hosts, dict) or host_name not in hosts:
        raise HostctlError(EXIT_USAGE, f"Unknown host: {host_name}")
    host_cfg = hosts[host_name]
    if not isinstance(host_cfg, dict):
        raise HostctlError(EXIT_USAGE, f"Invalid host config: {host_name}")
    return host_cfg


def resolve_ssh_key(host_cfg: dict) -> str:
    raw = os.environ.get("SSH_KEY") or host_cfg.get("sshKey") or "~/.ssh/id_ed25519_nixos"
    key = os.path.expanduser(os.path.expandvars(str(raw)))
    if not Path(key).is_file():
        raise HostctlError(EXIT_ERR, f"SSH key not found: {key}")
    return key


def resolve_target(host_cfg: dict) -> str:
    targets = host_cfg.get("targets") or []
    if len(targets) == 1:
        return str(targets[0])
    if not targets:
        raise HostctlError(EXIT_ERR, "No targets configured")
    for target in targets:
        ping_cmd = ["ping", "-c1", "-W1", str(target)]
        result = subprocess.run(ping_cmd, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL, check=False)
        if result.returncode == 0:
            return str(target)
    raise HostctlError(EXIT_ERR, "No reachable target")


def ssh_base_args(host_cfg: dict, ip: str, fresh: bool = False) -> list[str]:
    key = resolve_ssh_key(host_cfg)
    user = host_cfg.get("user", "root")
    port = int(host_cfg.get("port", 22))
    args = ["ssh", "-F", "/dev/null", "-i", key, "-o", "BatchMode=yes",
            "-o", "StrictHostKeyChecking=accept-new",
            "-o", "IdentitiesOnly=yes", "-o", "ConnectTimeout=5",
            "-p", str(port)]
    if fresh:
        args += ["-o", "ControlMaster=no", "-o", "ControlPath=none"]
    args.append(f"{user}@{ip}")
    return args


def run_ssh(host_cfg: dict, ip: str, remote_cmd: str,
            stdin_bytes: Optional[bytes] = None, fresh: bool = False,
            check: bool = False) -> subprocess.CompletedProcess:
    args = ssh_base_args(host_cfg, ip, fresh=fresh) + [remote_cmd]
    return subprocess.run(args, input=stdin_bytes,
                          capture_output=True, check=check)


def nix_sshopts(host_cfg: dict) -> str:
    key = resolve_ssh_key(host_cfg)
    port = int(host_cfg.get("port", 22))
    return (f"-F /dev/null -i {key} -p {port} -o BatchMode=yes "
            "-o StrictHostKeyChecking=accept-new -o IdentitiesOnly=yes "
            "-o ConnectTimeout=5 -o ControlMaster=auto "
            "-o ControlPath=/tmp/medinix-ssh-%r@%h:%p -o ControlPersist=5m")


def require_mutation_confirm(action_desc: str, yes: bool = False) -> None:
    if yes:
        return
    if not sys.stdin.isatty():
        raise HostctlError(EXIT_USAGE, "Non-TTY mutation requires --yes")
    answer = input(f"Confirm {action_desc}? [y/N]: ").strip().lower()
    if answer not in ("y", "yes"):
        raise HostctlError(EXIT_USAGE, "Aborted")


@contextmanager
def host_lock(host_name: str):
    lock_dir = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "medinix-hostctl"
    lock_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(lock_dir, 0o700)
    lock_path = lock_dir / f"{host_name}.lock"
    fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
    locked = False
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            locked = True
        except BlockingIOError:
            raise HostctlError(EXIT_USAGE, f"Host {host_name} is locked") from None
        yield
    finally:
        if locked:
            fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)


def emit(data: Any, as_json: bool = False,
         text_lines: Optional[Iterable[str]] = None) -> None:
    if as_json:
        print(json.dumps(data, separators=(",", ":"), ensure_ascii=False))
        return
    if text_lines is None:
        return
    if isinstance(text_lines, str):
        print(text_lines)
        return
    for line in text_lines:
        print(line)
