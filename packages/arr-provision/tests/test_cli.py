"""Unit tests for arr-provision unified CLI and symlink dispatch."""

import os
import unittest
from unittest.mock import patch

from arr_provision.cli import ALIAS_MAP, build_parser, _collect_readiness_targets, main


class CliTests(unittest.TestCase):
    def test_alias_map(self) -> None:
        self.assertEqual(ALIAS_MAP["arr-sync-keys"], "keys")
        self.assertEqual(ALIAS_MAP["arr-sync-settings"], "settings")
        self.assertEqual(ALIAS_MAP["arr-sync-download-clients"], "clients")
        self.assertEqual(ALIAS_MAP["arr-sync-prowlarr"], "prowlarr")
        self.assertEqual(ALIAS_MAP["arr-sync-locale"], "locale")
        self.assertEqual(ALIAS_MAP["arr-sync-profiles"], "profiles")
        self.assertEqual(ALIAS_MAP["arr-sync-jellyfin"], "jellyfin")
        self.assertEqual(ALIAS_MAP["arr-sync-seerr"], "seerr")

    def test_parser_subcommands(self) -> None:
        parser = build_parser()
        args = parser.parse_args(["keys"])
        self.assertEqual(args.subcommand, "keys")

        args = parser.parse_args(["all", "--debug", "--dry-run", "--no-preflight"])
        self.assertEqual(args.subcommand, "all")
        self.assertTrue(args.debug)
        self.assertTrue(args.dry_run)
        self.assertTrue(args.no_preflight)

        args = parser.parse_args(["clients"])
        self.assertEqual(args.subcommand, "clients")

    def test_parser_plan_ready_prune(self) -> None:
        parser = build_parser()
        args = parser.parse_args(["plan", "--prune", "--ownership-mode", "ignore"])
        self.assertEqual(args.subcommand, "plan")
        self.assertTrue(args.prune)
        self.assertEqual(args.ownership_mode, "ignore")
        args = parser.parse_args(["ready", "--timeout", "5"])
        self.assertEqual(args.subcommand, "ready")
        self.assertEqual(args.timeout, 5.0)

    @patch("arr_provision.cli._preflight_readiness", return_value=True)
    def test_main_sets_plan_and_prune_env(self, mock_preflight) -> None:
        with patch("arr_provision.cli.run_all", return_value=0) as mock_all:
            with patch("sys.argv", ["arr-provision", "plan", "--prune"]):
                self.assertEqual(main(["plan", "--prune"]), 0)
            mock_all.assert_called_once()
            self.assertEqual(os.environ["ARR_PROVISION_DRY_RUN"], "1")
            self.assertEqual(os.environ["ARR_PROVISION_PRUNE"], "0")

        with patch("arr_provision.cli.run_all", return_value=0):
            with patch("sys.argv", ["arr-provision", "all", "--prune", "--ownership-mode", "ignore"]):
                self.assertEqual(main(["all", "--prune", "--ownership-mode", "ignore"]), 0)
            self.assertEqual(os.environ["ARR_PROVISION_DRY_RUN"], "0")
            self.assertEqual(os.environ["ARR_PROVISION_PRUNE"], "1")
            self.assertEqual(os.environ["ARR_PROVISION_OWNERSHIP_MODE"], "ignore")

    def test_collect_readiness_targets_from_env(self) -> None:
        # Issue #245: Arr targets come from ARR_TARGETS_JSON (generated
        # from medinix.manifest), SYNC_<NAME> selects the phase subset.
        import json

        env = {
            "ARR_TARGETS_JSON": json.dumps(
                [
                    {
                        "name": "sonarr",
                        "host": "127.0.53.2",
                        "port": 5320,
                        "healthPath": "/api/v3/system/status",
                    },
                    {
                        "name": "radarr",
                        "host": "127.0.53.3",
                        "port": 5330,
                        "healthPath": "/api/v3/system/status",
                    },
                    {
                        "name": "prowlarr",
                        "host": "127.0.53.6",
                        "port": 5360,
                        "healthPath": "/api/v1/system/status",
                    },
                ]
            ),
            "SYNC_SONARR": "1",
            "SYNC_PROWLARR": "1",
            "SYNC_RADARR": "0",
        }
        with patch.dict(os.environ, env, clear=True):
            targets = _collect_readiness_targets()
            names = [t.name for t in targets]
            self.assertIn("sonarr", names)
            self.assertIn("prowlarr", names)
            self.assertNotIn("radarr", names)

    @patch("arr_provision.cli._preflight_readiness", return_value=True)
    @patch("arr_provision.cli.run_keys")
    def test_main_symlink_dispatch(self, mock_run_keys, mock_preflight) -> None:
        mock_run_keys.return_value = 0
        with patch("sys.argv", ["/nix/store/test/bin/arr-sync-keys"]):
            exit_code = main([])
            self.assertEqual(exit_code, 0)
            mock_run_keys.assert_called_once()
            mock_preflight.assert_called_once()

    @patch("arr_provision.cli._preflight_readiness", return_value=False)
    @patch("arr_provision.cli.run_jellyfin")
    def test_subcommand_preflight_failure_fails_closed(self, mock_run_jellyfin, mock_preflight) -> None:
        with patch("sys.argv", ["arr-provision", "jellyfin"]):
            exit_code = main(["jellyfin"])
            self.assertEqual(exit_code, 75)
            mock_run_jellyfin.assert_not_called()
