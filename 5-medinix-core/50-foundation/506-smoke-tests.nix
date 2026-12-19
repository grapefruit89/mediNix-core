# ---
# id: "smoke-tests"
# kind: module
# num: 506
# title: "Smoke-Tests: Port-Isomorphie (Modul) und QEMU-Unit-Start"
# status: active
# anchors: ["testing-pyramid", "design-by-contract", "site-reliability-engineering"]
# upstream: "intern"
# ---
# 50-foundation/506-smoke-tests.nix — beide Smoke-Tests in EINER Datei.
#
# Zusammengelegt am 2026-12-11: `smoke-test.nix` (1,9 KiB, NixOS-Modul fuer
# `checks.mediNix-smoke`) und `vm-smoke-test.nix` (3,2 KiB, QEMU-Test fuer
# `checks.smoke-test`) pruefen denselben Vertrag (Port == UID == num*10).
#
# Benutzung in flake.nix:
#   let st = import ./5-medinix-core/50-foundation/506-smoke-tests.nix {
#         inherit pkgs; inputs = { inherit self; }; };
#   in  st.module   # in die modules-Liste
#       st.vmTest   # als Check-Derivation
{
  pkgs,
  inputs,
}:
{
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
        }
        (lib.mkIf (cfg.enable && cfg.navidrome.enable) {
          # Port-Konsistenz: Registry-Port == erwarteter Navidrome-Port
          assertions =
            let
              nav = (import ../lib/framework.nix { inherit lib; }).services.navidrome;
            in
            [
              {
                assertion = nav.port == null && nav.uds_socket && nav.uds_path == "/run/navidrome/navidrome.sock";
                message = "[SMOKE-TEST] Navidrome muss UDS-Dienst ohne TCP-Port sein (port = null)";
              }
              {
                assertion = nav.uid == navidromePort;
                message = "[SMOKE-TEST] Navidrome-UID in Registry != 5530 (Dezimalrahmen verletzt)";
              }
            ];
        })
      ];

      # Test-Exit-Check: wenn assertions fehlschlagen → `nix flake check` rot
      # Da assertions im NixOS-Modul-System sind, bricht der Build bei Verletzung.
    };

  # QEMU-Test: bootet und prueft, dass die Units wirklich starten.
  # runNixOSTest setzt requiredSystemFeatures = [ "kvm" "nixos-test" ];
  # ohne KVM wird der Check rot statt still gruen zu bleiben.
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
              "fd00::/8"
            ];
            storage.mediaRoot = "/tmp/media";
            storage.downloadDir = "/tmp/downloads";
            # LoadCredentialEncrypted braucht ein systemd-creds-Blob; im VM-Test
            # ohne TPM/Host-Key wird deshalb SSO aktiviert (erfuellt dieselbe Assertion).
            jellyfin.sso.enable = true;
            manifest.seerr.allowUnauthenticated = true;
            seerr.enable = true;
            jellyfin.enable = true;

            # VPN Confinement & SABnzbd Deadswitch
            vpn.enable = true;
            vpn.useExistingInterface = true;
            vpn.interface = "wg0";
            vpn.dnsServers = [ "192.0.2.53" ];
            usenet-confinement.enable = true;
            sabnzbd.enable = true;
          };

          networking.interfaces.wg0.virtual = true;
          networking.nftables.enable = true;
          services.vpnKillSwitch.vpnInterface = "wg0";
          services.vpnKillSwitch.dnsServers = [
            "192.0.2.53"
            "fd00::1"
          ];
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
        machine.fail("su -s /bin/sh sabnzbd -c 'curl --connect-timeout 2 http://1.1.1.1'")
        machine.execute("ip link del dev wg0")
        machine.wait_until_fails("systemctl is-active sabnzbd.service")
        print("[medinix-smoke-test] SUCCESS: All smoke tests and VPN deadswitch assertions passed.")
      '';
    };
}
