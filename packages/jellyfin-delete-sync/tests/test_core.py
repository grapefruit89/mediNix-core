import unittest

from jellyfin_delete_sync.core import PayloadError, Targets, handle_payload, parse_event


class FakeClient:
    def __init__(self, routes):
        self.routes = routes  # (method, url-substring) -> (status, body)
        self.calls = []

    def __call__(self, method, url, headers):
        self.calls.append((method, url))
        for (m, needle), resp in self.routes.items():
            if m == method and needle in url:
                return resp
        return 404, None


def targets(client):
    return Targets(
        radarr_url="http://radarr.example.invalid",
        radarr_key="rk",
        sonarr_url="http://sonarr.example.invalid",
        sonarr_key="sk",
        seerr_url="http://seerr.example.invalid",
        seerr_key="ek",
        client=client,
    )


class ParseTest(unittest.TestCase):
    def test_movie_payload(self):
        ev = parse_event(
            {
                "NotificationType": "ItemDeleted",
                "ItemType": "Movie",
                "Name": "Example",
                "Provider_tmdb": "123",
                "Path": "/media/movies/Example/example.mkv",
            }
        )
        self.assertEqual(ev.tmdb_id, 123)

    def test_unknown_type_fails_closed(self):
        with self.assertRaises(PayloadError):
            parse_event({"NotificationType": "PlaybackStart", "ItemType": "Movie"})

    def test_no_identity_fails_closed(self):
        with self.assertRaises(PayloadError):
            parse_event({"NotificationType": "ItemDeleted", "ItemType": "Movie"})


class CleanupTest(unittest.TestCase):
    def test_movie_removed_everywhere_without_exclusion(self):
        client = FakeClient(
            {
                ("GET", "/api/v3/movie"): (200, [{"id": 7, "tmdbId": 123, "path": "/media/movies/Example"}]),
                ("DELETE", "/api/v3/movie/7"): (200, None),
                ("GET", "/api/v1/movie/123"): (200, {"mediaInfo": {"id": 42}}),
                ("DELETE", "/api/v1/media/42"): (204, None),
            }
        )
        done = handle_payload(
            {"NotificationType": "ItemDeleted", "ItemType": "Movie", "Provider_tmdb": 123},
            targets(client),
        )
        self.assertEqual(done, ["radarr", "seerr"])
        delete_url = [u for m, u in client.calls if m == "DELETE" and "movie" in u][0]
        self.assertIn("deleteFiles=false", delete_url)
        self.assertIn("addImportExclusion=false", delete_url)

    def test_series_removed(self):
        client = FakeClient(
            {
                ("GET", "/api/v3/series"): (200, [{"id": 3, "tvdbId": 999, "path": "/media/series/Example"}]),
                ("DELETE", "/api/v3/series/3"): (200, None),
                ("GET", "/api/v1/tv/555"): (404, None),
            }
        )
        done = handle_payload(
            {
                "NotificationType": "ItemDeleted",
                "ItemType": "Series",
                "Provider_tvdb": 999,
                "Provider_tmdb": 555,
            },
            targets(client),
        )
        self.assertEqual(done, ["sonarr"])

    def test_episode_only(self):
        client = FakeClient(
            {
                ("GET", "/api/v3/series"): (200, [{"id": 3, "tvdbId": 999, "path": "/media/series/Example"}]),
                ("GET", "/api/v3/episode?seriesId=3"): (
                    200,
                    [
                        {"seasonNumber": 1, "episodeNumber": 1, "episodeFileId": 10},
                        {"seasonNumber": 1, "episodeNumber": 2, "episodeFileId": 11},
                    ],
                ),
                ("DELETE", "/api/v3/episodefile/11"): (200, None),
            }
        )
        done = handle_payload(
            {
                "NotificationType": "ItemDeleted",
                "ItemType": "Episode",
                "Provider_tvdb": 999,
                "SeasonNumber": 1,
                "EpisodeNumber": 2,
            },
            targets(client),
        )
        self.assertEqual(done, ["sonarr-episode"])
        self.assertFalse(any("series/3" in u for _, u in client.calls))

    def test_already_gone_is_idempotent(self):
        client = FakeClient(
            {
                ("GET", "/api/v3/movie"): (200, []),
                ("GET", "/api/v1/movie/123"): (404, None),
            }
        )
        done = handle_payload(
            {"NotificationType": "ItemDeleted", "ItemType": "Movie", "Provider_tmdb": 123},
            targets(client),
        )
        self.assertEqual(done, [])

    def test_movie_path_only_resolves_tmdb_for_seerr(self):
        client = FakeClient(
            {
                ("GET", "/api/v3/movie"): (
                    200,
                    [{"id": 7, "tmdbId": 123, "path": "/media/movies/Example"}],
                ),
                ("DELETE", "/api/v3/movie/7"): (200, None),
                ("GET", "/api/v1/movie/123"): (200, {"mediaInfo": {"id": 42}}),
                ("DELETE", "/api/v1/media/42"): (204, None),
            }
        )
        done = handle_payload(
            {
                "NotificationType": "ItemDeleted",
                "ItemType": "Movie",
                "Path": "/media/movies/Example/example.mkv",
            },
            targets(client),
        )
        self.assertEqual(done, ["radarr", "seerr"])


if __name__ == "__main__":
    unittest.main()
