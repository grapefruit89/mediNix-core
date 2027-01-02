"""Declarative Jellyfin bootstrap: admin, libraries, library options, users, intro scan."""

from __future__ import annotations

import json
import os
import sys
from dataclasses import dataclass
import urllib.error
import urllib.parse
import urllib.request
from typing import Any, Optional

from arr_provision.common import http_json, read_key_file
from arr_provision.events import ReadinessTarget, check_ready

_MEDIABROWSER_AUTH = (
    'MediaBrowser Client="arr-provision", Device="mediahost", DeviceId="mediahost-arr-provision", Version="1.0.0"'
)

_MEDIA_SEGMENT_TASK_KEY = "TaskExtractMediaSegments"
_ALLOWED_COLLECTION_TYPES = {
    "movies",
    "tvshows",
    "music",
    "musicvideos",
    "homevideos",
    "boxsets",
    "books",
}
# BindReadOnlyPaths: Jellyfin darf keine Metadaten/Untertitel/Artwork in die
# Medienbibliothek schreiben; diese LibraryOptions bleiben zwingend aus.
_READ_ONLY_LIBRARY_OPTIONS = {
    "SaveLocalMetadata": False,
    "SaveSubtitlesWithMedia": False,
    "SaveLyricsWithMedia": False,
    "SaveTrickplayWithMedia": False,
}


def _jellyfin_base() -> Optional[str]:
    host = os.environ.get("JELLYFIN_HOST", "127.0.0.1")
    port_str = os.environ.get("JELLYFIN_PORT")
    if not port_str:
        print("JELLYFIN_PORT not set — skipped", file=sys.stderr)
        return None
    return f"http://{host}:{port_str}"


def _auth_headers(token: str) -> dict[str, str]:
    # Jellyfin 12 ignoriert X-Emby-Authorization (Legacy-Auth aus, #120);
    # nur Authorization: MediaBrowser ... Token="..." wird gelesen.
    return {"Authorization": f'{_MEDIABROWSER_AUTH}, Token="{token}"'}


def _public_info(base_url: str) -> dict[str, Any]:
    status, body = http_json("GET", f"{base_url}/System/Info/Public")
    if status >= 400 or not isinstance(body, dict):
        return {}
    return body


def _authenticate(base_url: str, username: str, password: str) -> Optional[tuple[str, str]]:
    payload = {"Username": username, "Pw": password}
    request = urllib.request.Request(
        f"{base_url}/Users/authenticatebyname",
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": _MEDIABROWSER_AUTH,
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=30.0) as response:
            body = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        print(f"Jellyfin auth failed for {username} (HTTP {exc.code})", file=sys.stderr)
        return None

    token = body.get("AccessToken")
    user = body.get("User") or {}
    user_id = user.get("Id")
    if not token or not user_id:
        return None
    return token, user_id


def _set_password(
    base_url: str,
    user_id: str,
    token: str,
    new_password: str,
    *,
    current_password: Optional[str] = None,
) -> bool:
    payload: dict[str, Any] = {"Id": user_id, "NewPw": new_password}
    if current_password:
        payload["CurrentPw"] = current_password
    status, body = http_json(
        "POST",
        f"{base_url}/Users/{user_id}/Password",
        headers={**_auth_headers(token), "Content-Type": "application/json"},
        body=payload,
    )
    if status >= 400:
        print(f"Jellyfin password update failed (HTTP {status}): {body}", file=sys.stderr)
        return False
    return True


def _complete_startup(base_url: str, username: str, password: str) -> bool:
    payload = {"Name": username, "Password": password, "PasswordConfirm": password}
    request = urllib.request.Request(
        f"{base_url}/Startup/User",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=30.0) as response:
            if response.status not in (200, 204):
                print(f"Jellyfin startup user failed (HTTP {response.status})", file=sys.stderr)
                return False
    except urllib.error.HTTPError as exc:
        print(f"Jellyfin startup user failed (HTTP {exc.code})", file=sys.stderr)
        return False

    status, _ = http_json("POST", f"{base_url}/Startup/Complete", body={})
    if status >= 400:
        print(f"Jellyfin startup complete failed (HTTP {status})", file=sys.stderr)
        return False
    print(f"Jellyfin startup wizard completed (user: {username})")
    return True


