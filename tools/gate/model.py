#!/usr/bin/env -S python3 -B
# tool: gate-model
# role: utility
# entry: python3 -B tools/gate/model.py
"""Gemeinsame Datentypen des Prüfwerkzeugkastens.

Die Typen sind absichtlich klein und standardbibliotheksnah. Sie beschreiben
die deklarative Check-Registry, ohne Fachprüfungen auszuführen.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any


@dataclass(frozen=True)
class Execution:
    kind: str
    command: tuple[str, ...] = ()
    entry: str | None = None
    attr: str | None = None

    def as_dict(self) -> dict[str, Any]:
        data: dict[str, Any] = {"kind": self.kind}
        if self.command:
            data["command"] = list(self.command)
        if self.entry is not None:
            data["entry"] = self.entry
        if self.attr is not None:
            data["attr"] = self.attr
        return data


@dataclass(frozen=True)
class CheckSpec:
    id: str
    title: str
    description: str
    groups: tuple[str, ...]
    profiles: tuple[str, ...]
    blocking: bool
    legacy: bool
    execution: Execution
    sources: tuple[str, ...] = ()
    extra: dict[str, Any] = field(default_factory=dict, compare=False)


@dataclass(frozen=True)
class ProfileSpec:
    name: str
    title: str
    description: str
    kind: str
    members: tuple[str, ...] = ()
    source: str | None = None


@dataclass(frozen=True)
class GroupSpec:
    name: str
    title: str
    description: str


@dataclass(frozen=True)
class Registry:
    schema_version: int
    groups: dict[str, GroupSpec]
    profiles: dict[str, ProfileSpec]
    checks: tuple[CheckSpec, ...]
    inventory: dict[str, Any]

    def check_map(self) -> dict[str, CheckSpec]:
        return {check.id: check for check in self.checks}

    def explicit_profile_members(self, profile: str) -> list[CheckSpec]:
        return [check for check in self.checks if profile in check.profiles]

    def profile_members(self, profile: str) -> list[CheckSpec]:
        """Löst explizite und Vereinigungssprofile in Registry-Reihenfolge auf."""
        selected = self._profile_ids(profile)
        return [check for check in self.checks if check.id in selected]

    def _profile_ids(self, profile: str) -> set[str]:
        spec = self.profiles[profile]
        if spec.kind == "explicit":
            return {check.id for check in self.checks if profile in check.profiles}
        ids: set[str] = set()
        for member in spec.members:
            ids |= self._profile_ids(member)
        return ids

    def group_members(self, group: str) -> list[CheckSpec]:
        return [check for check in self.checks if group in check.groups]
