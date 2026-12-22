import os
import shlex
import shutil
import subprocess
import tempfile
from pathlib import Path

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


def _local_flake_dir(flake_ref):
    """Liefert das lokale Flake-Verzeichnis, falls flake_ref ein Pfad ist."""
    ref = flake_ref.strip()
    if ref.startswith("path:"):
        ref = ref[len("path:") :]
    elif ":" in ref:
        return None
    path = Path(ref).expanduser()
    if path.is_file():
        path = path.parent
    if not (path / "flake.nix").is_file():
        return None
    return path.resolve()


def _refresh_flake(flake_ref):
    """Zieht die Flake-Inputs vor dem Build auf den aktuellen Stand.

    Latest-first: Der Lock wird bei jedem Deploy aktualisiert, statt an einem
    alten Stand haengen zu bleiben. Notausgang fuer reproduzierbare Builds:
    MEDINIX_HOSTCTL_NO_FLAKE_UPDATE=1.
    """
    disabled = os.environ.get("MEDINIX_HOSTCTL_NO_FLAKE_UPDATE", "")
    if disabled.strip().lower() in ("1", "true", "yes", "on"):
        return
    path = _local_flake_dir(flake_ref)
    if path is None:
        return
    proc = subprocess.run(
        ["nix", "flake", "update"],
        cwd=str(path),
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise HostctlError(
            EXIT_ERR,
            f"nix flake update failed in {path} (rc={proc.returncode}): "
            f"{_short_error(proc)}",
        )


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


def _short_error(proc, limit=800):
    raw = proc.stderr or proc.stdout or ""
    if isinstance(raw, bytes):
        raw = raw.decode("utf-8", "replace")
    text = raw.strip()
    if len(text) <= limit:
        return text
    return "…" + text[-limit:]


def _decrypt_signing_key(host_cfg):
    encrypted_raw = (
        os.environ.get("MEDINIX_SIGNING_KEY_ENC")
        or host_cfg.get("signingKeyEncrypted")
        or ""
    )
    encrypted = os.path.expanduser(os.path.expandvars(str(encrypted_raw)))
    key_name = (
        os.environ.get("MEDINIX_SIGNING_KEY_NAME")
        or host_cfg.get("signingKeyName")
        or ""
    )
    if not encrypted or not os.path.isfile(encrypted):
        raise HostctlError(
            EXIT_ERR, f"signing key file not found: {encrypted or '<unset>'}"
        )
    if encrypted.endswith(".gpg"):
        gpg = shutil.which("gpg")
        if gpg is None:
            raise HostctlError(EXIT_ERR, "gpg not found in PATH")
        gnupg_home = os.environ.get("MEDINIX_SIGNING_GNUPGHOME") or os.path.join(
            os.path.dirname(encrypted), "gnupg"
        )
        proc = subprocess.run(
            [
                gpg,
                "--homedir",
                gnupg_home,
                "--batch",
                "--quiet",
                "--yes",
                "--decrypt",
                encrypted,
            ],
            capture_output=True,
            check=False,
        )
    else:
        if not key_name:
            raise HostctlError(
                EXIT_ERR,
                "signing key name missing: set MEDINIX_SIGNING_KEY_NAME or host signingKeyName",
            )
        creds = shutil.which("systemd-creds")
        if creds is None:
            raise HostctlError(EXIT_ERR, "systemd-creds not found in PATH")
        cmd = [creds, "decrypt", f"--name={key_name}", encrypted, "-"]
        if os.geteuid() != 0:
            sudo = shutil.which("sudo")
            if sudo is not None:
                probe = subprocess.run(
                    [sudo, "-n", "true"], capture_output=True, check=False
                )
                if probe.returncode == 0:
                    cmd = [sudo, "-n", *cmd]
        proc = subprocess.run(cmd, capture_output=True, check=False)
    if proc.returncode != 0:
        err = (proc.stderr or b"").decode("utf-8", "replace").strip()
        raise HostctlError(
            EXIT_ERR,
            f"signing key decrypt failed (rc={proc.returncode}): {err[:300]}",
        )
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()
    os.makedirs(runtime_dir, mode=0o700, exist_ok=True)
    fd, path = tempfile.mkstemp(prefix="medinix-sign-", dir=runtime_dir)
    try:
        os.chmod(path, 0o600)
        with os.fdopen(fd, "wb") as handle:
            handle.write(proc.stdout)
    except BaseException:
        try:
            os.unlink(path)
        except FileNotFoundError:
            pass
        raise
    return path


def _signed_switch(host_cfg, args, ip, flake_ref):
    host_name = args.host
    as_json = bool(getattr(args, "json", False))
    user = _target_user(host_cfg)
    installable = (
        f"{flake_ref}#nixosConfigurations.{host_name}.config.system.build.toplevel"
    )

    build = subprocess.run(
        ["nix", "build", "--no-link", "--print-out-paths", installable],
        env=_env(host_cfg),
        capture_output=True,
        text=True,
        check=False,
    )
    if build.returncode != 0:
        raise HostctlError(
            EXIT_ERR,
            f"nix build failed on {host_name} (rc={build.returncode}): "
            f"{_short_error(build)}",
        )
    drv = (_text(build).strip().splitlines() or [""])[-1].strip()
    if not drv.startswith("/nix/store/"):
        raise HostctlError(
            EXIT_ERR, f"unexpected nix build output on {host_name}: {drv!r}"
        )

    key_path = _decrypt_signing_key(host_cfg)
    try:
        sign = subprocess.run(
            ["nix", "store", "sign", "--key-file", key_path, "--recursive", drv],
            env=_env(host_cfg),
            capture_output=True,
            text=True,
            check=False,
        )
        if sign.returncode != 0:
            raise HostctlError(
                EXIT_ERR,
                f"nix store sign failed (rc={sign.returncode}): {_short_error(sign)}",
            )
    finally:
        try:
            os.unlink(key_path)
        except FileNotFoundError:
            pass

    copy = subprocess.run(
        ["nix", "copy", "--to", f"ssh://{user}@{ip}", drv],
        env=_env(host_cfg),
        capture_output=True,
        text=True,
        check=False,
    )
    if copy.returncode != 0:
        raise HostctlError(
            EXIT_ERR,
            f"nix copy failed to {ip} (rc={copy.returncode}): {_short_error(copy)}",
        )

    activate = run_ssh(
        host_cfg,
        ip,
        f"sudo /run/current-system/sw/bin/medinix-activate {shlex.quote(drv)}",
        check=False,
    )
    activation_rc = activate.returncode
    activation_detail = _short_error(activate) or _text(activate).strip()

    # Der SSH-Rueckgabecode der Aktivierung ist nicht allein massgeblich:
    # switch-to-configuration kann die Verbindung kappen oder mit rc != 0
    # enden, obwohl das neue System bereits aktiv ist. Deshalb immer frisch
    # pruefen und bei passendem System den Dead-Man-Timer bestaetigen.
    fresh = run_ssh(
        host_cfg, ip, "readlink -f /run/current-system", fresh=True, check=False
    )
    fresh_system = _text(fresh).strip()
    fresh_ok = fresh.returncode == 0 and fresh_system == drv
    confirmed = False
    if fresh_ok:
        confirm = run_ssh(
            host_cfg,
            ip,
            "sudo /run/current-system/sw/bin/medinix-confirm-deploy",
            fresh=True,
            check=False,
        )
        confirmed = confirm.returncode == 0

    data = {
        "host": host_name,
        "target": ip,
        "action": "switch",
        "signed": True,
        "system": drv,
        "activation_rc": activation_rc,
        "activated": fresh_ok,
        "fresh_ssh_ok": fresh_ok,
        "fresh_system": fresh_system,
        "confirmed": confirmed,
        "degraded": not confirmed,
    }
    if activation_rc != 0:
        data["activation_error"] = activation_detail
    if confirmed:
        text_lines = [
            f"signed deploy complete on {host_name}",
            f"system: {drv}",
            "dead-man timer confirmed and disarmed",
        ]
        if activation_rc != 0:
            text_lines.insert(
                1,
                f"activation command returned rc={activation_rc}; "
                "fresh system check confirmed the switch",
            )
    elif not fresh_ok:
        text_lines = [
            f"signed activation failed on {host_name} (rc={activation_rc}): "
            f"{activation_detail}",
            f"fresh system check: rc={fresh.returncode} "
            f"system={fresh_system or 'unreachable'}",
            "dead-man timer, if armed, remains active",
        ]
    else:
        text_lines = [
            f"signed deploy activated on {host_name} but confirm failed",
            "dead-man timer remains armed for automatic rollback",
        ]
    emit(data, as_json=as_json, text_lines=text_lines)
    return EXIT_OK if confirmed else EXIT_ERR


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

    _refresh_flake(flake_ref)

    if action == "dry-activate":
        proc = _run_rebuild("dry-activate", host_cfg, args, ip, flake_ref)
        return EXIT_OK if proc.returncode == 0 else EXIT_ERR

    if action in ("test", "boot", "switch"):
        require_mutation_confirm(
            f"deploy {action} on {args.host}",
            yes=getattr(args, "yes", False),
        )
        with host_lock(args.host):
            if action == "switch" and host_cfg.get("signedDeploy"):
                return _signed_switch(host_cfg, args, ip, flake_ref)
            proc = _run_rebuild(action, host_cfg, args, ip, flake_ref)
        return EXIT_OK if proc.returncode == 0 else EXIT_ERR

    if action == "safe-switch":
        return _safe_switch(host_cfg, args, ip, flake_ref)

    raise HostctlError(EXIT_USAGE, f"unknown deploy action: {action}")
