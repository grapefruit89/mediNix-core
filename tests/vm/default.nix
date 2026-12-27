# ---
# id: "vm-default"
# title: "VM-Testbaum (#166)"
# domain: 50
# folder: "tests/vm"
# status: active
# kind: test
# complexity: 2
# last_reviewed: 2026-12-27
# links:
#   adr: ADR-0000
# ---
# tests/vm/default.nix — VM-Testbaum (#166).
{ pkgs, inputs }:
{
  vmStability = import ./vm-stability.nix;
  fast = import ./fast.nix { inherit pkgs inputs; };
  long = import ./long.nix { inherit pkgs inputs; };
}
