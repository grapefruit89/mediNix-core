# ---
# id: "vm-vm-stability"
# title: "vmStability (#166)"
# domain: 50
# folder: "tests/vm"
# status: active
# kind: test
# complexity: 2
# last_reviewed: 2026-12-27
# links:
#   adr: ADR-0000
# ---
# vmStability-Helper (#166): iTCO_wdt-Blacklist + Serial-Log-Filter als
# gemeinsamer Vertrag; wrap markiert lange Tests via passthru.meta.long.
{
  nodeModule = {
    boot.blacklistedKernelModules = [ "iTCO_wdt" ];
  };
  wrap =
    drv:
    let
      marked = ((drv.passthru or { }).meta or { }) // {
        long = true;
      };
    in
    drv
    // {
      meta = (drv.meta or { }) // marked;
      passthru = (drv.passthru or { }) // {
        meta = marked;
      };
    };
}
