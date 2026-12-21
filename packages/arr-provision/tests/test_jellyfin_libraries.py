"""Unit tests for declarative Jellyfin library reconciliation (Issue #27)."""

from __future__ import annotations

import io
import json
import os
import tempfile
import unittest
import urllib.error
from pathlib import Path
from unittest.mock import patch

from arr_provision import jellyfin_setup
from arr_provision.jellyfin_setup import (
    DesiredLibrary,
    _apply_library_plan,
    _configure_library_options,
    _ensure_libraries,
    _load_desired_libraries,
    plan_library_changes,
)


class _JsonSection:
    def __init__(self, path: str, payload: object) -> None:
        self.path = Path(path)
        self.payload = payload

    def __enter__(self) -> "_JsonSection":
        self.path.write_text(json.dumps(self.payload), encoding="utf-8")
        return self

    def __exit__(self, *args: object) -> None:
        self.path.unlink(missing_ok=True)


class _FakeResponse:
    status = 200

    def __init__(self, payload: bytes = b"{}") -> None:
        self._payload = payload

    def read(self) -> bytes:
        return self._payload

    def __enter__(self) -> "_FakeResponse":
        return self

    def __exit__(self, *args: object) -> None:
        return None


def _desired_library(name: str, collection_type: str, *paths: str) -> DesiredLibrary:
    return DesiredLibrary(name=name, collection_type=collection_type, paths=tuple(paths))


def _existing_library(
    name: str,
    collection_type: str,
    *paths: str,
    item_id: str = "item-1",
    options: dict[str, object] | None = None,
) -> dict[str, object]:
    return {
        "Name": name,
        "CollectionType": collection_type,
        "Locations": list(paths),
        "ItemId": item_id,
        "LibraryOptions": dict(options or {}),
    }


class LoadDesiredLibrariesTest(unittest.TestCase):
    def test_loads_declared_libraries_from_file(self) -> None:
        payload = [
            {
                "name": "Filme",
                "collectionType": "movies",
                "paths": ["/srv/media/movies/"],
                "metadataLanguage": "de",
                "metadataCountryCode": "DE",
                "refreshDays": 7,
                "enableChapterImageExtraction": False,
            },
            {
                "name": "Hörbücher",
                "collectionType": "books",
                "paths": ["/srv/media/audiobooks"],
                "metadataLanguage": None,
                "metadataCountryCode": None,
                "refreshDays": 1,
                "enableChapterImageExtraction": True,
            },
        ]
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "libraries.json")
            with _JsonSection(path, payload):
                with patch.dict(os.environ, {"JELLYFIN_LIBRARIES_FILE": path}, clear=False):
                    desired = _load_desired_libraries()
        self.assertEqual([lib.name for lib in desired], ["Filme", "Hörbücher"])
        self.assertEqual(desired[0].paths, ("/srv/media/movies",))
        self.assertEqual(desired[0].metadata_language, "de")
        self.assertEqual(desired[0].refresh_days, 7)
        self.assertFalse(desired[0].enable_chapter_image_extraction)
        self.assertIsNone(desired[1].metadata_language)

    def test_missing_env_fails_closed(self) -> None:
        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop("JELLYFIN_LIBRARIES_FILE", None)
            with self.assertRaises(ValueError):
                _load_desired_libraries()

    def test_rejects_overlapping_paths(self) -> None:
        payload = [
            {"name": "Bücher", "collectionType": "books", "paths": ["/srv/media/books"]},
            {
                "name": "Hörbücher",
                "collectionType": "books",
                "paths": ["/srv/media/books/audiobooks"],
            },
        ]
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "libraries.json")
            with _JsonSection(path, payload):
                with patch.dict(os.environ, {"JELLYFIN_LIBRARIES_FILE": path}, clear=False):
                    with self.assertRaisesRegex(ValueError, "ueberlappt"):
                        _load_desired_libraries()

    def test_rejects_relative_path(self) -> None:
        payload = [{"name": "Filme", "collectionType": "movies", "paths": ["media/movies"]}]
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "libraries.json")
            with _JsonSection(path, payload):
                with patch.dict(os.environ, {"JELLYFIN_LIBRARIES_FILE": path}, clear=False):
                    with self.assertRaisesRegex(ValueError, "absolut"):
                        _load_desired_libraries()


