"""Secrets management for medinix-hostctl."""
from __future__ import annotations

import configparser
import re
import shlex
import sys
from pathlib import Path

from .common import (
    EXIT_ERR,
    EXIT_OK,
    EXIT_USAGE,
    HostctlError,
    emit,
    get_host,
    host_lock,
    require_mutation_confirm,
    resolve_target,
    run_ssh,
)

_NAME_RE = re.compile(r"[a-zA-Z0-9._-]+")


def _validate_name(name: str) -> None:
    if not isinstance(name, str) or not _NAME_RE.fullmatch(name):
        raise HostctlError(EXIT_USAGE, f"Invalid secret name: {name!r}")


def _out_text(res) -> str:
    out = res.stdout
    if isinstance(out, (bytes, bytearray)):
        return bytes(out).decode("utf-8", errors="replace")
    return out or ""


def _err_text(res) -> str:
    err = getattr(res, "stderr", "") or ""
    if isinstance(err, (bytes, bytearray)):
        err = bytes(err).decode("utf-8", errors="replace")
    return err.strip()


def _resolve_secret(
    host_cfg: dict, name: str, cred_name_override: str | None = None
) -> tuple[str, str]:
    required = host_cfg.get("secretsRequired", {}) or {}
    catalog = host_cfg.get("secretsCatalog", {}) or {}
    for secrets_required in (required, catalog):
        for key, entry in secrets_required.items():
            entry_path = entry.get("path", "")
            credential_name = entry.get("credentialName", "")
            if (
                key == name
                or credential_name == name
                or Path(entry_path).stem == name
            ):
                return entry_path, (cred_name_override or credential_name)
    _validate_name(name)
    secrets_dir = host_cfg.get("secretsDir", "/var/lib/medinix/secrets")
    return f"{secrets_dir}/{name}.encrypted", (cred_name_override or name)


def _require_name(args, action: str) -> str:
    name = getattr(args, "name", None)
    if not name:
        raise HostctlError(EXIT_USAGE, f"{action} requires --name")
    return name


def _run_list(host_cfg: dict, ip: str, args) -> int:
    secrets_dir = host_cfg.get("secretsDir", "/var/lib/medinix/secrets")
    secrets_required = host_cfg.get("secretsRequired", {}) or {}
    secrets_catalog = host_cfg.get("secretsCatalog", {}) or {}
    combined = dict(secrets_catalog)
    combined.update(secrets_required)
    cmd = f"sudo -n ls -1 {shlex.quote(secrets_dir)} 2>/dev/null || true"
    res = run_ssh(host_cfg, ip, cmd)
    if res.returncode != 0:
        raise HostctlError(EXIT_ERR, f"secrets list SSH failed on {args.host}: rc={res.returncode}")
    remote_names = [line.strip() for line in _out_text(res).splitlines() if line.strip()]
    remote_set = set(remote_names)

    items: list[dict] = []
    covered: set[str] = set()
    for key, entry in sorted(combined.items()):
        entry_path = entry.get("path", "")
        fname = Path(entry_path).name
        covered.add(fname)
        required = key in secrets_required
        items.append(
            {
                "key": key,
                "credentialName": entry.get("credentialName", ""),
                "path": entry_path,
                "service": entry.get("service", ""),
                "status": "SET" if fname in remote_set else "MISSING",
                "required": required,
            }
        )
    for fname in sorted(remote_set):
        if not fname.endswith(".encrypted") or fname in covered:
            continue
        stem = Path(fname).stem
        items.append(
            {
                "key": stem,
                "credentialName": stem,
                "path": f"{secrets_dir}/{fname}",
                "service": "",
                "status": "SET",
                "required": False,
            }
        )
    text_lines = [
        f"{'*' if item['required'] else ' '} {item['key']} [{item['status']}] {item['credentialName']}"
        for item in items
    ]
    emit(
        {"host": args.host, "secretsDir": secrets_dir, "secrets": items},
        as_json=getattr(args, "json", False),
        text_lines=text_lines,
    )
    return EXIT_OK


def _seal_upload(host_cfg: dict, ip: str, path: str, canon: str, payload: bytes) -> None:
    parent = shlex.quote(str(Path(path).parent))
    # systemd-creds default "auto" is not explicit enough: bind to host+TPM2
    # when a TPM resource manager exists, otherwise explicitly to the host key.
    inner = (
        "if [ -e /dev/tpmrm0 ]; then key=host+tpm2; else key=host; fi; "
        f"exec systemd-creds encrypt --name={shlex.quote(canon)} --with-key=\"$key\" - {shlex.quote(path)}"
    )
    cmd = (
        f"sudo -n install -d -m 0750 -o root -g medinix {parent} && "
        f"sudo -n sh -c {shlex.quote(inner)} && "
        f"sudo -n chown root:medinix {shlex.quote(path)} && "
        f"sudo -n chmod 0640 {shlex.quote(path)}"
    )
    res = run_ssh(host_cfg, ip, cmd, stdin_bytes=payload)
    if res.returncode != 0:
        detail = _err_text(res)
        raise HostctlError(EXIT_ERR, f"Failed to seal secret at {path}: {detail}")


