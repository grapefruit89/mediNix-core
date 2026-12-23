"""Core logic: parse a Jellyfin webhook ItemDeleted payload and clean up
Radarr/Sonarr/Seerr entries. Stdlib only, HTTP client injectable for tests.

Rules (Luigi, 2026-12-23):
- The file is already deleted by Jellyfin; arr entries are removed with
  deleteFiles=false and WITHOUT import exclusion, so titles can be
  re-requested in Seerr at any time.
- Episode deleted -> only that episode file/entry in Sonarr.
- Series deleted -> whole series in Sonarr.
- Movie deleted -> movie in Radarr.
- Seerr media record (incl. requests) is removed when resolvable via TMDB.
- Idempotent: missing entries are a success, not an error.
- Fail closed: unknown payload shape raises PayloadError, nothing is deleted.
"""

from __future__ import annotations

import json
import logging
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from typing import Any, Callable, Optional

log = logging.getLogger("jellyfin-delete-sync")


class PayloadError(ValueError):
    """Unknown or incomplete webhook payload; delete nothing."""


@dataclass
class Event:
    item_type: str  # Movie | Series | Episode
    name: str = ""
    path: str = ""
    tmdb_id: Optional[int] = None
    tvdb_id: Optional[int] = None
    season: Optional[int] = None
    episode: Optional[int] = None


def _as_int(value: Any) -> Optional[int]:
    try:
        if value is None or value == "":
            return None
        return int(value)
    except (TypeError, ValueError):
        return None


def parse_event(payload: Any) -> Event:
    if not isinstance(payload, dict):
        raise PayloadError("payload is not a JSON object")
    ntype = payload.get("NotificationType") or payload.get("notificationType")
    if ntype != "ItemDeleted":
        raise PayloadError(f"unsupported NotificationType: {ntype!r}")
    item_type = payload.get("ItemType") or payload.get("itemType") or payload.get("Type")
    if item_type not in ("Movie", "Series", "Episode"):
        raise PayloadError(f"unsupported ItemType: {item_type!r}")
    providers = payload.get("ProviderIds") or payload.get("providerIds") or {}
    if not isinstance(providers, dict):
        providers = {}
    tmdb = _as_int(
        payload.get("Provider_tmdb")
        or payload.get("SeriesProvider_tmdb")
        or payload.get("TmdbId")
        or payload.get("tmdbId")
        or providers.get("Tmdb")
        or providers.get("tmdb")
    )
    tvdb = _as_int(
        payload.get("Provider_tvdb")
        or payload.get("SeriesProvider_tvdb")
        or payload.get("TvdbId")
        or payload.get("tvdbId")
        or providers.get("Tvdb")
        or providers.get("tvdb")
    )
    path = payload.get("Path") or payload.get("path") or payload.get("ItemPath") or ""
    ev = Event(
        item_type=item_type,
        name=str(payload.get("Name") or payload.get("name") or ""),
        path=str(path),
        tmdb_id=tmdb,
        tvdb_id=tvdb,
        season=_as_int(payload.get("SeasonNumber") or payload.get("seasonNumber")),
        episode=_as_int(payload.get("EpisodeNumber") or payload.get("episodeNumber")),
    )
    if ev.tmdb_id is None and ev.tvdb_id is None and not ev.path:
        raise PayloadError("no provider id and no path; cannot identify title")
    if ev.item_type == "Episode" and ev.season is None and not ev.path:
        raise PayloadError("episode without season number or path")
    return ev


# HTTP client: (method, url, headers) -> (status, parsed_json_or_none)
HttpClient = Callable[[str, str, dict], tuple]


