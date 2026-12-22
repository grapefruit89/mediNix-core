# ---
# id: "usb-forensics"
# kind: module
# num: 579
# title: "USB-Forensik (opt-in Plugin) — Kernel-/udev-Events und Power-Snapshots"
# status: active
# anchors: ["site-reliability-engineering", "andon"]
# upstream: "intern"
# provides: ["usb-forensics"]
# ---
# Host-agnostisches Diagnose-Plugin: standardmaessig aus. Eingeschaltet
# protokolliert es Kernel-/udev-Ereignisse mit fsync und schreibt alle 5 s
# Snapshots von USB-Topologie, Power-Management und Thermal nach
# /var/lib/medinix-usb-forensics. Es misst keine Spannung und verhindert
# keinen Hardwaredefekt.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix.maintenance.usbForensics;

  script = pkgs.writeText "medinix-usb-forensics.py" ''
    import os
    import subprocess
    import threading
    import time
    from pathlib import Path

    STATE = Path(os.environ.get("STATE_DIRECTORY") or "/var/lib/medinix-usb-forensics")
    STATE.mkdir(parents=True, exist_ok=True)
    KERNEL_LOG = STATE / "kernel.log"
    UDEV_LOG = STATE / "udev.log"
    SNAPSHOT_LOG = STATE / "snapshot.log"

    def read_value(path):
        try:
            return path.read_text(encoding="utf-8", errors="replace").strip().replace("\n", "|")
        except Exception:
            return "?"

    def write_line(fh, line):
        try:
            fh.write(line if line.endswith("\n") else line + "\n")
            fh.flush()
            os.fsync(fh.fileno())
        except Exception:
            pass

    def pump(cmd, dest):
        while True:
            try:
                with open(dest, "a", buffering=1, encoding="utf-8", errors="replace") as fh:
                    write_line(fh, "=== START %s %s ===" % (time.strftime("%Y-%m-%dT%H:%M:%S%z"), " ".join(cmd)))
                    proc = subprocess.Popen(
                        cmd,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        text=True,
                        bufsize=1,
                    )
                    for line in proc.stdout:
                        write_line(fh, "%s %s" % (time.strftime("%Y-%m-%dT%H:%M:%S%z"), line))
                    proc.wait()
            except Exception as exc:
                try:
                    with open(dest, "a", encoding="utf-8", errors="replace") as fh:
                        write_line(fh, "pump error: %s" % exc)
                except Exception:
                    pass
            time.sleep(1)

    def snapshot():
        lines = []
        now_ns = time.time_ns()
        epoch = int(now_ns / 1000000000)
        lines.append("=== SNAPSHOT ns=%s iso=%s ===" % (now_ns, time.strftime("%Y-%m-%dT%H:%M:%S%z")))
        lines.append("boot_id=%s" % read_value(Path("/proc/sys/kernel/random/boot_id")))
        lines.append("uptime=%s" % read_value(Path("/proc/uptime")))
        lines.append("loadavg=%s" % read_value(Path("/proc/loadavg")))
        lines.append("cmdline=%s" % read_value(Path("/proc/cmdline")))
        lines.append("governor=%s" % read_value(Path("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor")))
        for tz in sorted(Path("/sys/class/thermal").glob("thermal_zone*")):
            lines.append("thermal %s type=%s temp=%s" % (tz.name, read_value(tz / "type"), read_value(tz / "temp")))
        for hw in sorted(Path("/sys/class/hwmon").glob("hwmon*")):
            name = read_value(hw / "name")
            for temp in sorted(hw.glob("temp*_input")):
                lines.append("hwmon %s %s %s=%s" % (hw.name, name, temp.name, read_value(temp)))
        for ps in sorted(Path("/sys/class/power_supply").glob("*")):
            lines.append("powersupply %s online=%s status=%s voltage_now=%s current_now=%s" % (
                ps.name,
                read_value(ps / "online"),
                read_value(ps / "status"),
                read_value(ps / "voltage_now"),
                read_value(ps / "current_now"),
            ))
        for dev in sorted(Path("/sys/bus/usb/devices").glob("*")):
            if not (dev / "idVendor").exists():
                continue
            fields = [
                "idVendor",
                "idProduct",
                "product",
                "manufacturer",
                "serial",
                "speed",
                "bConfigurationValue",
                "bMaxPower",
                "authorized",
                "power/control",
                "power/wakeup",
                "power/runtime_status",
                "power/runtime_enabled",
                "power/autosuspend_delay_ms",
                "power/connected_duration",
                "power/active_duration",
                "urbnum",
            ]
            vals = " ".join("%s=%s" % (f, read_value(dev / f)) for f in fields)
            lines.append("USB %s %s" % (dev.name, vals))
        for cmd in (["lsusb", "-t"],):
            try:
                out = subprocess.run(cmd, capture_output=True, text=True, timeout=5, check=False)
                lines.append("--- " + " ".join(cmd))
                lines.append((out.stdout or "").rstrip())
            except Exception as exc:
                lines.append("cmd error %s: %s" % (" ".join(cmd), exc))
        if epoch % 60 < 5:
            try:
                out = subprocess.run(["usb-devices"], capture_output=True, text=True, timeout=5, check=False)
                lines.append("--- usb-devices")
                lines.append((out.stdout or "").rstrip())
            except Exception as exc:
                lines.append("usb-devices error: %s" % exc)
        try:
            with open(SNAPSHOT_LOG, "a", encoding="utf-8", errors="replace") as fh:
                write_line(fh, "\n".join(lines))
        except Exception:
            pass

    threading.Thread(
        target=pump,
        args=(["dmesg", "--follow", "--time-format", "iso"], KERNEL_LOG),
        daemon=True,
    ).start()
    threading.Thread(
        target=pump,
        args=(
            [
                "udevadm",
                "monitor",
                "--kernel",
                "--udev",
                "--property",
                "--subsystem-match=usb",
                "--subsystem-match=net",
            ],
            UDEV_LOG,
        ),
        daemon=True,
    ).start()
    while True:
        snapshot()
        time.sleep(5)
  '';
in
{
  options.medinix.maintenance.usbForensics.enable = lib.mkEnableOption ''
    Opt-in USB-Forensik-Plugin: schreibt Kernel-/udev-Ereignisse (fsync) und
    5-s-Snapshots von USB-Topologie, Power-Management, Thermal und Journald-
    Aufbewahrung (4G/30 Tage) nach /var/lib/medinix-usb-forensics.
  '';

  config = lib.mkIf cfg.enable {
    services.journald.settings.Journal = {
      Storage = "persistent";
      SystemMaxUse = "4G";
      SystemMaxFileSize = "200M";
      MaxRetentionSec = "30day";
    };

    systemd.services.medinix-usb-forensics = {
      description = "mediNix USB/power forensic logger";
      wantedBy = [ "multi-user.target" ];
      after = [
        "systemd-udevd.service"
        "local-fs.target"
      ];
      path = with pkgs; [
        coreutils
        util-linux
        systemd
        usbutils
      ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.python3}/bin/python3 ${script}";
        StateDirectory = "medinix-usb-forensics";
        Restart = "always";
        RestartSec = 1;
        Nice = 10;
      };
    };
  };
}
