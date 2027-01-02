# ---
# id: "smoke-tests"
# kind: module
# num: 506
# title: "Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start"
# status: active
# anchors: ["testing-pyramid", "design-by-contract", "site-reliability-engineering"]
# upstream: "intern"
# ---
# 50-foundation/506-smoke-tests.nix — nur Eval-Modul; VM-Tests in tests/vm/ (#166).
#
# Zusammengelegt am 2026-12-11: `smoke-test.nix` (1,9 KiB, NixOS-Modul fuer
# `checks.mediNix-smoke`) und `vm-smoke-test.nix` (3,2 KiB, QEMU-Test fuer
# `checks.smoke-test`) pruefen denselben Vertrag (Port == UID == num*10).
#
# Benutzung in flake.nix:
#   let st = import ./5-medinix-core/50-foundation/506-smoke-tests.nix {
#         inherit pkgs; inputs = { inherit self; }; };
#   in  st.module   # in die modules-Liste
# #
# TODO(#27 / S-58, ungetestet): eigener Jellyfin-VM-Smoke-Test (Start, HTTP-Health,
# Manifest-Eintrag, gerenderte Caddy-Route, Loeschtest, Provisioning-Idempotenz)
# auf einem parametrisierbaren Harness. Kein Bestandteil dieses Grundsteins;
# Messung/Verifikation bewusst spaeter.
_: {
  # NixOS-Modul: prueft die Registry-Werte im evaluierten System.
  module = # 50-foundation/506-smoke-tests.nix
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
            "fd00::/8"
          ];
          # WAN-Klasse (navidrome = public) braucht WAN-TLS + Host-Domain:
          # ACME (acmeHost), nicht tls.mode = "internal" (LAN-only, #257).
          medinix.domain = "example.com";
          medinix.ingress.tls.mode = "off";
          medinix.ingress.tls.acmeHost = "example.com";
          medinix.ingress.tls.acmeCredential = "/var/lib/credstore.encrypted/cf-acme.cred";
          # Navidrome ist public (forward_auth -> Pocket ID + ExtAuth-Header).
          medinix.ingress.auth.mode = "forward-auth";
          medinix.ingress.auth.forwardAuthUpstream = "http://127.0.0.1:5170";
          medinix.authProxyPresent = true;
        }
        (lib.mkIf (cfg.enable && cfg.navidrome.enable) {
          # Port-Konsistenz: Registry-Port == erwarteter Navidrome-Port
          assertions =
            let
              nav = config.medinix.manifest.navidrome;
            in
            [
              {
                assertion =
                  nav.port == null && nav.transport == "uds" && nav.udsPath == "/run/navidrome/navidrome.sock";
                message = "[SMOKE-TEST] Navidrome muss UDS-Dienst ohne TCP-Port sein (port = null)";
              }
              {
                assertion = nav.uid == navidromePort;
                message = "[SMOKE-TEST] Navidrome-UID im Manifest != 5530 (Dezimalrahmen verletzt)";
              }
            ];
        })
      ];

      # Test-Exit-Check: wenn assertions fehlschlagen → `nix flake check` rot
      # Da assertions im NixOS-Modul-System sind, bricht der Build bei Verletzung.
    };
}
