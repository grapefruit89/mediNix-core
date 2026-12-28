"""Arr host settings (Luigi quality settings stay user-owned; no TRaSH defaults) and root folders (Sonarr/Radarr v3, Readarr/Lidarr v1)."""

from __future__ import annotations

import os
import sys
from typing import Any

from arr_provision.common import arr_api_base, http_json, read_key_file


def _headers(api_key: str) -> dict[str, str]:
    return {"X-Api-Key": api_key}


def _set_repacks_do_not_prefer(base: str, api_key: str, label: str) -> None:
    status, body = http_json("GET", f"{base}/config/mediamanagement", headers=_headers(api_key))
    if status >= 400 or not isinstance(body, dict):
        print(f"{label}: mediamanagement GET failed (HTTP {status})", file=sys.stderr)
        return
    if body.get("downloadPropersAndRepacks") == "doNotPrefer":
        print(f"{label}: downloadPropersAndRepacks already doNotPrefer")
        return
    body["downloadPropersAndRepacks"] = "doNotPrefer"
    status, _ = http_json(
        "PUT",
        f"{base}/config/mediamanagement",
        headers=_headers(api_key),
        body=body,
    )
    if status < 400:
        print(f"{label}: downloadPropersAndRepacks → doNotPrefer")
    else:
        print(f"{label}: mediamanagement PUT failed (HTTP {status})", file=sys.stderr)


def _set_host_policy(base: str, api_key: str, label: str) -> None:
    """#117: Nix owns updates/analytics; never BuiltIn self-update."""
    status, body = http_json("GET", f"{base}/config/host", headers=_headers(api_key))
    if status >= 400 or not isinstance(body, dict):
        print(f"{label}: config/host GET failed (HTTP {status})", file=sys.stderr)
        return
    desired = {"updateMechanism": "external", "updateAutomatically": False}
    if "analyticsEnabled" in body:
        desired["analyticsEnabled"] = False
    if all(body.get(k) == v for k, v in desired.items()):
        print(f"{label}: host policy already external/no-analytics")
        return
    body.update(desired)
    status, _ = http_json("PUT", f"{base}/config/host", headers=_headers(api_key), body=body)
    print(f"{label}: host policy -> external" if status < 400 else f"{label}: config/host PUT failed (HTTP {status})", file=None if status < 400 else sys.stderr)


def _ensure_root_folder(base: str, api_key: str, path: str, label: str) -> None:
    if not path.strip():
        print(f"{label}: root folder path empty — skipped (fail-closed)", file=sys.stderr)
        return
    status, folders = http_json("GET", f"{base}/rootfolder", headers=_headers(api_key))
    if status >= 400 or not isinstance(folders, list):
        print(f"{label}: rootfolder GET failed (HTTP {status})", file=sys.stderr)
        return
    if any(isinstance(item, dict) and item.get("path") == path for item in folders):
        print(f"{label}: root folder already exists ({path})")
        return
    status, body = http_json(
        "POST",
        f"{base}/rootfolder",
        headers=_headers(api_key),
        body={"path": path},
    )
    if status in (200, 201):
        print(f"{label}: root folder created ({path})")
    else:
        print(f"{label}: root folder POST failed (HTTP {status}): {body}", file=sys.stderr)


def _set_profiles_language_any(base: str, api_key: str, label: str) -> None:
    status, profiles = http_json("GET", f"{base}/qualityprofile", headers=_headers(api_key))
    if status >= 400 or not isinstance(profiles, list):
        print(f"{label}: qualityprofile GET failed (HTTP {status})", file=sys.stderr)
        return
    for profile in profiles:
        if not isinstance(profile, dict):
            continue
        language = profile.get("language") or {}
        if language.get("name") == "Any":
            continue
        profile["language"] = {"id": 0, "name": "Any"}
        pid = profile.get("id")
        if pid is None:
            continue
        put_status, _ = http_json(
            "PUT",
            f"{base}/qualityprofile/{pid}",
            headers=_headers(api_key),
            body=profile,
        )
        if put_status < 400:
            print(f"{label}: profile '{profile.get('name')}' language → Any")
        else:
            print(
                f"{label}: profile '{profile.get('name')}' language update failed (HTTP {put_status})",
                file=sys.stderr,
            )


def _sync_app(
    host: str,
    port: int,
    api_key_file: str,
    label: str,
    *,
    root_folder: str = "",
    api_version: str = "v3",
    sync_repacks: bool = True,
    sync_languages: bool = True,
) -> None:
    api_key = read_key_file(api_key_file)
    if not api_key:
        print(f"{label}: no API key — skipped", file=sys.stderr)
        return
    base = arr_api_base(host, port, api_version)
    _set_host_policy(base, api_key, label)
    _ensure_root_folder(base, api_key, root_folder, label)
    if sync_repacks:
        _set_repacks_do_not_prefer(base, api_key, label)
    if sync_languages:
        _set_profiles_language_any(base, api_key, label)


def sync_arr_settings() -> int:
    host = os.environ.get("ARR_HOST", "127.0.0.1")

    if os.environ.get("SYNC_RADARR", "0") == "1":
        _sync_app(
            os.environ.get("RADARR_HOST", host),
            int(os.environ["RADARR_PORT"]),
            os.environ["RADARR_KEY_FILE"],
            "Radarr",
            root_folder=os.environ.get("RADARR_ROOT_FOLDER", ""),
        )

    if os.environ.get("SYNC_SONARR", "0") == "1":
        _sync_app(
            os.environ.get("SONARR_HOST", host),
            int(os.environ["SONARR_PORT"]),
            os.environ["SONARR_KEY_FILE"],
            "Sonarr",
            root_folder=os.environ.get("SONARR_ROOT_FOLDER", ""),
        )

    # Readarr/Lidarr sind v1-APIs; hier wird nur der Root-Folder reconciled,
    # keine Radio-/Sprachprofil-Eingriffe (deren Schemas weichen ab).
    if os.environ.get("SYNC_READARR", "0") == "1":
        _sync_app(
            os.environ.get("READARR_HOST", host),
            int(os.environ["READARR_PORT"]),
            os.environ["READARR_KEY_FILE"],
            "Readarr",
            root_folder=os.environ.get("READARR_ROOT_FOLDER", ""),
            api_version="v1",
            sync_repacks=False,
            sync_languages=False,
        )

    if os.environ.get("SYNC_LIDARR", "0") == "1":
        _sync_app(
            os.environ.get("LIDARR_HOST", host),
            int(os.environ["LIDARR_PORT"]),
            os.environ["LIDARR_KEY_FILE"],
            "Lidarr",
            root_folder=os.environ.get("LIDARR_ROOT_FOLDER", ""),
            api_version="v1",
            sync_repacks=False,
            sync_languages=False,
        )

    print("Arr settings sync complete.")
    return 0


def main() -> None:
    raise SystemExit(sync_arr_settings())


if __name__ == "__main__":
    main()
