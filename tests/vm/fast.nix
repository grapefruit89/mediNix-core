# ---
# id: "vm-fast"
# title: "VM fast (#166)"
# domain: 50
# folder: "tests/vm"
# status: active
# kind: test
# complexity: 2
# last_reviewed: 2026-12-27
# links:
#   adr: ADR-0000
# ---
# tests/vm/fast.nix — minimaler Boot (#166), PR-Standard, Ziel <=60s KVM.
{ pkgs, inputs }:
let
  vmStability = import ./vm-stability.nix;
  testPkgs = import pkgs.path {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in
testPkgs.testers.runNixOSTest {
  name = "medinix-vm-fast";
  nodes.server =
    { ... }:
    {
      imports = [
        inputs.self.nixosModules.minimal
        vmStability.nodeModule
      ];
      # Minimaler Headless-Boot: kein SSH-Zugang noetig, kein WLAN-Recovery-Stick.
      medinix.security.sshGuard.allowDisable = true;
      medinix.network.wlanRecovery.enable = false;
      virtualisation.memorySize = 1024;
      virtualisation.cores = 2;
      boot.loader.grub.enable = false;
    };
  testScript = ''
    server.wait_for_unit("multi-user.target", timeout=60)
    server.succeed("test -z \"$(systemctl --failed --no-legend)\"")
  '';
}
