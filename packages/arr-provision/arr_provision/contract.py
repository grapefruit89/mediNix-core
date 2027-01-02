"""Versioned contract between NixOS and the Python provisioning layer."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Mapping

from arr_provision.ownership import OWNERSHIP_MODES

CONTRACT_SCHEMA_VERSION = 1
FAILURE_POLICIES = ("retry-transient", "fail", "continue")
# #26 fail-closed: unbekannte Felder sind ein Fehler, kein stilles Ignorieren
# (sonst driftet der Nix->Python-Vertrag unbemerkt auseinander).
CONTRACT_FIELDS = frozenset(
    {"service", "schemaVersion", "desiredState", "ownership",
     "credentials", "timeout", "failurePolicy"}
)


@dataclass(frozen=True)
class ProvisioningContract:
    service: str
    desired_state: Mapping[str, Any]
    schema_version: int = CONTRACT_SCHEMA_VERSION
    ownership: str = "managed"
    credentials: tuple[str, ...] = ()
    timeout: float = 30.0
    failure_policy: str = "retry-transient"

    def to_dict(self) -> dict[str, Any]:
        return {
            "service": self.service,
            "schemaVersion": self.schema_version,
            "desiredState": dict(self.desired_state),
            "ownership": self.ownership,
            "credentials": list(self.credentials),
            "timeout": self.timeout,
            "failurePolicy": self.failure_policy,
        }

    @classmethod
    def from_mapping(cls, raw: Mapping[str, Any]) -> "ProvisioningContract":
        if not isinstance(raw, Mapping):
            raise ValueError("contract must be a mapping")
        unknown = sorted(set(raw) - CONTRACT_FIELDS)
        if unknown:
            raise ValueError(f"unknown contract fields: {unknown}")
        service = raw.get("service")
        if not isinstance(service, str) or not service.strip():
            raise ValueError("contract.service must be a non-empty string")
        desired = raw.get("desiredState")
        if not isinstance(desired, Mapping):
            raise ValueError("contract.desiredState must be a mapping")
        schema_version = raw.get("schemaVersion", CONTRACT_SCHEMA_VERSION)
        if schema_version != CONTRACT_SCHEMA_VERSION:
            raise ValueError(f"unsupported contract schemaVersion: {schema_version!r}")
        ownership = raw.get("ownership", "managed")
        if ownership not in OWNERSHIP_MODES:
            raise ValueError(f"invalid ownership mode: {ownership!r}")
        creds_raw = raw.get("credentials", ())
        if not isinstance(creds_raw, (list, tuple)) or not all(
            isinstance(item, str) and item for item in creds_raw
        ):
            raise ValueError("contract.credentials must be a list of non-empty strings")
        timeout = raw.get("timeout", 30.0)
        if isinstance(timeout, bool) or not isinstance(timeout, (int, float)) or timeout <= 0:
            raise ValueError("contract.timeout must be a positive number")
        failure_policy = raw.get("failurePolicy", "retry-transient")
        if failure_policy not in FAILURE_POLICIES:
            raise ValueError(f"invalid failurePolicy: {failure_policy!r}")
        return cls(
            service=service.strip(),
            desired_state=dict(desired),
            schema_version=schema_version,
            ownership=ownership,
            credentials=tuple(creds_raw),
            timeout=float(timeout),
            failure_policy=failure_policy,
        )
