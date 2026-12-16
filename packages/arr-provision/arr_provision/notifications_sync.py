"""Idempotent Ntfy notification provisioning for Sonarr, Radarr and Prowlarr.

Enforces a fail-closed local-only guard: only http://127.0.0.1:<port> and
http://localhost:<port> are accepted as notification server URLs.
"""

from __future__ import annotations

import copy
import ipaddress
import os
import sys
from typing import Any, Mapping, Optional
from urllib.parse import urlsplit

from arr_provision.common import http_json, read_key_file

NOTIFICATION_NAME = "mediNix-ntfy"
DEFAULT_NTFY_PORT = 5810
DEFAULT_NTFY_TOPIC = "mediNix"

def _is_loopback_host(host: str) -> bool:
    if host == "localhost":
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False

_HIGH_SIGNAL_TRIGGERS = {
    "sonarr": (
        "onHealthIssue",
        "onHealthRestored",
        "onImportFailure",
        "onManualInteractionRequired",
    ),
    "radarr": (
        "onHealthIssue",
        "onHealthRestored",
        "onImportFailure",
        "onManualInteractionRequired",
    ),
    "prowlarr": (
        "onHealthIssue",
        "onHealthRestored",
    ),
}
_OPTIONAL_TRIGGERS = frozenset({"onManualInteractionRequired"})

_SERVICES = (
    ("sonarr", "v3", 5003),
    ("radarr", "v3", 5004),
    ("prowlarr", "v1", 5002),
)


def validate_ntfy_url(url: str) -> str:
    """Fail-closed guard: allow only local loopback http URLs with explicit port."""
    if not isinstance(url, str):
        raise ValueError("ntfy serverUrl must be a string")
    parsed = urlsplit(url)
    if parsed.scheme != "http":
        raise ValueError(f"ntfy serverUrl scheme not allowed: {parsed.scheme!r}")
    if parsed.username is not None or parsed.password is not None:
        raise ValueError("ntfy serverUrl must not contain credentials")
    host = parsed.hostname
    if not host or not _is_loopback_host(host):
        raise ValueError(f"ntfy serverUrl host not allowed: {host!r}")
    try:
        port = parsed.port
    except ValueError as exc:
        raise ValueError("ntfy serverUrl has an invalid port") from exc
    if port is None or not (1 <= port <= 65535):
        raise ValueError("ntfy serverUrl must specify an explicit port")
    if parsed.path not in ("", "/") or parsed.query or parsed.fragment:
        raise ValueError("ntfy serverUrl must not contain path, query or fragment")
    return f"http://{host}:{port}"


def build_ntfy_server_url(ntfy_port: int | str, host: str = "127.0.0.1") -> str:
    return validate_ntfy_url(f"http://{host}:{int(ntfy_port)}")


def _find_ntfy_schema(schema: Any) -> dict[str, Any]:
    if not isinstance(schema, list):
        raise ValueError("notification schema is not a list")
    for entry in schema:
        if isinstance(entry, dict) and str(entry.get("implementation", "")).lower() == "ntfy":
            return entry
    raise ValueError("Ntfy notification provider not found in schema")


def build_payload(
    service: str,
    schema: Any,
    *,
    server_url: str,
    topic: str = DEFAULT_NTFY_TOPIC,
) -> dict[str, Any]:
    """Clone the Ntfy provider schema template and apply mediNix policy."""
    validated_url = validate_ntfy_url(server_url)
    if service not in _HIGH_SIGNAL_TRIGGERS:
        raise ValueError(f"unsupported notification service: {service!r}")

    template = _find_ntfy_schema(schema)
    payload: dict[str, Any] = copy.deepcopy(template)

    payload["name"] = NOTIFICATION_NAME
    payload["enable"] = True
    payload["implementation"] = "Ntfy"
    if "implementationName" in payload:
        payload["implementationName"] = "Ntfy"
    if "configContract" in payload:
        payload["configContract"] = "NtfySettings"

    fields = payload.get("fields")
    if isinstance(fields, list):
        for field in fields:
            if not isinstance(field, dict):
                continue
            fname = field.get("name")
            if fname == "serverUrl":
                field["value"] = validated_url
            elif fname == "topics":
                field["value"] = topic
            elif fname in ("accessToken", "userName", "password"):
                field["value"] = ""
            elif fname == "priority":
                if field.get("value") in (None, ""):
                    field["value"] = 3
            elif fname == "tags":
                if field.get("value") is None:
                    field["value"] = ""

    # All on* boolean triggers off, then only the high-signal set on.
    for key, value in list(payload.items()):
        if key.startswith("on") and isinstance(value, bool):
            payload[key] = False

    for trigger in _HIGH_SIGNAL_TRIGGERS[service]:
        if trigger in _OPTIONAL_TRIGGERS and trigger not in template:
            continue
        payload[trigger] = True

    return payload


def _values_equal(desired: Any, existing: Any) -> bool:
    if isinstance(desired, str) and existing is None:
        existing = ""
    if isinstance(existing, str) and desired is None:
        desired = ""
    return desired == existing


