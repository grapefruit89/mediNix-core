# ---
# id: "pkg-learn-remote"
# title: "learn-remote — IR-Fernbedienungslernwerkzeug fuer den Player-Host"
# domain: 50
# folder: "packages/learn-remote"
# status: active
# kind: package
# complexity: 1
# last_reviewed: 2026-12-14
# links:
#   adr: ADR-0000
# ---
{ pkgs }:

pkgs.writers.writePython3Bin "learn-remote" {
  libraries = [ pkgs.python3Packages.evdev ];
} (builtins.readFile ./learn_remote.py)
