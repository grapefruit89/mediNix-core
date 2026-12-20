"""Ownership markers and fail-closed prune policy for API resources.

Default is never destructive: deletions require explicit ``--prune`` (or
``ARR_PROVISION_PRUNE=1``) and an object marked as managed by medinix.
Objects without ownership metadata stay untouched.
"""

from __future__ import annotations

import os
from typing import Any, Mapping

OWNERSHIP_MODES = ("managed", "adopt", "ignore")
MANAGED_MARKER = "medinix-managed"
MANAGED_PREFIX = "medinix:"


def ownership_mode() -> str:
    value = os.environ.get("ARR_PROVISION_OWNERSHIP_MODE", "managed").strip().lower()
    return value if value in OWNERSHIP_MODES else "ignore"


def is_managed(item: Mapping[str, Any], marker: str = MANAGED_MARKER) -> bool:
    tags = item.get("tags")
    if isinstance(tags, (list, tuple, set)):
        for tag in tags:
            if str(tag) == marker or str(tag) == f"{MANAGED_PREFIX}{marker}":
                return True
    for field in ("notes", "comment", "description"):
        value = item.get(field)
        if isinstance(value, str) and marker in value:
            return True
    name = item.get("name")
    if isinstance(name, str) and name.startswith(MANAGED_PREFIX):
        return True
    return False


def should_prune(
    item: Mapping[str, Any],
    *,
    mode: str | None = None,
    prune: bool | None = None,
    marker: str = MANAGED_MARKER,
) -> bool:
    from arr_provision.common import prune_enabled

    effective_mode = mode if mode in OWNERSHIP_MODES else ownership_mode()
    effective_prune = prune_enabled() if prune is None else prune
    return effective_prune and effective_mode == "managed" and is_managed(item, marker)
