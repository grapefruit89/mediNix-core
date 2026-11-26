# ---
# id: "smoke-test"
# title: "Smoke-Test-Helfer (Navidrome-Unit, Port-Isomorphie)"
# domain: 50
# folder: "50-core"
# status: active
# kind: test
# complexity: 2
# last_reviewed: 2026-10-15
# links:
#   adr: ADR-0000
# anchors: ["testing-pyramid", "design-by-contract", "fail-loud"]
# ---
# 50-core/smoke-test.nix
# Smoke-Test für mediNix-core — läuft in `nix flake check` via flake.nix checks.mediNix-smoke
# Minimaler Test: Navidrome-Port/-UID in der Registry == Dezimalrahmen (5530).
{
  config,
  lib,
  ...
}:

let
  cfg = config.medinix;
  # Navidrome: Port 5530 (553 × 10), UID 5530
  navidromePort = 5530;
in
{
  config = lib.mkMerge [
    {
      medinix.navidrome.enable = true;
      # RT-2: WAN stream vhost without pre-seeded admin or explicit ack would
      # fail the build (553 assertion) — this config is eval/build-only.
      medinix.navidrome.setupCompleted = true;
      # trustedCidrs has no broad default anymore (fail-closed) — set one.
      medinix.ingress.trustedCidrs = [
        "10.0.0.0/8"
        "192.168.0.0/16"
      ];
    }
    (lib.mkIf (cfg.enable && cfg.navidrome.enable) {
      # Port-Konsistenz: Registry-Port == erwarteter Navidrome-Port
      assertions = [
        {
          assertion =
            (import ../50-core/registry.nix { inherit lib; }).services.navidrome.port == navidromePort;
          message = "[SMOKE-TEST] Navidrome-Port in Registry != 5530 (Dezimalrahmen verletzt)";
        }
        {
          assertion =
            (import ../50-core/registry.nix { inherit lib; }).services.navidrome.uid == navidromePort;
          message = "[SMOKE-TEST] Navidrome-UID in Registry != 5530 (Dezimalrahmen verletzt)";
        }
      ];
    })
  ];

  # Test-Exit-Check: wenn assertions fehlschlagen → `nix flake check` rot
  # Da assertions im NixOS-Modul-System sind, bricht der Build bei Verletzung.
}