@dataclass(frozen=True)
class DesiredLibrary:
    """Deklarative Jellyfin-Bibliothek aus 551/538 (JELLYFIN_LIBRARIES_FILE)."""

    name: str
    collection_type: str
    paths: tuple[str, ...]
    metadata_language: Optional[str] = None
    metadata_country_code: Optional[str] = None
    refresh_days: Optional[int] = None
    enable_chapter_image_extraction: Optional[bool] = None


def _normalize_path(path: str) -> str:
    p = path.strip()
    if len(p) > 1:
        p = p.rstrip("/")
    return p


def _paths_overlap(a: str, b: str) -> bool:
    if a == b:
        return True
    return a.startswith(b + "/") or b.startswith(a + "/")


def _load_desired_libraries() -> list[DesiredLibrary]:
    """Lies die deklarative Bibliotheksliste (fail-closed bei Schemafehlern)."""
    path = os.environ.get("JELLYFIN_LIBRARIES_FILE", "").strip()
    if not path:
        raise ValueError("JELLYFIN_LIBRARIES_FILE ist nicht gesetzt")
    try:
        with open(path, encoding="utf-8") as fh:
            raw = json.load(fh)
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"JELLYFIN_LIBRARIES_FILE nicht lesbar: {exc}") from exc
    if not isinstance(raw, list):
        raise ValueError("JELLYFIN_LIBRARIES_FILE muss eine JSON-Liste sein")

    libraries: list[DesiredLibrary] = []
    seen_names: set[str] = set()
    seen_paths: list[str] = []
    for index, item in enumerate(raw):
        if not isinstance(item, dict):
            raise ValueError(f"Bibliothek #{index}: Eintrag muss ein Objekt sein")
        name = item.get("name")
        if not isinstance(name, str) or not name.strip():
            raise ValueError(f"Bibliothek #{index}: name fehlt/ungueltig")
        name = name.strip()
        if name in seen_names:
            raise ValueError(f"Bibliothek '{name}': Name doppelt")
        seen_names.add(name)

        raw_type = item.get("collectionType")
        if not isinstance(raw_type, str) or not raw_type.strip():
            raise ValueError(f"Bibliothek '{name}': collectionType fehlt/ungueltig")
        collection_type = raw_type.strip().lower()
        if collection_type not in _ALLOWED_COLLECTION_TYPES:
            raise ValueError(f"Bibliothek '{name}': collectionType '{collection_type}' nicht erlaubt")

        raw_paths = item.get("paths")
        if not isinstance(raw_paths, list) or not raw_paths:
            raise ValueError(f"Bibliothek '{name}': paths muss eine nicht-leere Liste sein")
        paths: list[str] = []
        for raw_path in raw_paths:
            if not isinstance(raw_path, str) or not raw_path.strip():
                raise ValueError(f"Bibliothek '{name}': Pfad ungueltig")
            p = _normalize_path(raw_path)
            if not p.startswith("/"):
                raise ValueError(f"Bibliothek '{name}': Pfad muss absolut sein ({p})")
            for other_name, other_path in seen_paths:
                if _paths_overlap(p, other_path):
                    raise ValueError(
                        f"Bibliothek '{name}': Pfad '{p}' ueberlappt mit "
                        f"'{other_path}' ({other_name}); Bibliotheken muessen strikt getrennt sein"
                    )
            seen_paths.append((name, p))
            paths.append(p)

        def _opt_str(key: str) -> Optional[str]:
            value = item.get(key)
            if value is None:
                return None
            if not isinstance(value, str):
                raise ValueError(f"Bibliothek '{name}': {key} muss String oder null sein")
            return value

        raw_refresh = item.get("refreshDays")
        if raw_refresh is not None:
            if isinstance(raw_refresh, bool) or not isinstance(raw_refresh, int) or raw_refresh <= 0:
                raise ValueError(f"Bibliothek '{name}': refreshDays muss positiv sein")
        raw_chapters = item.get("enableChapterImageExtraction")
        if raw_chapters is not None and not isinstance(raw_chapters, bool):
            raise ValueError(f"Bibliothek '{name}': enableChapterImageExtraction muss bool oder null sein")

        libraries.append(
            DesiredLibrary(
                name=name,
                collection_type=collection_type,
                paths=tuple(paths),
                metadata_language=_opt_str("metadataLanguage"),
                metadata_country_code=_opt_str("metadataCountryCode"),
                refresh_days=raw_refresh,
                enable_chapter_image_extraction=raw_chapters,
            )
        )
    return libraries