def urllib_client(method: str, url: str, headers: dict) -> tuple:
    req = urllib.request.Request(url, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            body = resp.read()
            return resp.status, (json.loads(body) if body else None)
    except urllib.error.HTTPError as exc:
        body = exc.read()
        try:
            return exc.code, (json.loads(body) if body else None)
        except json.JSONDecodeError:
            return exc.code, None
    except (urllib.error.URLError, OSError):
        return 0, None


@dataclass
class Targets:
    radarr_url: str = ""
    radarr_key: str = ""
    sonarr_url: str = ""
    sonarr_key: str = ""
    seerr_url: str = ""
    seerr_key: str = ""
    client: HttpClient = field(default=urllib_client)


def _arr_headers(key: str) -> dict:
    return {"X-Api-Key": key, "Accept": "application/json"}


def _path_matches(candidate: str, event_path: str) -> bool:
    if not candidate or not event_path:
        return False
    cand = candidate.rstrip("/")
    return event_path == cand or event_path.startswith(cand + "/")


def _find(entries: list, id_field: str, wanted_id: Optional[int], event_path: str):
    for entry in entries or []:
        if wanted_id is not None and _as_int(entry.get(id_field)) == wanted_id:
            return entry
    for entry in entries or []:
        if _path_matches(str(entry.get("path") or ""), event_path):
            return entry
    return None


def _delete(client: HttpClient, url: str, headers: dict, what: str) -> bool:
    status, _ = client("DELETE", url, headers)
    if status in (200, 202, 204, 404):  # 404 = already gone, idempotent
        log.info("deleted %s (HTTP %s)", what, status)
        return True
    log.error("DELETE %s failed: HTTP %s", what, status)
    return False


def cleanup_movie(ev: Event, t: Targets) -> list:
    done = []
    tmdb_id = ev.tmdb_id
    if t.radarr_url:
        status, movies = t.client(
            "GET", f"{t.radarr_url}/api/v3/movie", _arr_headers(t.radarr_key)
        )
        if status != 200 or not isinstance(movies, list):
            log.error("radarr list failed: HTTP %s", status)
        else:
            movie = _find(movies, "tmdbId", ev.tmdb_id, ev.path)
            if movie is None:
                log.info("movie not in radarr (already gone): %s", ev.name)
            else:
                if tmdb_id is None:
                    tmdb_id = _as_int(movie.get("tmdbId"))
                if _delete(
                    t.client,
                    f"{t.radarr_url}/api/v3/movie/{movie['id']}"
                    "?deleteFiles=false&addImportExclusion=false",
                    _arr_headers(t.radarr_key),
                    f"radarr movie {movie['id']}",
                ):
                    done.append("radarr")
    done += _cleanup_seerr(ev, t, "movie", tmdb_id)
    return done


def cleanup_series(ev: Event, t: Targets) -> list:
    done = []
    tmdb_id = ev.tmdb_id
    if t.sonarr_url:
        status, series = t.client(
            "GET", f"{t.sonarr_url}/api/v3/series", _arr_headers(t.sonarr_key)
        )
        if status != 200 or not isinstance(series, list):
            log.error("sonarr list failed: HTTP %s", status)
        else:
            show = _find(series, "tvdbId", ev.tvdb_id, ev.path)
            if show is None:
                log.info("series not in sonarr (already gone): %s", ev.name)
            else:
                if tmdb_id is None:
                    tmdb_id = _as_int(show.get("tmdbId"))
                if _delete(
                    t.client,
                    f"{t.sonarr_url}/api/v3/series/{show['id']}"
                    "?deleteFiles=false&addImportListExclusion=false",
                    _arr_headers(t.sonarr_key),
                    f"sonarr series {show['id']}",
                ):
                    done.append("sonarr")
    done += _cleanup_seerr(ev, t, "tv", tmdb_id)
    return done


def cleanup_episode(ev: Event, t: Targets) -> list:
    done = []
    if not t.sonarr_url:
        return done
    status, series = t.client(
        "GET", f"{t.sonarr_url}/api/v3/series", _arr_headers(t.sonarr_key)
    )
    if status != 200 or not isinstance(series, list):
        log.error("sonarr list failed: HTTP %s", status)
        return done
    show = _find(series, "tvdbId", ev.tvdb_id, ev.path)
    if show is None:
        log.info("episode series not in sonarr (already gone): %s", ev.name)
        return done
    status, episodes = t.client(
        "GET",
        f"{t.sonarr_url}/api/v3/episode?seriesId={show['id']}",
        _arr_headers(t.sonarr_key),
    )
    if status != 200 or not isinstance(episodes, list):
        log.error("sonarr episode list failed: HTTP %s", status)
        return done
    for ep in episodes:
        match = (
            ev.season is not None
            and _as_int(ep.get("seasonNumber")) == ev.season
            and _as_int(ep.get("episodeNumber")) == ev.episode
        ) or _path_matches(str((ep.get("episodeFile") or {}).get("path") or ""), ev.path)
        if not match:
            continue
        file_id = ep.get("episodeFileId") or (ep.get("episodeFile") or {}).get("id")
        if not file_id:
            log.info("episode has no file in sonarr (already gone): %s", ev.name)
            return done
        if _delete(
            t.client,
            f"{t.sonarr_url}/api/v3/episodefile/{file_id}",
            _arr_headers(t.sonarr_key),
            f"sonarr episodefile {file_id}",
        ):
            done.append("sonarr-episode")
        return done
    log.info("episode not found in sonarr (already gone): %s", ev.name)
    return done


def _cleanup_seerr(
    ev: Event, t: Targets, kind: str, tmdb_id: Optional[int] = None
) -> list:
    tmdb = tmdb_id if tmdb_id is not None else ev.tmdb_id
    if not t.seerr_url or tmdb is None:
        if t.seerr_url and tmdb is None:
            log.info("seerr cleanup skipped: no TMDB id for %s", ev.name)
        return []
    headers = {"X-Api-Key": t.seerr_key, "Accept": "application/json"}
    status, body = t.client("GET", f"{t.seerr_url}/api/v1/{kind}/{tmdb}", headers)
    if status == 404:
        log.info("title not in seerr (already gone): %s", ev.name)
        return []
    if status != 200 or not isinstance(body, dict):
        log.error("seerr lookup failed: HTTP %s", status)
        return []
    media_id = (body.get("mediaInfo") or {}).get("id")
    if media_id is None:
        log.info("seerr has no media record for %s", ev.name)
        return []
    if _delete(
        t.client,
        f"{t.seerr_url}/api/v1/media/{media_id}",
        headers,
        f"seerr media {media_id}",
    ):
        return ["seerr"]
    return []


def handle_payload(payload: Any, targets: Targets) -> list:
    ev = parse_event(payload)
    log.info(
        "ItemDeleted: type=%s name=%r tmdb=%s tvdb=%s path=%r",
        ev.item_type,
        ev.name,
        ev.tmdb_id,
        ev.tvdb_id,
        ev.path,
    )
    if ev.item_type == "Movie":
        return cleanup_movie(ev, targets)
    if ev.item_type == "Series":
        return cleanup_series(ev, targets)
    return cleanup_episode(ev, targets)
