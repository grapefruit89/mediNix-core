"""Unit tests for idempotent Ntfy notification provisioning."""

from __future__ import annotations

import copy
import os
import unittest
from unittest.mock import patch

from arr_provision import notifications_sync
from arr_provision.notifications_sync import (
    build_payload,
    sync_notifications,
    sync_service,
    validate_ntfy_url,
)


def _schema(extra_triggers: bool = True) -> list[dict]:
    entry: dict = {
        "name": "Ntfy",
        "implementation": "Ntfy",
        "implementationName": "Ntfy",
        "configContract": "NtfySettings",
        "enable": False,
        "fields": [
            {"name": "serverUrl", "value": ""},
            {"name": "topics", "value": ""},
            {"name": "accessToken", "value": "stale-token"},
            {"name": "userName", "value": "stale-user"},
            {"name": "password", "value": "stale-pass"},
            {"name": "priority", "value": 3},
            {"name": "tags", "value": ""},
        ],
        "onGrab": True,
        "onDownload": True,
        "onUpgrade": True,
        "onRename": True,
        "onHealthIssue": False,
        "onHealthRestored": False,
        "onImportFailure": False,
        "onEpisodeFileDelete": True,
        "onSeriesDelete": True,
    }
    if extra_triggers:
        entry["onManualInteractionRequired"] = False
    return [
        {
            "name": "Discord",
            "implementation": "Discord",
            "fields": [],
            "onGrab": True,
        },
        entry,
    ]


class FakeArr:
    """In-memory *arr notification API mock."""

    def __init__(self, schema: list[dict]) -> None:
        self.schema = schema
        self.items: list[dict] = []
        self.calls: list[tuple[str, str]] = []
        self.next_id = 1

    def http_json(self, method: str, url: str, *, headers=None, body=None, timeout=30.0):
        self.calls.append((method, url))
        path = url.split("/api/", 1)[1]
        path = "/" + path.split("/", 1)[1]
        if method == "GET" and path == "/notification/schema":
            return 200, copy.deepcopy(self.schema)
        if method == "GET" and path == "/notification":
            return 200, copy.deepcopy(self.items)
        if method == "POST" and path == "/notification":
            new_item = copy.deepcopy(body)
            new_item["id"] = self.next_id
            self.next_id += 1
            self.items.append(new_item)
            return 201, copy.deepcopy(new_item)
        if method == "PUT" and path.startswith("/notification/"):
            item_id = int(path.rsplit("/", 1)[1])
            updated = copy.deepcopy(body)
            updated["id"] = item_id
            for idx, item in enumerate(self.items):
                if item.get("id") == item_id:
                    self.items[idx] = updated
                    return 202, copy.deepcopy(updated)
            return 404, {"error": "not found"}
        return 404, {"error": "unknown route"}

    @property
    def writes(self) -> list[tuple[str, str]]:
        return [(m, u) for m, u in self.calls if m in ("POST", "PUT")]


def _fields(payload: dict) -> dict:
    return {f["name"]: f["value"] for f in payload["fields"]}


class NotificationsPayloadTests(unittest.TestCase):
    def test_sonarr_v3_payload_from_schema(self) -> None:
        payload = build_payload(
            "sonarr",
            _schema(),
            server_url="http://127.0.0.1:5810",
            topic="mediNix",
        )
        self.assertEqual(payload["name"], "mediNix-ntfy")
        self.assertEqual(payload["implementation"], "Ntfy")
        fields = _fields(payload)
        self.assertEqual(fields["serverUrl"], "http://127.0.0.1:5810")
        self.assertEqual(fields["topics"], "mediNix")
        self.assertEqual(fields["accessToken"], "")
        self.assertEqual(fields["userName"], "")
        self.assertEqual(fields["password"], "")
        self.assertTrue(payload["onHealthIssue"])
        self.assertTrue(payload["onHealthRestored"])
        self.assertTrue(payload["onImportFailure"])
        self.assertTrue(payload["onManualInteractionRequired"])
        self.assertFalse(payload["onGrab"])
        self.assertFalse(payload["onDownload"])
        self.assertFalse(payload["onUpgrade"])
        self.assertFalse(payload["onRename"])
        self.assertFalse(payload["onEpisodeFileDelete"])
        self.assertFalse(payload["onSeriesDelete"])

    def test_radarr_v3_payload_from_schema(self) -> None:
        payload = build_payload(
            "radarr",
            _schema(),
            server_url="http://localhost:5810",
            topic="mediNix",
        )
        fields = _fields(payload)
        self.assertEqual(fields["serverUrl"], "http://localhost:5810")
        self.assertTrue(payload["onHealthIssue"])
        self.assertTrue(payload["onHealthRestored"])
        self.assertTrue(payload["onImportFailure"])
        self.assertFalse(payload["onGrab"])
        self.assertFalse(payload["onDownload"])
        self.assertFalse(payload["onUpgrade"])
        self.assertFalse(payload["onRename"])

    def test_prowlarr_v1_payload_from_schema(self) -> None:
        payload = build_payload(
            "prowlarr",
            _schema(extra_triggers=False),
            server_url="http://127.0.0.1:5810",
            topic="mediNix",
        )
        fields = _fields(payload)
        self.assertEqual(fields["serverUrl"], "http://127.0.0.1:5810")
        self.assertEqual(fields["topics"], "mediNix")
        self.assertTrue(payload["onHealthIssue"])
        self.assertTrue(payload["onHealthRestored"])
        self.assertFalse(payload["onGrab"])
        self.assertFalse(payload["onDownload"])
        self.assertFalse(payload["onImportFailure"])
        self.assertNotIn("onManualInteractionRequired", payload)