def _library_paths(library: dict[str, Any]) -> list[str]:
    locations = library.get("Locations") or []
    if not isinstance(locations, list):
        return []
    return [_normalize_path(str(p)) for p in locations if isinstance(p, str) and p.strip()]


def _list_libraries(base_url: str, token: str) -> Optional[list[dict[str, Any]]]:
    status, body = http_json(
        "GET",
        f"{base_url}/Library/VirtualFolders",
        headers=_auth_headers(token),
    )
    if status >= 400 or not isinstance(body, list):
        print(f"Jellyfin libraries GET failed (HTTP {status})", file=sys.stderr)
        return None
    return [item for item in body if isinstance(item, dict)]


def plan_library_changes(
    desired: list[DesiredLibrary],
    existing: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[str]]:
    """Pure Soll/Ist-Berechnung; keine I/O und keine Loeschoperationen.

    Regeln: fehlende Bibliothek -> create; vorhandene mit passendem Typ und
    fehlenden Pfaden -> add_paths; Typabweichung oder Pfadkollision -> Fehler
    (fail-closed, weil es keinen collectionType-Update-Endpunkt gibt); fremde
    Bibliotheken/Pfade werden nie geaendert oder entfernt.
    """
    plan: list[dict[str, Any]] = []
    errors: list[str] = []
    by_name: dict[str, dict[str, Any]] = {}
    existing_paths: list[tuple[str, str]] = []
    for library in existing:
        if not isinstance(library, dict):
            continue
        raw_name = library.get("Name")
        owner = raw_name if isinstance(raw_name, str) else ""
        if owner and owner not in by_name:
            by_name[owner] = library
        for p in _library_paths(library):
            existing_paths.append((owner, p))

    def _path_conflicts(path: str, wanted_name: str) -> list[str]:
        return [
            other
            for owner, other in existing_paths
            if not (owner == wanted_name and other == path)
            and _paths_overlap(path, other)
        ]

    for want in desired:
        want_paths = [_normalize_path(p) for p in want.paths]
        have = by_name.get(want.name)
        if have is None:
            conflicts = [
                f"{path} (belegt von {', '.join(_path_conflicts(path, want.name))})"
                for path in want_paths
                if _path_conflicts(path, want.name)
            ]
            if conflicts:
                errors.append(
                    f"library '{want.name}': Pfadkonflikt mit bestehender Bibliothek: {'; '.join(conflicts)}"
                )
                continue
            plan.append(
                {
                    "op": "create",
                    "name": want.name,
                    "collection_type": want.collection_type,
                    "paths": want_paths,
                }
            )
            continue

        have_type = str(have.get("CollectionType") or "").strip().lower()
        if have_type != want.collection_type:
            errors.append(
                f"library '{want.name}': collectionType-Drift "
                f"(ist={have.get('CollectionType')!r}, soll={want.collection_type!r}); "
                "kein Update-Endpunkt, fail-closed"
            )
            continue
        have_paths = set(_library_paths(have))
        missing = [p for p in want_paths if p not in have_paths]
        if not missing:
            continue
        conflicts = [
            f"{path} (belegt von {', '.join(_path_conflicts(path, want.name))})"
            for path in missing
            if _path_conflicts(path, want.name)
        ]
        if conflicts:
            errors.append(
                f"library '{want.name}': Pfadkonflikt mit bestehender Bibliothek: {'; '.join(conflicts)}"
            )
            continue
        plan.append(
            {
                "op": "add_paths",
                "name": want.name,
                "collection_type": want.collection_type,
                "paths": missing,
            }
        )
    return plan, errors