def _run_seal(host_cfg: dict, ip: str, args) -> int:
    name = _require_name(args, "seal")
    require_mutation_confirm(
        f"seal secret {name} on {args.host}", yes=getattr(args, "yes", False)
    )
    with host_lock(args.host):
        payload = sys.stdin.buffer.read()
        if len(payload) == 0:
            raise HostctlError(EXIT_USAGE, "Secret value must be passed via stdin")
        path, canon = _resolve_secret(host_cfg, name, getattr(args, "cred_name", None))
        _validate_name(canon)
        _seal_upload(host_cfg, ip, path, canon, payload)
        emit(
            {
                "host": args.host,
                "key": name,
                "credentialName": canon,
                "path": path,
                "status": "SEALED",
            },
            as_json=getattr(args, "json", False),
            text_lines=[f"SEALED {name} -> {path} ({canon})"],
        )
    return EXIT_OK


def _run_decrypt(host_cfg: dict, ip: str, args) -> int:
    name = _require_name(args, "decrypt")
    if not sys.stdout.isatty():
        raise HostctlError(EXIT_USAGE, "Refusing to decrypt secret to non-TTY stdout")
    path, _ = _resolve_secret(host_cfg, name, getattr(args, "cred_name", None))
    res = run_ssh(host_cfg, ip, f"sudo -n systemd-creds decrypt {shlex.quote(path)} -")
    if res.returncode != 0:
        detail = _err_text(res)
        raise HostctlError(EXIT_ERR, f"Failed to decrypt secret {name}: {detail}")
    out = res.stdout
    data = bytes(out) if isinstance(out, (bytes, bytearray)) else (out or "").encode("utf-8")
    sys.stdout.buffer.write(data)
    sys.stdout.buffer.flush()
    return EXIT_OK


def _run_delete(host_cfg: dict, ip: str, args) -> int:
    name = _require_name(args, "delete")
    require_mutation_confirm(
        f"delete secret {name} on {args.host}", yes=getattr(args, "yes", False)
    )
    with host_lock(args.host):
        path, _ = _resolve_secret(host_cfg, name, getattr(args, "cred_name", None))
        res = run_ssh(host_cfg, ip, f"sudo -n rm -f {shlex.quote(path)}")
        if res.returncode != 0:
            detail = _err_text(res)
            raise HostctlError(EXIT_ERR, f"Failed to delete secret {name}: {detail}")
        emit(
            {"host": args.host, "key": name, "path": path, "status": "DELETED"},
            as_json=getattr(args, "json", False),
            text_lines=[f"DELETED {name} {path}"],
        )
    return EXIT_OK


def _pick_section(cp: configparser.ConfigParser, wanted: str):
    for section in cp.sections():
        if section.lower() == wanted.lower():
            return cp[section]
    return None


def _nix_str(value: str) -> str:
    escaped = (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("${", "\\${")
        .replace("\n", "\\n")
    )
    return f'"{escaped}"'


def _nix_list(value) -> str:
    if isinstance(value, str):
        value = [part.strip() for part in value.split(",") if part.strip()]
    return "[ " + " ".join(_nix_str(part) for part in value) + " ]"


def _parse_wg_conf(conf_path: str) -> dict:
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    cp.optionxform = str.lower
    try:
        with open(conf_path, "r", encoding="utf-8") as fh:
            cp.read_file(fh)
    except (OSError, configparser.Error) as exc:
        raise HostctlError(EXIT_USAGE, f"Cannot parse {conf_path}: {exc}") from exc
    iface = _pick_section(cp, "Interface")
    peer = _pick_section(cp, "Peer")
    private_key = (iface.get("privatekey", "") if iface else "").strip()
    if not private_key:
        raise HostctlError(EXIT_USAGE, "Missing Interface.PrivateKey in config")
    def opt(section, key: str) -> str:
        return (section.get(key, "") if section else "").strip()
    def csv(value: str) -> list[str]:
        return [part.strip() for part in value.split(",") if part.strip()]
    def positive_int(value: str, field: str) -> int | None:
        if not value:
            return None
        try:
            number = int(value)
        except ValueError as exc:
            raise HostctlError(EXIT_USAGE, f"Invalid {field} in WireGuard config: {value!r}") from exc
        if number <= 0:
            raise HostctlError(EXIT_USAGE, f"Invalid {field} in WireGuard config: {value!r}")
        return number
    return {
        "privateKey": private_key,
        "presharedKey": opt(peer, "presharedkey") or None,
        "address": csv(opt(iface, "address")),
        "dns": csv(opt(iface, "dns")),
        "listenPort": positive_int(opt(iface, "listenport"), "Interface.ListenPort"),
        "publicKey": opt(peer, "publickey"),
        "endpoint": opt(peer, "endpoint"),
        "allowedIPs": csv(opt(peer, "allowedips")),
        "persistentKeepalive": positive_int(opt(peer, "persistentkeepalive"), "Peer.PersistentKeepalive"),
    }


