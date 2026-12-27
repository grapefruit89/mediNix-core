#!/usr/bin/env python3
"""Bind-Guard-Probe (#163): Wegwerf-Unit-Bindtest, nur mit Host-Freigabe.

Ohne --host-confirmed gibt das Skript nur den exakten Plan aus (Dry-Run)
und fasst keinen Host an. Mit Freigabe auf dem Zielhost: fremde Unit
versucht Registry-Port zu binden, Bind muss scheitern, danach
DropInPaths/SocketBindDeny und failed Units dokumentieren.
Kein Eingriff in produktive Dienste, Wegwerf-Unit wird entfernt.
"""
from __future__ import annotations
import sys

PORT = 5510

def plan(port: int = PORT) -> list[str]:
    return [
        f"systemd-run --unit=medinix-bind-probe --property=SocketBindDeny=any python3 -c \"import socket; s=socket.socket(); s.bind(('127.0.55.1',{port})); s.listen()\"",
        "systemctl show medinix-bind-probe -p DropInPaths -p SocketBindDeny -p Result",
        "systemctl --failed --no-legend",
        "systemctl stop medinix-bind-probe; systemctl reset-failed medinix-bind-probe",
    ]

def main(argv: list[str]) -> int:
    if "--host-confirmed" not in argv:
        print("DRY-RUN (#163): kein Host angefasst. Plan nach Luigis Freigabe auf q958:")
        for cmd in plan():
            print(f"  {cmd}")
        print("Erwartung: Bind scheitert, 0 failed Units danach, Ausgabe ohne Secrets ins Issue.")
        return 0
    print("FAIL: Host-Ausfuehrung nur manuell auf q958 nach Freigabe, nicht aus dem Repo-Gate.", file=sys.stderr)
    return 2

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