def _apply_library_plan(base_url: str, token: str, plan: list[dict[str, Any]]) -> bool:
    ok = True
    for item in plan:
        name = item.get("name")
        collection_type = item.get("collection_type")
        paths = item.get("paths") or []
        if not isinstance(name, str) or not isinstance(collection_type, str) or not paths:
            print(f"Jellyfin library plan entry invalid: {item!r}", file=sys.stderr)
            ok = False
            continue
        if item.get("op") == "create":
            query = urllib.parse.urlencode(
                [
                    ("name", name),
                    ("collectionType", collection_type),
                    ("refreshLibrary", "false"),
                ]
                + [("paths", p) for p in paths]
            )
            request = urllib.request.Request(
                f"{base_url}/Library/VirtualFolders?{query}",
                headers=_auth_headers(token),
                method="POST",
            )
            try:
                with urllib.request.urlopen(request, timeout=30.0) as response:
                    if response.status in (200, 201, 204):
                        print(f"Jellyfin library created ({name} -> {', '.join(paths)})")
                    else:
                        print(f"Jellyfin library create failed ({name}, HTTP {response.status})", file=sys.stderr)
                        ok = False
            except urllib.error.HTTPError as exc:
                raw = exc.read().decode("utf-8", errors="replace")
                print(f"Jellyfin library create failed ({name}, HTTP {exc.code}): {raw}", file=sys.stderr)
                ok = False
            except urllib.error.URLError as exc:
                print(f"Jellyfin library create failed ({name}): {exc.reason}", file=sys.stderr)
                ok = False
        elif item.get("op") == "add_paths":
            for path in paths:
                status, body = http_json(
                    "POST",
                    f"{base_url}/Library/VirtualFolders/Paths",
                    headers={**_auth_headers(token), "Content-Type": "application/json"},
                    body={"Name": name, "Path": path},
                )
                if status in (200, 201, 204):
                    print(f"Jellyfin library path added ({name} -> {path})")
                else:
                    print(f"Jellyfin library path add failed ({name}, HTTP {status}): {body}", file=sys.stderr)
                    ok = False
        else:
            print(f"Jellyfin library plan op unknown: {item.get('op')!r}", file=sys.stderr)
            ok = False
    return ok


def _verify_libraries(base_url: str, token: str, desired: list[DesiredLibrary]) -> bool:
    existing = _list_libraries(base_url, token)
    if existing is None:
        return False
    by_name = {
        str(lib.get("Name")): lib for lib in existing if isinstance(lib, dict) and lib.get("Name")
    }
    ok = True
    for want in desired:
        have = by_name.get(want.name)
        if have is None:
            print(f"Jellyfin library missing after apply ({want.name})", file=sys.stderr)
            ok = False
            continue
        if str(have.get("CollectionType") or "").strip().lower() != want.collection_type:
            print(
                f"Jellyfin library type mismatch after apply ({want.name}: "
                f"{have.get('CollectionType')!r} != {want.collection_type!r})",
                file=sys.stderr,
            )
            ok = False
        have_paths = set(_library_paths(have))
        missing = [p for p in want.paths if p not in have_paths]
        if missing:
            print(f"Jellyfin library paths missing after apply ({want.name}: {', '.join(missing)})", file=sys.stderr)
            ok = False
    if ok:
        print(f"Jellyfin libraries verified ({len(desired)} libraries)")
    return ok


