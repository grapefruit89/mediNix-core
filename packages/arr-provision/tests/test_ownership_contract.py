import os
import unittest
from unittest.mock import patch

from arr_provision.contract import CONTRACT_SCHEMA_VERSION, ProvisioningContract
from arr_provision.ownership import is_managed, ownership_mode, should_prune


class OwnershipTest(unittest.TestCase):
    def test_marker_detection(self) -> None:
        self.assertTrue(is_managed({"tags": ["medinix-managed"]}))
        self.assertTrue(is_managed({"notes": "created by medinix-managed"}))
        self.assertTrue(is_managed({"name": "medinix:sonarr"}))
        self.assertFalse(is_managed({"tags": ["manual"], "name": "Mein Indexer"}))

    def test_prune_fail_closed(self) -> None:
        managed = {"tags": ["medinix-managed"]}
        foreign = {"name": "Mein Indexer"}
        self.assertTrue(should_prune(managed, mode="managed", prune=True))
        self.assertFalse(should_prune(managed, mode="managed", prune=False))
        self.assertFalse(should_prune(managed, mode="ignore", prune=True))
        self.assertFalse(should_prune(foreign, mode="managed", prune=True))

    def test_env_prune_and_invalid_mode(self) -> None:
        with patch.dict(os.environ, {"ARR_PROVISION_PRUNE": "1"}, clear=False):
            self.assertTrue(should_prune({"tags": ["medinix-managed"]}))
        with patch.dict(os.environ, {"ARR_PROVISION_OWNERSHIP_MODE": "kaputt"}, clear=False):
            self.assertEqual(ownership_mode(), "ignore")


class ContractTest(unittest.TestCase):
    def test_roundtrip(self) -> None:
        raw = {
            "service": "sonarr",
            "schemaVersion": CONTRACT_SCHEMA_VERSION,
            "desiredState": {"language": "de"},
            "ownership": "managed",
            "credentials": ["sonarr-apikey"],
            "timeout": 15,
            "failurePolicy": "retry-transient",
        }
        contract = ProvisioningContract.from_mapping(raw)
        self.assertEqual(contract.timeout, 15.0)
        self.assertEqual(contract.to_dict()["desiredState"], {"language": "de"})

    def test_invalid_values_rejected(self) -> None:
        with self.assertRaises(ValueError):
            ProvisioningContract.from_mapping({"service": "", "desiredState": {}})
        with self.assertRaises(ValueError):
            ProvisioningContract.from_mapping({"service": "x", "desiredState": "bad"})
        with self.assertRaises(ValueError):
            ProvisioningContract.from_mapping(
                {"service": "x", "desiredState": {}, "schemaVersion": 99}
            )
        with self.assertRaises(ValueError):
            ProvisioningContract.from_mapping(
                {"service": "x", "desiredState": {}, "ownership": "root"}
            )
        with self.assertRaises(ValueError):
            ProvisioningContract.from_mapping(
                {"service": "x", "desiredState": {}, "timeout": 0}
            )
        # #26: unbekannte Felder fail-closed statt still ignoriert.
        with self.assertRaises(ValueError):
            ProvisioningContract.from_mapping(
                {"service": "x", "desiredState": {}, "surprise": True}
            )


if __name__ == "__main__":
    unittest.main()
