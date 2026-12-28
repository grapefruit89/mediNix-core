#!/usr/bin/env python3
"""Superpowers-Pilot #109-#112: kleine, reversible Klassifikation statt Rollout.

Karte: #108. Dieses Modul aktiviert nichts auf einem Host. Es fixiert nur
fail-closed Regeln, an denen ein späterer Dienst-Pilot gemessen wird.
Schwere Entscheidungen (Landlock-Wrapper, OOM-Werte je Host, Watchdog je
Dienst, IPv6/DNS-Topologie) bleiben geparkt.
"""
from __future__ import annotations

# #110: Rangfolge statt 30 Handwerten. Niedriger = später OOM-Opfer.
CGROUP_CLASSES = {
    "critical": {"oom_score_adjust": -900, "cpu_weight": 200, "io_weight": 200},
    "standard": {"oom_score_adjust": 0, "cpu_weight": 100, "io_weight": 100},
    "batch": {"oom_score_adjust": 500, "cpu_weight": 50, "io_weight": 50},
    "transcode": {"oom_score_adjust": 800, "cpu_weight": 25, "io_weight": 25},
}

# #111: Nur echte sd_notify-Dienste bekommen WatchdogSec. Kein Timer-Polling.
WATCHDOG_POLICY = {
    "requires_sd_notify": True,
    "timer_healthcheck_allowed": False,
    "restart": "on-failure",
    "restart_sec_min": 2,
    "start_limit_burst_max": 5,
    "alarm_on_start_limit": True,
}

# #112: Invarianten, keine Host-Topologie. DoT strikt ist Bestand (#500).
DNS_POLICY = {
    "dot": "strict",
    "dnssec_validation": "required-where-upstream-supports",
    "split_dns_home_arpa": True,
    "mdns_scope": "lan-only",
    "rebinding_protection": True,
    "ipv6_firewall_parity": True,
    "wildcard_bind_allowed": False,
}


def validate_landlock_paths(paths: list[str]) -> list[str]:
    """#109: Nur abgeleitete State-/Library-Pfade, nie / oder Systempfade."""
    errors = []
    for path in paths:
        if not path.startswith(("/var/lib/", "/var/cache/")):
            errors.append(f"Landlock-Pfad nicht abgeleitet: {path}")
        if ".." in path.split("/"):
            errors.append(f"Landlock-Pfad mit .. verboten: {path}")
    return errors


def validate_cgroup_class(name: str, memory_high: int, memory_max: int) -> list[str]:
    errors = []
    if name not in CGROUP_CLASSES:
        errors.append(f"Unbekannte Cgroup-Klasse: {name}")
    if memory_high <= 0 or memory_max <= 0 or memory_high >= memory_max:
        errors.append("MemoryHigh muss positiv und kleiner als MemoryMax sein")
    return errors


def validate_watchdog(sd_notify: bool, timer_healthcheck: bool) -> list[str]:
    errors = []
    if WATCHDOG_POLICY["requires_sd_notify"] and not sd_notify:
        errors.append("WatchdogSec nur fuer sd_notify-Dienste")
    if timer_healthcheck:
        errors.append("Timer-Healthcheck ist Polling und verboten")
    return errors


def main() -> int:
    # Rangfolge muss strikt steigen: critical zuletzt, transcode zuerst.
    order = [CGROUP_CLASSES[k]["oom_score_adjust"] for k in
             ("critical", "standard", "batch", "transcode")]
    assert order == sorted(order) and len(set(order)) == 4
    assert validate_landlock_paths(["/var/lib/example"]) == []
    print("superpowers-pilot: 4 Piloten klassifiziert, kein Host-Rollout")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