def _ensure_libraries(base_url: str, token: str, desired: list[DesiredLibrary]) -> bool:
    if not desired:
        print("Jellyfin libraries: desired state empty — skipped")
        return True
    existing = _list_libraries(base_url, token)
    if existing is None:
        return False
    plan, errors = plan_library_changes(desired, existing)
    if errors:
        for error in errors:
            print(f"Jellyfin libraries FAIL: {error}", file=sys.stderr)
        return False
    if not plan:
        print("Jellyfin libraries already in sync")
        return True
    for item in plan:
        print(f"Jellyfin libraries plan: {item['op']} {item['name']} -> {', '.join(item['paths'])}")
    if not _apply_library_plan(base_url, token, plan):
        return False
    return _verify_libraries(base_url, token, desired)


def _configure_library_options(base_url: str, token: str, desired: list[DesiredLibrary]) -> bool:
    env_refresh = int(os.environ.get("JELLYFIN_LIBRARY_REFRESH_DAYS", "1"))
    env_chapters = os.environ.get("JELLYFIN_ENABLE_CHAPTER_EXTRACTION", "1") == "1"
    env_lang = os.environ.get("JELLYFIN_METADATA_LANGUAGE", "")
    env_country = os.environ.get("JELLYFIN_METADATA_COUNTRY", "")
    existing = _list_libraries(base_url, token)
    if existing is None:
        return False
    by_name = {
        str(lib.get("Name")): lib for lib in existing if isinstance(lib, dict) and lib.get("Name")
    }
    ok = True
    for want in desired:
        library = by_name.get(want.name)
        if library is None:
            print(f"Jellyfin library options: library missing ({want.name})", file=sys.stderr)
            ok = False
            continue
        item_id = library.get("ItemId")
        options = library.get("LibraryOptions")
        if not item_id or not isinstance(options, dict):
            print(f"Jellyfin library options: ItemId/LibraryOptions missing ({want.name})", file=sys.stderr)
            ok = False
            continue
        refresh_days = want.refresh_days if want.refresh_days is not None else env_refresh
        enable_chapters = (
            want.enable_chapter_image_extraction
            if want.enable_chapter_image_extraction is not None
            else env_chapters
        )
        metadata_lang = want.metadata_language if want.metadata_language is not None else env_lang
        metadata_country = (
            want.metadata_country_code if want.metadata_country_code is not None else env_country
        )
        updated = dict(options)
        updated["EnableChapterImageExtraction"] = enable_chapters
        updated["ExtractChapterImagesDuringLibraryScan"] = enable_chapters
        updated["AutomaticRefreshIntervalDays"] = refresh_days
        if metadata_lang:
            updated["PreferredMetadataLanguage"] = metadata_lang
        if metadata_country:
            updated["MetadataCountryCode"] = metadata_country
        # BindReadOnlyPaths: keine schreibenden Library-Optionen.
        updated.update(_READ_ONLY_LIBRARY_OPTIONS)
        if updated == options:
            print(f"Jellyfin library options already in sync ({want.name})")
            continue
        status, body = http_json(
            "POST",
            f"{base_url}/Library/VirtualFolders/LibraryOptions",
            headers={**_auth_headers(token), "Content-Type": "application/json"},
            body={"Id": item_id, "LibraryOptions": updated},
        )
        if status in (200, 204):
            print(
                f"Jellyfin library options synced ({want.name}: refresh={refresh_days}d, chapters={enable_chapters})"
            )
        else:
            print(f"Jellyfin library options failed ({want.name}, HTTP {status}): {body}", file=sys.stderr)
            ok = False
    return ok


