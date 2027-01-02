# ---
# id: "vm-long"
# title: "VM long (#166)"
# domain: 50
# folder: "tests/vm"
# status: active
# kind: test
# complexity: 2
# last_reviewed: 2026-12-27
# links:
#   adr: ADR-0000
# ---
# tests/vm/long.nix — Full-Stack-VM-Test (#166), nur Full/Nightly.
{ pkgs, inputs }:
let
  vmStability = import ./vm-stability.nix;
in
vmStability.wrap (
  let
    core = import ../../5-medinix-core/lib/framework.nix { inherit (pkgs) lib; };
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
          # tls internal ist LAN-only und legitimiert kein WAN (#257):
          # Jellyfin/Seerr laufen im VM-Test effektiv internal (Manifest
          # bleibt WAN-faehig), Caddy startet mit der internen CA wie bisher.
          ingress.tls.mode = "internal";
          ingress.vhosts.jellyfin.accessGroup = "internal";
          ingress.vhosts.seerr.accessGroup = "internal";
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
          pkgs.tcpdump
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

      server.wait_for_unit("multi-user.target", timeout=300)
      server.wait_for_unit("jellyfin.service", timeout=300)
      server.wait_for_unit("seerr.service", timeout=300)

      # Mathematische Dezimal-Ports verifizieren (Jellyfin: 5510, Seerr: 5540).
      # Beide Dienste binden an ihre abgeleitete Loopback-Adresse aus der Registry,
      # nicht an 127.0.0.1.
      server.wait_until_succeeds("curl -s -f http://${(core.deriveIdentity "jellyfin" 551).ip}:${toString (core.deriveIdentity "jellyfin" 551).derivedPort}/System/Info/Public", timeout=180)
      server.wait_until_succeeds("curl -s -f http://${(core.deriveIdentity "seerr" 554).ip}:${toString (core.deriveIdentity "seerr" 554).derivedPort}/api/v1/status", timeout=180)
      uid = server.succeed("id -u jellyfin").strip()
      assert uid == "5510", f"Invariante verletzt: UID ist {uid}"

      # VPN-Deadswitch Szenario für SABnzbd & wg0.
      # Der QEMU-Testdatenträger vda meldet rotational=1; Scratch liegt daher
      # wie in Produktion auf tmpfs (nicht auf dem Host-Datenträger).
      machine.succeed("mount -t tmpfs -o mode=0777 tmpfs /var/lib/medinix-test/downloads")
      machine.wait_for_unit("sabnzbd.service", timeout=180)
      machine.succeed("systemctl is-active sabnzbd.service")
      machine.fail("su -s /bin/sh sabnzbd -c 'curl --connect-timeout 2 http://1.1.1.1'")

      # #118: Probes als SABnzbd-UID (Negativkontrolle, kein Soft-Pass).
      # Erreichbarer LAN-Listener: Root darf ihn erreichen, SABnzbd nicht.
      machine.wait_for_unit("vm-lan-probe.service", timeout=180)
      lan_ip = machine.succeed(
          "ip -4 -o addr show scope global | sed -n 's/.*inet \\([0-9.]*\\)\\/.*/\\1/p' | head -n1"
      ).strip()
      machine.succeed(f"curl -sSf --connect-timeout 3 http://{lan_ip}:18080/ >/dev/null")
      machine.fail(f"su -s /bin/sh sabnzbd -c 'curl -sSf --connect-timeout 3 http://{lan_ip}:18080/'")
      # IPv6-Egress darf ebenfalls nicht lecken.
      machine.fail("su -s /bin/sh sabnzbd -c 'curl -sSf --connect-timeout 2 http://[2001:db8::1]/'")
      # DNS ueber einen nicht erlaubten Pfad darf nicht funktionieren.
      machine.fail("su -s /bin/sh sabnzbd -c 'getent hosts example.com'")

      # #212/#29: Null-Leak-Beweis auf dem WAN-Interface (eth0).
      # UDP-Probe als SABnzbd-UID an ein TEST-NET-Ziel darf auf eth0
      # nicht erscheinen; dieselbe Probe als Root MUSS erscheinen
      # (Negativkontrolle, sonst beweist die leere Aufnahme nichts).
      wan_iface = machine.succeed(
          "ip -4 -o route show default | sed -n 's/.*dev \\(\\S*\\).*/\\1/p' | head -n1"
      ).strip()
      assert wan_iface, "kein Default-Route-Interface fuer den Leak-Test gefunden"
      machine.succeed(
          f"tcpdump -i {wan_iface} -nn -w /tmp/wan-leak.pcap 'udp dst port 53999' "
          ">/tmp/tcpdump-leak.log 2>&1 & echo $! > /tmp/tcpdump-leak.pid; sleep 1"
      )
      machine.execute(
          "su -s /bin/bash sabnzbd -c 'echo leak > /dev/udp/198.51.100.7/53999' || true"
      )
      machine.succeed("sleep 1; kill $(cat /tmp/tcpdump-leak.pid) || true; sleep 1")
      leaked = machine.succeed("tcpdump -nn -r /tmp/wan-leak.pcap 2>/dev/null | wc -l").strip()
      assert leaked == "0", f"VPN-Leak: {leaked} SABnzbd-Paket(e) auf {wan_iface} gesehen"
      machine.succeed(
          f"tcpdump -i {wan_iface} -nn -w /tmp/wan-control.pcap 'udp dst port 53999' "
          ">/tmp/tcpdump-control.log 2>&1 & echo $! > /tmp/tcpdump-control.pid; sleep 1"
      )
      machine.succeed("bash -c 'echo control > /dev/udp/198.51.100.7/53999'")
      machine.succeed("sleep 1; kill $(cat /tmp/tcpdump-control.pid) || true; sleep 1")
      control = machine.succeed("tcpdump -nn -r /tmp/wan-control.pcap 2>/dev/null | wc -l").strip()
      assert int(control) >= 1, "Negativkontrolle leer: tcpdump-Aufnahme beweist nichts"

      machine.execute("ip link del dev wg0")
      machine.wait_until_fails("systemctl is-active sabnzbd.service")
      print("[medinix-smoke-test] SUCCESS: All smoke tests and VPN deadswitch assertions passed.")
    '';
  }
)
