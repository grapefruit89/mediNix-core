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
# vmStability-Helper (#166/#186): iTCO_wdt-Blacklist, Serial-Log-Filter
# (bekannte harmlose Kernel-Zeilen) und Timeouts 180-300 s als Vertrag;
# wrap markiert lange Tests via passthru.meta.long.
{
  # Serial-Log-Filter (#186): nur diese bekannten, harmlosen Zeilen duerfen
  # im seriellen Log ignoriert werden; alles andere bleibt sichtbar/rot.
  serialLogFilter = [
    "iTCO_wdt"
    "watchdog: BUG: soft lockup"
  ];
  timeouts = {
    boot = 300;
    service = 240;
    probe = 180;
  };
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