def _trigger_scheduled_task(base_url: str, token: str, task_key: str, label: str) -> None:
    status, tasks = http_json("GET", f"{base_url}/ScheduledTasks", headers=_auth_headers(token))
    if status >= 400 or not isinstance(tasks, list):
        print(f"Jellyfin scheduled tasks GET failed (HTTP {status})", file=sys.stderr)
        return
    task = next(
        (
            t
            for t in tasks
            if isinstance(t, dict)
            and (t.get("Key") == task_key or (t.get("LastExecutionResult") or {}).get("Key") == task_key)
        ),
        None,
    )
    if not isinstance(task, dict):
        print(f"Jellyfin scheduled task not found ({label})", file=sys.stderr)
        return
    task_id = task.get("Id")
    if not task_id:
        return
    if task.get("State") == "Running":
        print(f"Jellyfin scheduled task already running ({label})")
        return
    run_status, run_body = http_json(
        "POST",
        f"{base_url}/ScheduledTasks/Running/{task_id}",
        headers=_auth_headers(token),
        body={},
    )
    if run_status in (200, 204):
        print(f"Jellyfin scheduled task triggered ({label})")
    else:
        print(f"Jellyfin scheduled task trigger failed ({label}, HTTP {run_status}): {run_body}", file=sys.stderr)


def _ensure_intro_pipeline(base_url: str, token: str) -> None:
    if os.environ.get("JELLYFIN_ENABLE_INTRO_SCAN", "1") != "1":
        return
    _trigger_scheduled_task(base_url, token, "RefreshChapterImages", "Extract Chapter Images")
    _trigger_scheduled_task(base_url, token, _MEDIA_SEGMENT_TASK_KEY, "Media Segment Scan")


def _ensure_extra_users(base_url: str, token: str) -> None:
    # TODO(#27, ungetestet): Benutzer-Policies/Preferences/`enabledLibraries`
    # deklarativ abgleichen (GET -> Diff -> POST Policy), nur fehlende anlegen
    # bzw. deklarierte Felder mergen; niemals DELETE, kein Passwort-Reset,
    # OIDC-Rollen nicht mit lokalen Passwoertern mischen, kein `mutable`-Schalter.
    raw = os.environ.get("JELLYFIN_EXTRA_USERS_JSON", "").strip()
    if not raw:
        return
    try:
        users = json.loads(raw)
    except json.JSONDecodeError as exc:
        print(f"JELLYFIN_EXTRA_USERS_JSON invalid: {exc}", file=sys.stderr)
        return
    if not isinstance(users, list):
        print("JELLYFIN_EXTRA_USERS_JSON must be a list", file=sys.stderr)
        return

    status, existing = http_json("GET", f"{base_url}/Users", headers=_auth_headers(token))
    existing_names = set()
    if status < 400 and isinstance(existing, list):
        existing_names = {u.get("Name") for u in existing if isinstance(u, dict) and u.get("Name")}

    for entry in users:
        if not isinstance(entry, dict):
            continue
        name = entry.get("name") or entry.get("Name")
        password_file = entry.get("password_file") or entry.get("passwordFile")
        if not name or not password_file:
            continue
        if name in existing_names:
            print(f"Jellyfin user already exists ({name})")
            continue
        password = read_key_file(password_file)

        if not password:
            print(f"Jellyfin user password missing ({name})", file=sys.stderr)
            continue
        create_status, create_body = http_json(
            "POST",
            f"{base_url}/Users/New",
            headers={**_auth_headers(token), "Content-Type": "application/json"},
            body={"Name": name, "Password": password},
        )
        if create_status in (200, 201, 204):
            print(f"Jellyfin user created ({name})")
        else:
            print(f"Jellyfin user create failed ({name}, HTTP {create_status}): {create_body}", file=sys.stderr)