class NotificationsIdempotencyTests(unittest.TestCase):
    def _run(self, api: FakeArr, topic: str = "mediNix") -> int:
        with patch.object(notifications_sync, "http_json", side_effect=api.http_json):
            return sync_service(
                "sonarr",
                api_base="http://127.0.0.1:5003/api/v3",
                api_key="0123456789abcdef0123456789abcdef",
                server_url="http://127.0.0.1:5810",
                topic=topic,
            )

    def test_post_then_noop_then_put_on_change(self) -> None:
        api = FakeArr(_schema())

        # Run 1: missing -> POST
        self.assertEqual(self._run(api), 1)
        self.assertEqual([m for m, _ in api.writes], ["POST"])
        self.assertEqual(len(api.items), 1)

        # Run 2: identical state -> 0 writes
        writes_before = len(api.writes)
        self.assertEqual(self._run(api), 0)
        self.assertEqual(len(api.writes), writes_before)
        self.assertEqual([m for m, _ in api.writes], ["POST"])

        # Run 3: changed topic -> PUT
        self.assertEqual(self._run(api, topic="mediNix2"), 1)
        self.assertEqual([m for m, _ in api.writes], ["POST", "PUT"])
        self.assertEqual(len(api.items), 1)
        self.assertEqual(_fields(api.items[0])["topics"], "mediNix2")

        # Run 4: drifted trigger flag -> PUT
        api.items[0]["onGrab"] = True
        self.assertEqual(self._run(api, topic="mediNix2"), 1)
        self.assertEqual([m for m, _ in api.writes], ["POST", "PUT", "PUT"])
        self.assertFalse(api.items[0]["onGrab"])


class NotificationsGuardTests(unittest.TestCase):
    def test_external_urls_rejected(self) -> None:
        bad_urls = [
            "https://ntfy.sh",
            "http://ntfy.sh",
            "http://ntfy.sh:80",
            "http://example.org:5810",
            "https://127.0.0.1:5810",
            "http://192.0.2.10:5810",
            "http://127.0.0.1",
            "http://127.0.0.1:5810/evil",
        ]
        for url in bad_urls:
            with self.subTest(url=url):
                with self.assertRaises(ValueError):
                    validate_ntfy_url(url)
                with self.assertRaises(ValueError):
                    build_payload("sonarr", _schema(), server_url=url, topic="mediNix")

    def test_local_urls_accepted(self) -> None:
        self.assertEqual(validate_ntfy_url("http://127.0.0.1:5810"), "http://127.0.0.1:5810")
        self.assertEqual(validate_ntfy_url("http://127.0.58.1:5810"), "http://127.0.58.1:5810")
        self.assertEqual(validate_ntfy_url("http://localhost:5810"), "http://localhost:5810")

    def test_disabled_is_noop_without_http(self) -> None:
        with patch.dict(os.environ, {"NTFY_ENABLED": "0"}, clear=False):
            with patch.object(notifications_sync, "http_json") as mock_http:
                self.assertEqual(sync_notifications(), 0)
                self.assertEqual(mock_http.call_count, 0)


if __name__ == "__main__":
    unittest.main()
