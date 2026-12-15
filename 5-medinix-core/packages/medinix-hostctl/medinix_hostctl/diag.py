"""Host diagnostics: UID drift, UID mutation, security audit and VPN checks."""

import re
import shlex

from .common import (
    EXIT_DEGRADED, EXIT_ERR, EXIT_OK, EXIT_USAGE, HostctlError, emit, get_host,
    host_lock, require_mutation_confirm, resolve_target, run_ssh,
)
from .diag_vpn import cmd_vpn_leak_test


def _text(out):
    raw = out.stdout if hasattr(out, "stdout") else out
    if isinstance(raw, bytes):
        return raw.decode("utf-8", errors="replace")
    return "" if raw is None else str(raw)


def _shared_group(cfg):
    raw = cfg.get("sharedGroup", "media")
    if isinstance(raw, dict):
        gid = raw.get("gid", raw.get("expected_gid", 5000))
        return str(raw.get("name", "media")), int(gid)
    gid = cfg.get("sharedGroupGid", cfg.get("sharedGid", 5000))
    return str(raw or "media"), int(gid)


def _status(actual, expected):
    if actual is None:
        return "MISSING"
    return "OK" if actual == expected else "DRIFT"


def cmd_uid_check(host_cfg, ip, args):
    entries = host_cfg.get("expectedUids", [])
    shared_required = bool(host_cfg.get("sharedGroupRequired"))
    group_name, group_gid = _shared_group(host_cfg)
    script = []
    for entry in entries:
        name = shlex.quote(str(entry["name"]))
        script.append(
            f"printf '%s\\t%s\\n' {name} "
            f"\"$(id -u {name} 2>/dev/null || echo MISSING)\""
        )
    if shared_required:
        group = shlex.quote(group_name)
        script.append(
            "printf '__shared_group__\\t%s\\n' "
            f"\"$(getent group {group} | cut -d: -f3)\""
        )
    out = run_ssh(host_cfg, ip, "bash -s", stdin_bytes=("\n".join(script) + "\n").encode())
    if out.returncode != 0:
        raise HostctlError(EXIT_ERR, f"diag SSH failed on {args.host}: rc={out.returncode}")
    values = {}
    for line in _text(out).splitlines():
        if "\t" in line:
            key, value = line.split("\t", 1)
            values[key] = value.strip()
    services = []
    for entry in entries:
        name = str(entry["name"])
        expected = int(entry["uid"])
        raw = values.get(name, "")
        actual = int(raw) if raw.isdigit() else None
        services.append({
            "name": name, "expected_uid": expected,
            "actual_uid": actual, "status": _status(actual, expected),
        })
    shared_group = None
    if shared_required:
        raw = values.get("__shared_group__", "")
        actual = int(raw) if raw.isdigit() else None
        shared_group = {
            "name": group_name, "expected_gid": group_gid,
            "actual_gid": actual, "status": _status(actual, group_gid),
        }
    drift = any(s["status"] != "OK" for s in services) or (
        shared_group is not None and shared_group["status"] != "OK"
    )
    lines = [
        f"{s['name']}: expected={s['expected_uid']} actual={s['actual_uid']} {s['status']}"
        for s in services
    ]
    if shared_group is not None:
        lines.append(
            f"{shared_group['name']}: expected_gid={shared_group['expected_gid']} "
            f"actual_gid={shared_group['actual_gid']} {shared_group['status']}"
        )
    emit(
        {"host": args.host, "target": ip, "shared_group": shared_group,
         "services": services, "drift": drift},
        as_json=args.json,
        text_lines=lines,
    )
    return EXIT_DEGRADED if drift else EXIT_OK


def cmd_uid_apply(host_cfg, ip, args):
    require_mutation_confirm(f"uid-apply on {args.host}", yes=args.yes)
    entries = host_cfg.get("expectedUids", [])
    shared_required = bool(host_cfg.get("sharedGroupRequired"))
    group_name, group_gid = _shared_group(host_cfg)
    script = ["set +e"]
    for entry in entries:
        unit = entry.get("unit")
        if unit:
            script.append(f"systemctl stop {shlex.quote(str(unit))} || true")
    if shared_required:
        group = shlex.quote(group_name)
        script.append(
            f"if getent group {group} >/dev/null; then "
            f"groupmod -g {group_gid} {group}; else groupadd -g {group_gid} {group}; fi"
        )
    for entry in entries:
        name = str(entry["name"])
        uid = int(entry["uid"])
        group = group_gid if shared_required else uid
        qname = shlex.quote(name)
        script.append(f"if id -u {qname} >/dev/null 2>&1; then")
        script.append(f"  usermod -u {uid} {qname}")
        state = entry.get("stateDir")
        if state:
            qstate = shlex.quote(str(state))
            script.append(f"  [ -e {qstate} ] && chown -R {uid}:{group} {qstate}")
        cache = shlex.quote("/var/cache/" + name)
        script.append(f"  [ -e {cache} ] && chown -R {uid}:{group} {cache}")
        script.append("fi")
    for entry in entries:
        unit = entry.get("unit")
        if unit:
            script.append(f"systemctl start {shlex.quote(str(unit))} || true")
    with host_lock(args.host):
        run_ssh(
            host_cfg, ip, "sudo -n bash -s",
            stdin_bytes=("\n".join(script) + "\n").encode(),
        )
    return cmd_uid_check(host_cfg, ip, args)


def cmd_security_audit(host_cfg, ip, args):
    active = host_cfg.get("activeUnits", [])
    if not active:
        emit(
            {"host": args.host, "target": ip, "units": []},
            as_json=args.json,
            text_lines=["No active units"],
        )
        return EXIT_OK
    active_set = {str(u) if str(u).endswith(".service") else f"{u}.service" for u in active}
    out = run_ssh(
        host_cfg, ip,
        "systemd-analyze security --no-pager 2>/dev/null || true",
    )
    if out.returncode != 0:
        raise HostctlError(EXIT_ERR, f"diag SSH failed on {args.host}: rc={out.returncode}")
    parsed = []
    for line in _text(out).splitlines():
        match = re.match(r"^\s*(\S+\.service)\s+([0-9.]+)\s+(\S+)", line)
        if match and match.group(1) in active_set:
            parsed.append({
                "unit": match.group(1),
                "exposure": float(match.group(2)),
                "predicate": match.group(3),
            })
    parsed.sort(key=lambda item: item["unit"])
    lines = [f"{u['unit']}: {u['exposure']} {u['predicate']}" for u in parsed]
    emit(
        {"host": args.host, "target": ip, "units": parsed},
        as_json=args.json,
        text_lines=lines,
    )
    return EXIT_OK


def run_diag(manifest, args):
    host_cfg = get_host(manifest, args.host)
    ip = resolve_target(host_cfg)
    action = (
        getattr(args, "action", None)
        or getattr(args, "command", None)
        or getattr(args, "cmd", None)
        or getattr(args, "diag_command", None)
        or getattr(args, "subcommand", None)
    )
    if action == "uid-check":
        return cmd_uid_check(host_cfg, ip, args)
    if action == "uid-apply":
        return cmd_uid_apply(host_cfg, ip, args)
    if action == "security-audit":
        return cmd_security_audit(host_cfg, ip, args)
    if action == "vpn-leak-test":
        return cmd_vpn_leak_test(host_cfg, ip, args)
    raise HostctlError(EXIT_USAGE, f"unknown diagnostic command: {action!r}")