# TODO(#27, ungetestet): Grundstein Plugin-Config-Sync. Vorgesehen:
#   GET /Plugins -> API-Name -> Plugin-ID aufloesen -> GET /Plugins/{id}/Configuration
#   -> nur deklarierte Felder tief mergen -> POST -> verifizieren.
# Installation (Nix/tmpfiles) und Konfiguration (REST) bleiben getrennt; Secrets
# erst zur Laufzeit aus Credential-Dateien; `POST` ersetzt sonst das ganze Objekt.
def _sync_plugin_configs(base_url: str, token: str) -> None:  # pragma: no cover - TODO(#27)
    """Platzhalter fuer deklarativen Plugin-Config-Sync (ungetestet, Issue #27)."""
    return


def _post_auth_setup(base_url: str, token: str) -> None:
    try:
        desired = _load_desired_libraries()
    except ValueError as exc:
        raise RuntimeError(f"Jellyfin library desired state ungueltig: {exc}") from exc
    if not _ensure_libraries(base_url, token, desired):
        raise RuntimeError("Jellyfin library reconciliation failed; see stderr")
    if not _configure_library_options(base_url, token, desired):
        raise RuntimeError("Jellyfin library options reconciliation failed; see stderr")
    _ensure_extra_users(base_url, token)
    _ensure_intro_pipeline(base_url, token)


def setup_jellyfin() -> int:
    base_url = _jellyfin_base()
    if base_url is None:
        return 0
    username = os.environ.get("JELLYFIN_ADMIN_USER", "admin")
    password_file = os.environ["JELLYFIN_ADMIN_PASSWORD_FILE"]

    parsed = urllib.parse.urlsplit(base_url)
    jf_target = ReadinessTarget(
        name="jellyfin",
        host=parsed.hostname or "127.0.0.1",
        port=parsed.port or 5510,
        path="/System/Info/Public",
    )
    if not check_ready(jf_target, timeout=15.0):
        print("Jellyfin not reachable — provisioning fails closed (#120)", file=sys.stderr)
        return 1

    password = read_key_file(password_file)
    if not password:
        print("No Jellyfin admin password file — provisioning fails closed (#120)", file=sys.stderr)
        return 1

    if os.environ.get("JELLYFIN_INTRO_SCAN_ONLY", "0") == "1":
        auth = _authenticate(base_url, username, password)
        if not auth:
            print("Jellyfin intro scan: auth failed", file=sys.stderr)
            return 1
        token, _ = auth
        _ensure_intro_pipeline(base_url, token)
        return 0

    public = _public_info(base_url)
    if not public.get("StartupWizardCompleted", False):
        if _complete_startup(base_url, username, password):
            print("Jellyfin admin ready for Seerr")
        auth = _authenticate(base_url, username, password)
        if not auth:
            print("Jellyfin auth after startup wizard failed — fail closed (#120)", file=sys.stderr)
            return 1
        token, _ = auth
        _post_auth_setup(base_url, token)
        return 0

    auth = _authenticate(base_url, username, password)
    if auth:
        token, _ = auth
        print(f"Jellyfin admin password already valid ({username})")
        _post_auth_setup(base_url, token)
        return 0

    legacy_password = os.environ.get("JELLYFIN_LEGACY_PASSWORD", "")
    if legacy_password:
        legacy_auth = _authenticate(base_url, username, legacy_password)
        if legacy_auth:
            token, user_id = legacy_auth
            if _set_password(base_url, user_id, token, password, current_password=legacy_password):
                print(f"Jellyfin admin password migrated to declarative secret ({username})")
            _post_auth_setup(base_url, token)
            return 0

    print(
        "Jellyfin wizard completed but declarative password does not match — "
        "set JELLYFIN_LEGACY_PASSWORD once or fix jellyfin_admin_password",
        file=sys.stderr,
    )
    return 1  # fail-closed statt still gruen (#120)


def main() -> None:
    raise SystemExit(setup_jellyfin())


if __name__ == "__main__":
    main()
