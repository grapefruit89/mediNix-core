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
#
# TODO(#27 / S-58, ungetestet): eigener Jellyfin-VM-Smoke-Test (Start, HTTP-Health,
# Manifest-Eintrag, gerenderte Caddy-Route, Loeschtest, Provisioning-Idempotenz)
# auf einem parametrisierbaren Harness. Kein Bestandteil dieses Grundsteins;
# Messung/Verifikation bewusst spaeter.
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
          # WAN-Klasse (navidrome = public) braucht TLS + Host-Domain.
          medinix.domain = "example.com";
          medinix.ingress.tls.mode = "internal";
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

  # QEMU-Test: bootet und prueft, dass die Units wirklich starten.
  # runNixOSTest setzt requiredSystemFeatures = [ "kvm" "nixos-test" ];
  # ohne KVM wird der Check rot statt still gruen zu bleiben.
  vmTest =
    let
      core = import ../lib/framework.nix { inherit (pkgs) lib; };
      testPkgs = import pkgs.path {
        system = pkgs.stdenv.hostPlatform.system;
        config.allowUnfree = true;
      };
    in
    testPkgs.testers.runNixOSTest {
      name = "medinix-smoke-test";
      nodes.server =
        {
          pkgs,
          lib,
          ...
        }:
        {
          imports = [ inputs.self.nixosModules.default ];
          medinix = {
            enable = true;
            host.domain = "example.com";
            ingress.trustedCidrs = [
              "fd00::/8"
            ];
            ingress.tls.mode = "internal";
            storage.mediaRoot = "/var/lib/medinix-test/media";
            storage.downloadDir = "/var/lib/medinix-test/downloads";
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
          # Die externe Schnittstelle (useExistingInterface) muss die Unit tragen,
          # an die VPN-Policy-Routing und SABnzbd per Requires/BindsTo gebunden sind.
          systemd.services."wireguard-wg0" = {
            description = "Test-Stub fuer die extern verwaltete WireGuard-Schnittstelle wg0";
            wantedBy = [ "multi-user.target" ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = "${pkgs.coreutils}/bin/true";
            };
          };
          networking.nftables.enable = true;
          # Im VM-Test ohne systemd-creds-Blob startet SABnzbd ohne verschluesselte
          # Credentials; der Deadswitch-Vertrag wird davon nicht beruehrt.
          systemd.services.sabnzbd.serviceConfig.LoadCredentialEncrypted = lib.mkForce [ ];
          # Der QEMU-Test teilt /nix/store via virtiofs; das Netzwerkprofil erlaubt
          # per RestrictFileSystems nur die Produktions-Dateisystemgruppen. Die
          # BPF-Allowlist kennt den Test-Store-Typ nicht -> Test-Override auf [].
          systemd.services.caddy-media.serviceConfig.RestrictFileSystems = lib.mkForce [ ];
          systemd.services.blocky.serviceConfig.RestrictFileSystems = lib.mkForce [ ];
          services.vpnKillSwitch.vpnInterface = "wg0";
          services.vpnKillSwitch.dnsServers = [
            "192.0.2.53"
            "fd00::1"
          ];
          services.vpnKillSwitch.ipv6 = true;

          environment.systemPackages = [
            pkgs.curl
            pkgs.python3
          ];

          # #118: positiver LAN-Listener fuer die Egress-Negativkontrolle.
          systemd.services.vm-lan-probe = {
            wantedBy = [ "multi-user.target" ];
            serviceConfig = {
              ExecStart = "${pkgs.python3}/bin/python3 -m http.server 18080 --bind 0.0.0.0";
            };
          };

          # Headless test runner overrides
          virtualisation.memorySize = 2048;
          virtualisation.cores = 2;
          # Jellyfin 12.4 verlangt 2 GiB freien Platz unter /var/lib/jellyfin/data.
          virtualisation.diskSize = 8192;
          boot.loader.grub.enable = false;
          systemd.tmpfiles.rules = [
            "d /var/lib/medinix-test/media 0777 root root -"
            "d /var/lib/medinix-test/downloads 0777 root root -"
          ];

        };
      testScript = ''
        machine = server

        server.wait_for_unit("multi-user.target", timeout=90)
        server.wait_for_unit("jellyfin.service", timeout=90)
        server.wait_for_unit("seerr.service", timeout=90)

        # Mathematische Dezimal-Ports verifizieren (Jellyfin: 5510, Seerr: 5540).
        # Beide Dienste binden an ihre abgeleitete Loopback-Adresse aus der Registry,
        # nicht an 127.0.0.1.
        server.wait_until_succeeds("curl -s -f http://${(core.deriveIdentity "jellyfin" 551).ip}:${toString (core.deriveIdentity "jellyfin" 551).derivedPort}/System/Info/Public", timeout=60)
        server.wait_until_succeeds("curl -s -f http://${(core.deriveIdentity "seerr" 554).ip}:${toString (core.deriveIdentity "seerr" 554).derivedPort}/api/v1/status", timeout=60)
        uid = server.succeed("id -u jellyfin").strip()
        assert uid == "5510", f"Invariante verletzt: UID ist {uid}"

        # VPN-Deadswitch Szenario für SABnzbd & wg0.
        # Der QEMU-Testdatenträger vda meldet rotational=1; Scratch liegt daher
        # wie in Produktion auf tmpfs (nicht auf dem Host-Datenträger).
        machine.succeed("mount -t tmpfs -o mode=0777 tmpfs /var/lib/medinix-test/downloads")
        machine.wait_for_unit("sabnzbd.service", timeout=30)
        machine.succeed("systemctl is-active sabnzbd.service")
        machine.fail("su -s /bin/sh sabnzbd -c 'curl --connect-timeout 2 http://1.1.1.1'")

        # #118: Probes als SABnzbd-UID (Negativkontrolle, kein Soft-Pass).
        # Erreichbarer LAN-Listener: Root darf ihn erreichen, SABnzbd nicht.
        machine.wait_for_unit("vm-lan-probe.service", timeout=30)
        lan_ip = machine.succeed(
            "ip -4 -o addr show scope global | sed -n 's/.*inet \\([0-9.]*\\)\\/.*/\\1/p' | head -n1"
        ).strip()
        machine.succeed(f"curl -sSf --connect-timeout 3 http://{lan_ip}:18080/ >/dev/null")
        machine.fail(f"su -s /bin/sh sabnzbd -c 'curl -sSf --connect-timeout 3 http://{lan_ip}:18080/'")
        # IPv6-Egress darf ebenfalls nicht lecken.
        machine.fail("su -s /bin/sh sabnzbd -c 'curl -sSf --connect-timeout 2 http://[2001:db8::1]/'")
        # DNS ueber einen nicht erlaubten Pfad darf nicht funktionieren.
        machine.fail("su -s /bin/sh sabnzbd -c 'getent hosts example.com'")

        machine.execute("ip link del dev wg0")
        machine.wait_until_fails("systemctl is-active sabnzbd.service")
        print("[medinix-smoke-test] SUCCESS: All smoke tests and VPN deadswitch assertions passed.")
      '';
    };
}