class PlanLibrariesTest(unittest.TestCase):
    def test_create_missing_library(self) -> None:
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies")], []
        )
        self.assertEqual(errors, [])
        self.assertEqual(
            plan,
            [
                {
                    "op": "create",
                    "name": "Filme",
                    "collection_type": "movies",
                    "paths": ["/srv/media/movies"],
                }
            ],
        )

    def test_third_library_without_code_change(self) -> None:
        plan, errors = plan_library_changes(
            [_desired_library("Anime", "tvshows", "/srv/media/anime")], []
        )
        self.assertEqual(errors, [])
        self.assertEqual(plan[0]["name"], "Anime")
        self.assertEqual(plan[0]["op"], "create")

    def test_existing_library_is_idempotent(self) -> None:
        existing = [_existing_library("Filme", "movies", "/srv/media/movies")]
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies/")], existing
        )
        self.assertEqual(plan, [])
        self.assertEqual(errors, [])

    def test_missing_path_is_added(self) -> None:
        existing = [_existing_library("Filme", "movies", "/srv/media/movies-old")]
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies-new")], existing
        )
        self.assertEqual(errors, [])
        self.assertEqual(
            plan,
            [
                {
                    "op": "add_paths",
                    "name": "Filme",
                    "collection_type": "movies",
                    "paths": ["/srv/media/movies-new"],
                }
            ],
        )

    def test_collection_type_conflict_fails_closed(self) -> None:
        existing = [_existing_library("Serien", "movies", "/srv/media/series")]
        plan, errors = plan_library_changes(
            [_desired_library("Serien", "tvshows", "/srv/media/series")], existing
        )
        self.assertEqual(plan, [])
        self.assertTrue(any("collectionType-Drift" in error for error in errors))

    def test_foreign_library_is_never_touched(self) -> None:
        existing = [_existing_library("Fremd", "movies", "/srv/media/fremd")]
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies")], existing
        )
        self.assertEqual(errors, [])
        self.assertEqual([item["name"] for item in plan], ["Filme"])
        self.assertFalse(any(item["name"] == "Fremd" for item in plan))
        self.assertFalse(any(item["op"] in ("delete", "remove") for item in plan))

    def test_exact_path_collision_fails_closed(self) -> None:
        existing = [_existing_library("Fremd", "movies", "/srv/media/movies")]
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies")], existing
        )
        self.assertEqual(plan, [])
        self.assertTrue(any("Pfadkonflikt" in error for error in errors))

    def test_nested_path_collision_fails_closed(self) -> None:
        existing = [_existing_library("Fremd", "movies", "/srv/media")]
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies")], existing
        )
        self.assertEqual(plan, [])
        self.assertTrue(any("Pfadkonflikt" in error for error in errors))

    def test_no_delete_operation_ever_planned_for_extra_existing_path(self) -> None:
        existing = [_existing_library("Filme", "movies", "/srv/media/movies", "/srv/media/extra")]
        plan, errors = plan_library_changes(
            [_desired_library("Filme", "movies", "/srv/media/movies")], existing
        )
        self.assertEqual(plan, [])
        self.assertEqual(errors, [])


class ApplyAndVerifyLibrariesTest(unittest.TestCase):
    def test_ensure_create_applies_and_verifies(self) -> None:
        desired = [_desired_library("Filme", "movies", "/srv/media/movies")]
        with (
            patch.object(jellyfin_setup, "_list_libraries", return_value=[]),
            patch.object(jellyfin_setup, "_apply_library_plan", return_value=True) as apply_mock,
            patch.object(jellyfin_setup, "_verify_libraries", return_value=True) as verify_mock,
        ):
            self.assertTrue(_ensure_libraries("http://127.0.0.1:5510", "tok", desired))
        apply_mock.assert_called_once()
        self.assertEqual(apply_mock.call_args.args[2][0]["op"], "create")
        verify_mock.assert_called_once()

    def test_ensure_second_run_is_noop(self) -> None:
        desired = [_desired_library("Filme", "movies", "/srv/media/movies")]
        existing = [_existing_library("Filme", "movies", "/srv/media/movies")]
        with (
            patch.object(jellyfin_setup, "_list_libraries", return_value=existing),
            patch.object(jellyfin_setup, "_apply_library_plan") as apply_mock,
            patch.object(jellyfin_setup, "_verify_libraries") as verify_mock,
        ):
            self.assertTrue(_ensure_libraries("http://127.0.0.1:5510", "tok", desired))
        apply_mock.assert_not_called()
        verify_mock.assert_not_called()

    def test_ensure_type_drift_fails_without_write(self) -> None:
        desired = [_desired_library("Filme", "movies", "/srv/media/movies")]
        existing = [_existing_library("Filme", "tvshows", "/srv/media/movies")]
        with (
            patch.object(jellyfin_setup, "_list_libraries", return_value=existing),
            patch.object(jellyfin_setup, "_apply_library_plan") as apply_mock,
        ):
            self.assertFalse(_ensure_libraries("http://127.0.0.1:5510", "tok", desired))
        apply_mock.assert_not_called()

    def test_apply_create_uses_virtual_folders_query(self) -> None:
        plan = [
            {
                "op": "create",
                "name": "Hörbücher",
                "collection_type": "books",
                "paths": ["/srv/media/audiobooks"],
            }
        ]
        captured: list[object] = []

        def _urlopen(request, timeout=30.0):  # type: ignore[no-untyped-def]
            captured.append(request)
            return _FakeResponse()

        with patch.object(jellyfin_setup.urllib.request, "urlopen", side_effect=_urlopen):
            self.assertTrue(_apply_library_plan("http://127.0.0.1:5510", "tok", plan))
        self.assertEqual(len(captured), 1)
        request = captured[0]
        self.assertIn("/Library/VirtualFolders?", request.full_url)
        self.assertIn("name=H%C3%B6rb%C3%BCcher", request.full_url)
        self.assertIn("collectionType=books", request.full_url)
        self.assertIn("paths=%2Fsrv%2Fmedia%2Faudiobooks", request.full_url)

    def test_apply_add_path_posts_media_path_dto(self) -> None:
        plan = [
            {
                "op": "add_paths",
                "name": "Filme",
                "collection_type": "movies",
                "paths": ["/srv/media/movies-2"],
            }
        ]
        with patch.object(jellyfin_setup, "http_json", return_value=(200, None)) as http_mock:
            self.assertTrue(_apply_library_plan("http://127.0.0.1:5510", "tok", plan))
        http_mock.assert_called_once()
        method, url = http_mock.call_args.args[:2]
        self.assertEqual(method, "POST")
        self.assertEqual(url, "http://127.0.0.1:5510/Library/VirtualFolders/Paths")
        self.assertEqual(
            http_mock.call_args.kwargs["body"],
            {"Name": "Filme", "Path": "/srv/media/movies-2"},
        )

    def test_apply_http_error_fails_closed(self) -> None:
        plan = [
            {
                "op": "create",
                "name": "Filme",
                "collection_type": "movies",
                "paths": ["/srv/media/movies"],
            }
        ]

        def _urlopen(request, timeout=30.0):  # type: ignore[no-untyped-def]
            raise urllib.error.HTTPError(request.full_url, 400, "bad", {}, io.BytesIO(b"bad"))

        with patch.object(jellyfin_setup.urllib.request, "urlopen", side_effect=_urlopen):
            self.assertFalse(_apply_library_plan("http://127.0.0.1:5510", "tok", plan))