def _is_unchanged(desired: Mapping[str, Any], existing: Mapping[str, Any]) -> bool:
    for key in ("name", "enable", "implementation", "implementationName", "configContract"):
        if key in desired and not _values_equal(desired[key], existing.get(key)):
            return False
    for key, value in desired.items():
        if key.startswith("on") and isinstance(value, bool):
            if bool(existing.get(key, False)) != value:
                return False
    existing_fields = {
        f.get("name"): f.get("value")
        for f in (existing.get("fields") or [])
        if isinstance(f, dict)
    }
    for field in desired.get("fields") or []:
        if not isinstance(field, dict):
            continue
        fname = field.get("name")
        if not _values_equal(field.get("value"), existing_fields.get(fname)):
            return False
    if "tags" in desired:
        if (desired.get("tags") or []) != (existing.get("tags") or []):
            return False
    return True


def sync_service(
    service: str,
    *,
    api_base: str,
    api_key: str,
    server_url: str,
    topic: str = DEFAULT_NTFY_TOPIC,
) -> int:
    """Upsert the mediNix-ntfy notification; returns number of write calls (0, 1)."""
    validated_url = validate_ntfy_url(server_url)
    headers = {"X-Api-Key": api_key}

    schema_status, schema = http_json("GET", f"{api_base}/notification/schema", headers=headers)
    if schema_status >= 400:
        raise RuntimeError(f"{service}: failed to fetch notification schema (HTTP {schema_status})")

    desired = build_payload(service, schema, server_url=validated_url, topic=topic)

    list_status, existing_list = http_json("GET", f"{api_base}/notification", headers=headers)
    if list_status >= 400 or not isinstance(existing_list, list):
        raise RuntimeError(f"{service}: failed to list notifications (HTTP {list_status})")

    existing: Optional[dict[str, Any]] = None
    for item in existing_list:
        if isinstance(item, dict) and item.get("name") == NOTIFICATION_NAME:
            existing = item
            break
    if existing is None:
        for item in existing_list:
            if (
                isinstance(item, dict)
                and str(item.get("implementation", "")).lower() == "ntfy"
                and item.get("name") == NOTIFICATION_NAME
            ):
                existing = item
                break

    if existing is None:
        status, _ = http_json("POST", f"{api_base}/notification", headers=headers, body=desired)
        if status not in (200, 201):
            raise RuntimeError(f"{service}: notification POST failed (HTTP {status})")
        print(f"{service}: notification {NOTIFICATION_NAME} created")
        return 1

    if _is_unchanged(desired, existing):
        print(f"{service}: notification {NOTIFICATION_NAME} already up to date")
        return 0

    body = dict(desired)
    if existing.get("id") is not None:
        body["id"] = existing["id"]
    status, _ = http_json(
        "PUT",
        f"{api_base}/notification/{existing.get('id')}",
        headers=headers,
        body=body,
    )
    if status >= 400:
        raise RuntimeError(f"{service}: notification PUT failed (HTTP {status})")
    print(f"{service}: notification {NOTIFICATION_NAME} updated")
    return 1


def _ntfy_enabled() -> bool:
    return os.environ.get("NTFY_ENABLED", "0").strip().lower() in ("1", "true")


def sync_notifications() -> int:
    if not _ntfy_enabled():
        print("Notifications: NTFY_ENABLED != 1 — skipped")
        return 0

    ntfy_port = int(os.environ.get("NTFY_PORT", str(DEFAULT_NTFY_PORT)))
    ntfy_host = os.environ.get("NTFY_HOST", "127.0.0.1")
    topic = os.environ.get("NTFY_TOPIC", DEFAULT_NTFY_TOPIC) or DEFAULT_NTFY_TOPIC
    server_url = build_ntfy_server_url(ntfy_port, ntfy_host)

    arr_host = os.environ.get("ARR_HOST", "127.0.0.1")
    for service, api_version, default_port in _SERVICES:
        upper = service.upper()
        if os.environ.get(f"SYNC_{upper}", "1") == "0":
            print(f"Notifications: {service} skipped (SYNC_{upper}=0)")
            continue
        key_file = os.environ.get(f"{upper}_KEY_FILE")
        if not key_file:
            print(f"Notifications: {service} skipped ({upper}_KEY_FILE not set)")
            continue
        api_key = read_key_file(key_file)
        if not api_key:
            print(f"Notifications: {service} skipped (API key missing)", file=sys.stderr)
            continue
        host = os.environ.get(f"{upper}_HOST", arr_host)
        port = int(os.environ.get(f"{upper}_PORT", str(default_port)))
        api_base = f"http://{host}:{port}/api/{api_version}"
        sync_service(
            service,
            api_base=api_base,
            api_key=api_key,
            server_url=server_url,
            topic=topic,
        )

    return 0


def main() -> None:
    raise SystemExit(sync_notifications())


if __name__ == "__main__":
    main()
