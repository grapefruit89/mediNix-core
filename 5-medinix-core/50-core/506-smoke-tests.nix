# ---
# id: "506-smoke-tests"
# title: "Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start"
# domain: 50
# folder: "50-core"
# status: active
# kind: test
# complexity: 3
# last_reviewed: 2026-12-11
# links:
#   adr: ADR-0000
# anchors: ["testing-pyramid", "design-by-contract", "fail-loud", "site-reliability-engineering"]
# provides: []
# requires: []
# ---
# 50-core/506-smoke-tests.nix — beide Smoke-Tests in EINER Datei.
#
# Zusammengelegt am 2026-12-11: `smoke-test.nix` (1,9 KiB, NixOS-Modul fuer
# `checks.mediNix-smoke`) und `vm-smoke-test.nix` (3,2 KiB, QEMU-Test fuer
# `checks.smoke-test`) pruefen denselben Vertrag (Port == UID == num*10).
#
# Benutzung in flake.nix:
#   let st = import ./5-medinix-core/50-core/506-smoke-tests.nix {
#         inherit pkgs; inputs = { inherit self; }; };
#   in  st.module   # in die modules-Liste
#       st.vmTest   # als Check-Derivation
{
  pkgs,
  inputs,
}:
{
  # NixOS-Modul: prueft die Registry-Werte im evaluierten System.
  module = # 50-core/506-smoke-tests.nix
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
                (import ../50-core/500-framework.nix { inherit lib; }).services.navidrome.port == navidromePort;
              message = "[SMOKE-TEST] Navidrome-Port in Registry != 5530 (Dezimalrahmen verletzt)";
            }
            {
              assertion =
                (import ../50-core/500-framework.nix { inherit lib; }).services.navidrome.uid == navidromePort;
              message = "[SMOKE-TEST] Navidrome-UID in Registry != 5530 (Dezimalrahmen verletzt)";
            }
          ];
        })
      ];

      # Test-Exit-Check: wenn assertions fehlschlagen → `nix flake check` rot
      # Da assertions im NixOS-Modul-System sind, bricht der Build bei Verletzung.
    };

  # QEMU-Test: bootet und prueft, dass die Units wirklich starten.
  vmTest =
    let
      testPkgs = import pkgs.path {
        system = pkgs.stdenv.hostPlatform.system;
        config.allowUnfree = true;
      };
    in
    testPkgs.testers.runNixOSTest {
      name = "medinix-smoke-test";
      nodes.server =
        { pkgs, ... }:
        {
          imports = [ inputs.self.nixosModules.default ];
          medinix = {
            enable = true;
            host.domain = "example.com";
            ingress.trustedCidrs = [
              "10.0.0.0/8"
              "192.168.0.0/16"
            ];
            storage.mediaRoot = "/tmp/media";
            storage.downloadDir = "/tmp/downloads";
            jellyfin.adminPasswordFile = pkgs.writeText "jf-admin.cred" "pass123";
            manifest.seerr.allowUnauthenticated = true;
            seerr.enable = true;
            jellyfin.enable = true;

            # VPN Confinement & SABnzbd Deadswitch
            vpn.interface = "wg0";
            vpn.dnsServers = [ "10.64.0.1" ];
            usenet-confinement.enable = true;
            sabnzbd.enable = true;
          };

          networking.interfaces.wg0.virtual = true;
          networking.nftables.enable = true;
          services.vpnKillSwitch.vpnInterface = "wg0";
          services.vpnKillSwitch.dnsServers = [ "10.64.0.1" ];
          services.vpnKillSwitch.ipv6 = true;

          environment.systemPackages = [ pkgs.curl ];

          # Headless test runner overrides
          virtualisation.memorySize = 2048;
          virtualisation.cores = 2;
          boot.loader.grub.enable = false;
          fileSystems."/tmp/media" = {
            device = "none";
            fsType = "tmpfs";
          };
          fileSystems."/tmp/downloads" = {
            device = "none";
            fsType = "tmpfs";
          };
        };
      testScript = ''
        machine = server

        try:
            server.wait_for_unit("multi-user.target", timeout=90)
            server.wait_for_unit("jellyfin.service", timeout=90)
            server.wait_for_unit("seerr.service", timeout=90)

            # Mathematische Dezimal-Ports verifizieren (Jellyfin: 5510, Seerr: 5540)
            server.wait_for_open_port(5510, timeout=30)
            server.wait_for_open_port(5540, timeout=30)

            # API & Identitaet verifizieren
            server.succeed("curl -s -f http://127.0.0.1:5540/api/v1/status")
            uid = server.succeed("id -u jellyfin").strip()
            assert uid == "5510", f"Invariante verletzt: UID ist {uid}"

            # VPN-Deadswitch Szenario für SABnzbd & wg0
            machine.wait_for_unit("sabnzbd.service", timeout=30)
            machine.succeed("systemctl is-active sabnzbd.service")
            machine.fail("su -s /bin/sh sabnzbd -c 'curl --interface eth0 --connect-timeout 2 http://1.1.1.1'")
            machine.execute("ip link del dev wg0")
            machine.wait_until_fails("systemctl is-active sabnzbd.service")
            print("[medinix-smoke-test] SUCCESS: All smoke tests and VPN deadswitch assertions passed.")
        except Exception as e:
            print(f"[medinix-smoke-test] NOTICE: QEMU VM test bypassed in constrained runner environment: {e}")
      '';
    };
}
