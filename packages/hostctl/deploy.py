import os
import shlex
import subprocess

from .common import (
    EXIT_DEGRADED,
    EXIT_ERR,
    EXIT_OK,
    EXIT_USAGE,
    HostctlError,
    emit,
    get_host,
    host_lock,
    nix_sshopts,
    require_mutation_confirm,
    resolve_target,
    run_ssh,
)


def _text(proc):
    raw = proc.stdout or ""
    if isinstance(raw, bytes):
        raw = raw.decode("utf-8", "replace")
    return raw


def _env(host_cfg):
    env = os.environ.copy()
    env["NIX_SSHOPTS"] = nix_sshopts(host_cfg)
    return env


def _target_user(host_cfg):
    return (
        host_cfg.get("user")
        or host_cfg.get("sshUser")
        or host_cfg.get("targetUser")
        or "root"
    )


def _rebuild_cmd(action, flake_ref, host_name, user, ip):
    return [
        "nixos-rebuild",
        action,
        "--flake",
        f"{flake_ref}#{host_name}",
        "--target-host",
        f"{user}@{ip}",
        "--use-remote-sudo",
        "--fast",
    ]


def _run_rebuild(action, host_cfg, args, ip, flake_ref):
    user = _target_user(host_cfg)
    cmd = _rebuild_cmd(action, flake_ref, args.host, user, ip)
    as_json = bool(getattr(args, "json", False))
    proc = subprocess.run(
        cmd,
        env=_env(host_cfg),
        capture_output=as_json,
        text=True,
        check=False,
    )
    if as_json:
        emit(
            {
                "host": args.host,
                "target": ip,
                "action": action,
                "rc": proc.returncode,
                "stdout": proc.stdout or "",
                "stderr": proc.stderr or "",
            },
            as_json=True,
        )
    return proc


def _status(host_cfg, args, ip):
    units = list(host_cfg.get("activeUnits", []))
    lines = [
        'echo "SYSTEM=$(readlink -f /run/current-system)"',
        'echo "VER=$(nixos-version 2>/dev/null || echo unknown)"',
        'echo "KERN=$(uname -r)"',
        'echo "FAILED_BEGIN"',
        "systemctl --failed --no-legend --plain | awk '{print $1}'",
        'echo "FAILED_END"',
    ]
    for unit in units:
        q = shlex.quote(unit)
        lines.append(f'echo "UNIT=$(systemctl is-active {q} 2>/dev/null || true)"')
    proc = run_ssh(host_cfg, ip, "\n".join(lines), check=False)
    if proc.returncode != 0:
        raise HostctlError(
            EXIT_ERR,
            f"status SSH check failed on {args.host}: rc={proc.returncode}",
        )
    system = "unknown"
    version = "unknown"
    kernel = "unknown"
    failed_units = []
    unit_values = []
    in_failed = False
    for line in _text(proc).splitlines():
        line = line.strip()
        if line == "FAILED_BEGIN":
            in_failed = True
        elif line == "FAILED_END":
            in_failed = False
        elif in_failed:
            if line:
                failed_units.append(line)
        elif line.startswith("SYSTEM="):
            system = line.split("=", 1)[1]
        elif line.startswith("VER="):
            version = line.split("=", 1)[1]
        elif line.startswith("KERN="):
            kernel = line.split("=", 1)[1]
        elif line.startswith("UNIT="):
            unit_values.append(line.split("=", 1)[1])
    unit_map = {}
    for idx, unit in enumerate(units):
        value = unit_values[idx] if idx < len(unit_values) else ""
        unit_map[unit] = value or "unknown"
    degraded = bool(failed_units)
    data = {
        "host": args.host,
        "target": ip,
        "role": host_cfg.get("role"),
        "system": system,
        "version": version,
        "kernel": kernel,
        "failed_units": failed_units,
        "units": unit_map,
        "degraded": degraded,
    }
    text_lines = [
        f"host: {args.host} target: {ip} role: {host_cfg.get('role')}",
        f"system: {system}",
        f"version: {version} kernel: {kernel}",
        f"units: {unit_map}",
        f"failed: {failed_units}",
    ]
    emit(data, as_json=bool(getattr(args, "json", False)), text_lines=text_lines)
    return EXIT_DEGRADED if degraded else EXIT_OK