def _run_wg_import(host_cfg: dict, ip: str, args) -> int:
    conf_path = getattr(args, "conf", None)
    if not conf_path:
        raise HostctlError(EXIT_USAGE, "wg-import requires a config file")
    require_mutation_confirm(
        f"wg-import private key to {args.host}", yes=getattr(args, "yes", False)
    )
    with host_lock(args.host):
        parsed = _parse_wg_conf(conf_path)
        secrets_dir = host_cfg.get("secretsDir", "/var/lib/medinix/secrets")
        required = host_cfg.get("secretsRequired", {}) or {}
        catalog = host_cfg.get("secretsCatalog", {}) or {}
        vpn_entry = required.get("vpn-wg-private-key") or catalog.get("vpn-wg-private-key") or {}
        path = vpn_entry.get("path", f"{secrets_dir}/wg-key.encrypted")
        canon = vpn_entry.get("credentialName", "wg-private-key")
        _validate_name(canon)
        _seal_upload(host_cfg, ip, path, canon, parsed["privateKey"].encode("utf-8"))

        psk_path = None
        psk_canon = None
        if parsed["presharedKey"]:
            psk_entry = required.get("vpn-wg-preshared-key") or catalog.get("vpn-wg-preshared-key") or {}
            psk_path = psk_entry.get("path", f"{secrets_dir}/wg-psk.encrypted")
            psk_canon = psk_entry.get("credentialName", "wg-preshared-key")
            _validate_name(psk_canon)
            _seal_upload(host_cfg, ip, psk_path, psk_canon, parsed["presharedKey"].encode("utf-8"))

        interface_name = (host_cfg.get("vpn") or {}).get("interface", "wg-medinix")
        public = {
            "host": args.host,
            "interfaceName": interface_name,
            "credentialName": canon,
            "path": path,
            "presharedKeyImported": psk_path is not None,
            "presharedKeyCredentialName": psk_canon,
            "presharedKeyPath": psk_path,
            "interface": {
                "address": parsed["address"],
                "dns": parsed["dns"],
                "listenPort": parsed["listenPort"],
            },
            "peer": {
                "publicKey": parsed["publicKey"],
                "endpoint": parsed["endpoint"],
                "allowedIPs": parsed["allowedIPs"],
                "persistentKeepalive": parsed["persistentKeepalive"],
            },
            "status": "IMPORTED",
        }
        nix_lines = [
            "medinix.vpn = {",
            "  enable = true;",
            f"  interface = {_nix_str(interface_name)};",
            f"  address = {_nix_list(parsed['address'])};",
            f"  dns = {_nix_list(parsed['dns'])};",
            f"  privateKeyCredentialPath = {_nix_str(path)};",
        ]
        if parsed["listenPort"] is not None:
            nix_lines.append(f"  listenPort = {parsed['listenPort']};")
        nix_lines += [
            "  peer = {",
            f"    publicKey = {_nix_str(parsed['publicKey'])};",
            f"    endpoint = {_nix_str(parsed['endpoint'])};",
            f"    allowedIPs = {_nix_list(parsed['allowedIPs'])};",
        ]
        if parsed["persistentKeepalive"] is not None:
            nix_lines.append(f"    persistentKeepalive = {parsed['persistentKeepalive']};")
        if psk_path is not None:
            nix_lines.append(f"    presharedKeyCredentialPath = {_nix_str(psk_path)};")
        else:
            nix_lines += [
                "    # Kein PresharedKey in der .conf: expliziter Host-Ack (HNDL-Restrisiko).",
                "    allowMissingPresharedKey = true;",
            ]
        nix_lines += [
            "  };",
            "};",
        ]
        emit(public, as_json=getattr(args, "json", False), text_lines=nix_lines)
    return EXIT_OK


def run_secrets(manifest: dict, args) -> int:
    host_cfg = get_host(manifest, args.host)
    ip = resolve_target(host_cfg)
    action = getattr(args, "action", None)
    handlers = {
        "list": _run_list,
        "seal": _run_seal,
        "decrypt": _run_decrypt,
        "delete": _run_delete,
        "wg-import": _run_wg_import,
    }
    handler = handlers.get(action)
    if handler is None:
        raise HostctlError(EXIT_USAGE, f"Unknown secrets action: {action!r}")
    return handler(host_cfg, ip, args)