class LibraryOptionsTest(unittest.TestCase):
    def _env(self) -> dict[str, str]:
        return {
            "JELLYFIN_LIBRARY_REFRESH_DAYS": "1",
            "JELLYFIN_ENABLE_CHAPTER_EXTRACTION": "1",
            "JELLYFIN_METADATA_LANGUAGE": "",
            "JELLYFIN_METADATA_COUNTRY": "",
        }

    def test_options_already_in_sync_no_write(self) -> None:
        options = {
            "EnableChapterImageExtraction": True,
            "ExtractChapterImagesDuringLibraryScan": True,
            "AutomaticRefreshIntervalDays": 1,
            "EnablePhotos": True,
            **jellyfin_setup._READ_ONLY_LIBRARY_OPTIONS,
        }
        existing = [_existing_library("Filme", "movies", "/srv/media/movies", options=options)]
        with patch.dict(os.environ, self._env(), clear=False):
            with (
                patch.object(jellyfin_setup, "_list_libraries", return_value=existing),
                patch.object(jellyfin_setup, "http_json") as http_mock,
            ):
                self.assertTrue(
                    _configure_library_options(
                        "http://127.0.0.1:5510",
                        "tok",
                        [_desired_library("Filme", "movies", "/srv/media/movies")],
                    )
                )
        http_mock.assert_not_called()

    def test_options_drift_updates_only_managed_fields_and_readonly_flags(self) -> None:
        options = {
            "EnableChapterImageExtraction": False,
            "ExtractChapterImagesDuringLibraryScan": False,
            "AutomaticRefreshIntervalDays": 9,
            "EnablePhotos": True,
            "SaveLocalMetadata": True,
            "SaveSubtitlesWithMedia": True,
            "SaveLyricsWithMedia": True,
            "SaveTrickplayWithMedia": True,
        }
        existing = [_existing_library("Filme", "movies", "/srv/media/movies", options=options)]
        desired = DesiredLibrary(
            name="Filme",
            collection_type="movies",
            paths=("/srv/media/movies",),
            metadata_language="de",
            metadata_country_code="DE",
            refresh_days=2,
            enable_chapter_image_extraction=True,
        )
        with patch.dict(os.environ, self._env(), clear=False):
            with (
                patch.object(jellyfin_setup, "_list_libraries", return_value=existing),
                patch.object(jellyfin_setup, "http_json", return_value=(204, None)) as http_mock,
            ):
                self.assertTrue(_configure_library_options("http://127.0.0.1:5510", "tok", [desired]))
        http_mock.assert_called_once()
        body = http_mock.call_args.kwargs["body"]
        self.assertEqual(body["Id"], "item-1")
        updated = body["LibraryOptions"]
        self.assertTrue(updated["EnablePhotos"])
        self.assertEqual(updated["AutomaticRefreshIntervalDays"], 2)
        self.assertEqual(updated["PreferredMetadataLanguage"], "de")
        self.assertEqual(updated["MetadataCountryCode"], "DE")
        self.assertTrue(updated["EnableChapterImageExtraction"])
        for key in jellyfin_setup._READ_ONLY_LIBRARY_OPTIONS:
            self.assertFalse(updated[key])


if __name__ == "__main__":
    unittest.main()