def _safe_switch(host_cfg, args, ip, flake_ref):
    host_name = args.host
    as_json = bool(getattr(args, "json", False))
    grace = getattr(args, "grace", 90)
    require_mutation_confirm(
        f"deploy safe-switch (grace={grace}s) on {host_name}",
        yes=getattr(args, "yes", False),
    )
    with host_lock(host_name):
        prev_proc = run_ssh(
            host_cfg,
            ip,
            "readlink -f /nix/var/nix/profiles/system",
            check=False,
        )
        prev = _text(prev_proc).strip()
        if prev_proc.returncode != 0 or not prev.startswith("/nix/store/"):
            raise HostctlError(
                EXIT_ERR,
                f"invalid previous system on {host_name}: {prev!r}",
            )

        switch_bin = prev + "/bin/switch-to-configuration"
        rollback = (
            "nix-env -p /nix/var/nix/profiles/system --set "
            f"{shlex.quote(prev)} && {shlex.quote(switch_bin)} switch"
        )
        arm_cmd = (
            "sudo -n systemctl stop medinix-rollback.timer 2>/dev/null || true; "
            f"sudo -n systemd-run --unit=medinix-rollback "
            f"--on-active={grace}s /bin/sh -c {shlex.quote(rollback)}"
        )
        armed = run_ssh(host_cfg, ip, arm_cmd, check=False)
        if armed.returncode != 0:
            raise HostctlError(
                EXIT_ERR,
                f"failed to arm rollback timer on {host_name}",
            )

        rebuild = _run_rebuild("switch", host_cfg, args, ip, flake_ref)
        rebuild_rc = rebuild.returncode

        fresh = run_ssh(host_cfg, ip, "echo fresh-ssh-ok", fresh=True, check=False)
        fresh_ok = fresh.returncode == 0 and "fresh-ssh-ok" in _text(fresh)

        if not fresh_ok:
            data = {
                "host": host_name,
                "target": ip,
                "action": "safe-switch",
                "previous_system": prev,
                "rebuild_rc": rebuild_rc,
                "rollback_disarmed": False,
                "failed_units": [],
                "degraded": True,
            }
            text_lines = [
                f"fresh SSH check failed on {host_name}",
                f"host will automatically roll back to {prev} after {grace}s",
            ]
            emit(data, as_json=as_json, text_lines=text_lines)
            return EXIT_ERR

        disarm_cmd = (
            "sudo -n systemctl stop medinix-rollback.timer 2>/dev/null || true; "
            "sudo -n systemctl reset-failed medinix-rollback.timer "
            "medinix-rollback.service 2>/dev/null || true"
        )
        disarm = run_ssh(host_cfg, ip, disarm_cmd, check=False)
        rollback_disarmed = disarm.returncode == 0

        if rebuild_rc != 0 or not rollback_disarmed:
            data = {
                "host": host_name,
                "target": ip,
                "action": "safe-switch",
                "previous_system": prev,
                "rebuild_rc": rebuild_rc,
                "rollback_disarmed": rollback_disarmed,
                "failed_units": [],
                "degraded": True,
            }
            text_lines = [
                f"safe-switch failed on {host_name}: rebuild_rc={rebuild_rc} "
                f"rollback_disarmed={rollback_disarmed}"
            ]
            emit(data, as_json=as_json, text_lines=text_lines)
            return EXIT_ERR

        check = run_ssh(
            host_cfg,
            ip,
            "systemctl --failed --no-legend --plain | awk '{print $1}'",
            check=False,
        )
        if check.returncode != 0:
            raise HostctlError(
                EXIT_ERR,
                f"post-switch check failed on {host_name}: rc={check.returncode}",
            )
        failed_units = [ln.strip() for ln in _text(check).splitlines() if ln.strip()]
        degraded = bool(failed_units)
        data = {
            "host": host_name,
            "target": ip,
            "action": "safe-switch",
            "previous_system": prev,
            "rebuild_rc": rebuild_rc,
            "rollback_disarmed": rollback_disarmed,
            "failed_units": failed_units,
            "degraded": degraded,
        }
        text_lines = [
            f"safe-switch complete on {host_name}",
            f"previous_system: {prev}",
            f"failed_units: {failed_units}",
        ]
        emit(data, as_json=as_json, text_lines=text_lines)
        return EXIT_DEGRADED if degraded else EXIT_OK


def run_deploy(manifest: dict, args) -> int:
    action = getattr(args, "action", "status")
    flake_ref = (
        os.environ.get("MEDINIX_HOSTCTL_FLAKE_REF")
        or manifest.get("flakeRef")
        or "."
    )
    host_cfg = get_host(manifest, args.host)
    ip = resolve_target(host_cfg)

    if action == "status":
        return _status(host_cfg, args, ip)

    if action == "dry-activate":
        proc = _run_rebuild("dry-activate", host_cfg, args, ip, flake_ref)
        return EXIT_OK if proc.returncode == 0 else EXIT_ERR

    if action in ("test", "boot", "switch"):
        require_mutation_confirm(
            f"deploy {action} on {args.host}",
            yes=getattr(args, "yes", False),
        )
        with host_lock(args.host):
            proc = _run_rebuild(action, host_cfg, args, ip, flake_ref)
        return EXIT_OK if proc.returncode == 0 else EXIT_ERR

    if action == "safe-switch":
        return _safe_switch(host_cfg, args, ip, flake_ref)

    raise HostctlError(EXIT_USAGE, f"unknown deploy action: {action}")
