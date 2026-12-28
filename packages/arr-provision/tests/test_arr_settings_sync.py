"""Unit tests for Readarr/Lidarr root-folder sync on the v1 API."""

from __future__ import annotations

import os
import unittest
from unittest.mock import call, patch

from arr_provision.arr_settings_sync import sync_arr_settings


class ArrSettingsRootFolderTest(unittest.TestCase):
    def test_readarr_and_lidarr_use_v1_root_folder_only(self) -> None:
        env = {
            "SYNC_RADARR": "0",
            "SYNC_SONARR": "0",
            "SYNC_READARR": "1",
            "SYNC_LIDARR": "1",
            "READARR_HOST": "127.0.0.1",
            "READARR_PORT": "5340",
            "READARR_KEY_FILE": "/run/credentials/test/readarr-apikey",
            "READARR_ROOT_FOLDER": "/srv/media/books",
            "LIDARR_HOST": "127.0.0.1",
            "LIDARR_PORT": "5350",
            "LIDARR_KEY_FILE": "/run/credentials/test/lidarr-apikey",
            "LIDARR_ROOT_FOLDER": "/srv/media/music",
        }
        with patch.dict(os.environ, env, clear=False):
            with (
                patch(
                    "arr_provision.arr_settings_sync.read_key_file", return_value="key"
                ),
                patch(
                    "arr_provision.arr_settings_sync._ensure_root_folder"
                ) as root_mock,
                patch(
                    "arr_provision.arr_settings_sync._set_repacks_do_not_prefer"
                ) as repacks_mock,
                patch(
                    "arr_provision.arr_settings_sync._set_profiles_language_any"
                ) as profiles_mock,
            ):
                self.assertEqual(sync_arr_settings(), 0)
        self.assertEqual(
            root_mock.call_args_list,
            [
                call(
                    "http://127.0.0.1:5340/api/v1", "key", "/srv/media/books", "Readarr"
                ),
                call(
                    "http://127.0.0.1:5350/api/v1", "key", "/srv/media/music", "Lidarr"
                ),
            ],
        )
        repacks_mock.assert_not_called()
        profiles_mock.assert_not_called()


if __name__ == "__main__":
    unittest.main()


class HostPolicyTest(unittest.TestCase):
    def test_external_no_analytics_idempotent(self) -> None:
        from arr_provision.arr_settings_sync import _set_host_policy

        body = {"updateMechanism": "builtIn", "updateAutomatically": True, "analyticsEnabled": True}
        with patch(
            "arr_provision.arr_settings_sync.http_json",
            side_effect=[(200, dict(body)), (200, {})],
        ) as mock:
            _set_host_policy("http://127.0.0.1:5320/api/v3", "key", "Sonarr")
        put = mock.call_args_list[1]
        self.assertEqual(put.args[0], "PUT")
        self.assertEqual(put.kwargs["body"]["updateMechanism"], "external")
        self.assertFalse(put.kwargs["body"]["updateAutomatically"])
        self.assertFalse(put.kwargs["body"]["analyticsEnabled"])

    def test_already_external_no_put(self) -> None:
        from arr_provision.arr_settings_sync import _set_host_policy

        body = {"updateMechanism": "external", "updateAutomatically": False}
        with patch(
            "arr_provision.arr_settings_sync.http_json", return_value=(200, body)
        ) as mock:
            _set_host_policy("http://127.0.0.1:5320/api/v3", "key", "Sonarr")
        self.assertEqual(mock.call_count, 1)
