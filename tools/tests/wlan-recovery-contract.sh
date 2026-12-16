#!/usr/bin/env bash
# tools/tests/wlan-recovery-contract.sh — kleiner, reproduzierbarer Vertragstest
# fuer die generischen WLAN-Recovery-Skripte (networkd-dispatcher + Sweep-Skript).
#
# Ausfuehren im mediNix-core-Repo:
#   bash tools/tests/wlan-recovery-contract.sh
#
# Der Test baut die tatsaechlich generierten Skripte aus dem aktuellen
# Modulstand in einer isolierten Fixture und prueft sie mit gefaketem Sysfs,
# gefaketem Zustandsverzeichnis und Stub-Werkzeugen (kein root, kein Netz).
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/fixture.nix" <<'NIX'
let
  flake = builtins.getFlake ("path:" + "@REPO@");
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  system = flake.inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      flake.nixosModules.default
      {
        medinix.role = "none";
        medinix.network.wlanRecovery.enable = true;
        system.stateVersion = "24.11";
        networking.hostName = "contract";
        nixpkgs.config.allowUnfree = true;
        boot.loader.grub.enable = false;
        fileSystems."/" = {
          device = "none";
          fsType = "tmpfs";
        };
      }
    ];
  };
  cfg = system.config;
  execStart = toString cfg.systemd.services.medinix-wlan-recovery.serviceConfig.ExecStart;
  recovery = builtins.head (pkgs.lib.splitString " " execStart);
in
pkgs.runCommand "wlan-recovery-contract-fixture" { } ''
  mkdir -p $out
  cp ${recovery} $out/wlan-recovery
  cp ${pkgs.writeText "wlan-reset.sh" cfg.services.networkd-dispatcher.rules."wlan-reset".script} $out/wlan-reset
  cp ${pkgs.writeText "wlan-healthy.sh" cfg.services.networkd-dispatcher.rules."wlan-healthy".script} $out/wlan-healthy
  chmod +x $out/wlan-recovery $out/wlan-reset $out/wlan-healthy
  cat > $out/udev-rules <<'EOF'
  ${cfg.services.udev.extraRules}
  EOF
  cat > $out/resume-commands <<'EOF'
  ${cfg.powerManagement.resumeCommands}
  EOF
''
NIX

sed -i "s|@REPO@|$REPO_ROOT|g" "$TMP/fixture.nix"
FIX="$(nix build --no-link --print-out-paths --impure --expr "import $TMP/fixture.nix")"

pass=0
fail=0
ok() {
  pass=$((pass + 1))
  printf 'PASS  %s\n' "$1"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL  %s\n' "$1" >&2
}
for f in wlan-recovery wlan-reset wlan-healthy; do
  if sh -n "$FIX/$f"; then ok "syntax $f"; else bad "syntax $f"; fi
done

if grep -Eq 'wlan0|rtl8xxxu|0bda:8179|a8:42:a1|s740' "$FIX/wlan-recovery"; then
  bad "recovery script enthaelt host-/hardware-spezifische Kennung"
else
  ok "recovery script ist generisch"
fi
if grep -q 'KERNEL=="wl\*"' "$FIX/udev-rules"; then
  bad "udev-Regel nutzt Interface-Namenspraefix"
else
  ok "udev-Regel nutzt DEVTYPE statt Namenspraefix"
fi
if grep -q 'ENV{DEVTYPE}=="wlan"' "$FIX/udev-rules"; then
  ok "udev-Regel erkennt Wireless generisch"
else
  bad "udev-Regel ohne DEVTYPE-Match"
fi
if grep -q '/sys/class/net/wl\*' "$FIX/resume-commands"; then
  bad "Resume-Schleife nutzt Interface-Namenspraefix"
else
  ok "Resume-Schleife nutzt Sysfs-Erkennung"
fi

SYS="$TMP/sys"
RUN="$TMP/run"
STUBS="$TMP/stubs"
LOG="$TMP/stub.log"
NOW="$TMP/now"
mkdir -p "$SYS/class/net/wlan0/wireless" "$SYS/class/net/eno1" "$RUN" "$STUBS"
echo 1000 > "$NOW"

cat > "$STUBS/wpa_cli" <<'SH'
#!/bin/sh
echo "wpa_cli $*" >> "$STUB_LOG"
last=""
for a in "$@"; do last=$a; done
if [ "$last" = "status" ]; then
  if [ -n "${FAKE_WPA_FILE:-}" ] && [ -f "$FAKE_WPA_FILE" ]; then cat "$FAKE_WPA_FILE"; else echo "wpa_state=${FAKE_WPA_STATE:-DISCONNECTED}"; fi
fi
exit 0
SH
cat > "$STUBS/ip" <<'SH'
#!/bin/sh
echo "ip $*" >> "$STUB_LOG"
exit 0
SH
cat > "$STUBS/iw" <<'SH'
#!/bin/sh
echo "iw $*" >> "$STUB_LOG"
exit 0
SH
cat > "$STUBS/systemctl" <<'SH'
#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
exit 0
SH
cat > "$STUBS/udevadm" <<'SH'
#!/bin/sh
echo "udevadm $*" >> "$STUB_LOG"
if [ -n "${FAKE_UDEV_HOOK:-}" ] && [ -x "$FAKE_UDEV_HOOK" ]; then "$FAKE_UDEV_HOOK" "$@"; fi
exit 0
SH
cat > "$STUBS/date" <<'SH'
#!/bin/sh
if [ -n "${FAKE_DATE_FILE:-}" ] && [ -f "$FAKE_DATE_FILE" ]; then cat "$FAKE_DATE_FILE"; else echo "${FAKE_NOW:-1700000000}"; fi
SH
chmod +x "$STUBS"/*

export MEDINIX_EXTRA_PATH="$STUBS"
export MEDINIX_SYSFS_ROOT="$SYS"
export MEDINIX_RUN_DIR="$RUN"
export MEDINIX_WPA_CTL_DIR="$TMP/wpactl"
export STUB_LOG="$LOG"
export FAKE_DATE_FILE="$NOW"
export FAKE_WPA_STATE="DISCONNECTED"

reset_case() {
  rm -rf "$RUN/wlan-recovery"
  : > "$LOG"
  mkdir -p "$TMP/wpactl"
  rm -f "$TMP/wpactl"/*
}

# 1) Dispatcher-Vertrag: Env-only / Argument-only / leer / fremdes Interface
reset_case
echo 1000 > "$NOW"
if env -u IFACE "$FIX/wlan-reset"; then ok "reset ohne IFACE/Argument beendet sauber"; else bad "reset ohne IFACE/Argument"; fi
if [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && [ ! -s "$LOG" ]; then ok "reset ohne IFACE ohne Seiteneffekt"; else bad "reset ohne IFACE mit Seiteneffekt"; fi

reset_case
if IFACE=eno1 "$FIX/wlan-reset"; then ok "reset mit unerwartetem Interface beendet sauber"; else bad "reset mit unerwartetem Interface"; fi
if [ ! -e "$RUN/wlan-recovery/eno1.count" ] && [ ! -s "$LOG" ]; then ok "reset mit unerwartetem Interface ohne Seiteneffekt"; else bad "reset mit unerwartetem Interface mit Seiteneffekt"; fi

reset_case
if IFACE=wlan0 "$FIX/wlan-reset"; then ok "reset erkennt IFACE aus Umgebung"; else bad "reset IFACE aus Umgebung"; fi
if [ "$(cat "$RUN/wlan-recovery/wlan0.count" 2>/dev/null || true)" = "1" ] && grep -q 'reassociate' "$LOG"; then
  ok "reset Env-only: Stufe 1 ausgefuehrt"
else
  bad "reset Env-only: Stufe 1 fehlt"
fi

reset_case
echo 2000 > "$NOW"
if env -u IFACE "$FIX/wlan-reset" wlan0; then ok "reset erkennt Argument"; else bad "reset Argument"; fi
if [ "$(cat "$RUN/wlan-recovery/wlan0.count" 2>/dev/null || true)" = "1" ] && grep -q 'reassociate' "$LOG"; then
  ok "reset Argument-only: Stufe 1 ausgefuehrt"
else
  bad "reset Argument-only: Stufe 1 fehlt"
fi

reset_case
mkdir -p "$SYS/class/net/customwifi/wireless"
echo 3000 > "$NOW"
if IFACE=customwifi "$FIX/wlan-reset"; then ok "reset mit Interface ohne wl*-Praefix"; else bad "reset mit customwifi"; fi
if [ -f "$RUN/wlan-recovery/customwifi.count" ]; then
  ok "Wireless-Erkennung nutzt Sysfs statt Namenspraefix"
else
  bad "customwifi wurde nicht als Wireless erkannt"
fi
rm -rf "$SYS/class/net/customwifi"

# 2) Healthy-Pfad: Zustand loeschen, Power-Save aus, fremdes Interface tabu
reset_case
mkdir -p "$RUN/wlan-recovery"
echo 1 > "$RUN/wlan-recovery/wlan0.count"
echo 1 > "$RUN/wlan-recovery/wlan0.last"
echo 1 > "$RUN/wlan-recovery/eno1.count"
if env -u IFACE "$FIX/wlan-healthy" wlan0; then ok "healthy mit Argument"; else bad "healthy mit Argument"; fi
if [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && [ ! -e "$RUN/wlan-recovery/wlan0.last" ] && grep -q 'iw dev wlan0 set power_save off' "$LOG"; then
  ok "healthy loescht Zustand und setzt Power-Save"
else
  bad "healthy Wirkung unvollstaendig"
fi
if [ -f "$RUN/wlan-recovery/eno1.count" ]; then ok "healthy ignoriert fremdes Interface"; else bad "healthy war auf eno1 wirksam"; fi

reset_case
mkdir -p "$RUN/wlan-recovery" "$SYS/class/net/customwifi/wireless"
echo 1 > "$RUN/wlan-recovery/customwifi.last"
if env -u IFACE "$FIX/wlan-healthy" customwifi && grep -q 'iw dev customwifi set power_save off' "$LOG"; then
  ok "healthy mit Nicht-wl*-Interface"
else
  bad "healthy mit customwifi"
fi
rm -rf "$SYS/class/net/customwifi"

# 3) Recovery-Zustandsmaschine, Cooldown, Stufe 1/2/3 ohne Geraet
reset_case
echo 10000 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/out1" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count" 2>/dev/null || true)" = "1" ] && grep -q 'attempt=1 stage=1' "$TMP/out1" && ! grep -q 'ip link set wlan0 down' "$LOG"; then
  ok "Stufe 1 zuerst, kein Link-Reset"
else
  bad "Stufe 1 falsch"
fi
reset_case_snapshot="$(cat "$RUN/wlan-recovery/wlan0.count" 2>/dev/null || echo none)"
: > "$LOG"
echo 10030 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/out2" 2>&1
if [ "$reset_case_snapshot" = "1" ] && [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "1" ] && ! grep -Eq 'reassociate|ip link' "$LOG"; then
  ok "45-s-Cooldown verhindert Versuch"
else
  bad "Cooldown nicht wirksam"
fi
echo 10045 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/out3" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "2" ] && grep -q 'attempt=2 stage=2' "$TMP/out3" && grep -q 'ip link set wlan0 down' "$LOG" && grep -q 'ip link set wlan0 up' "$LOG"; then
  ok "Stufe 2 nach Cooldown"
else
  bad "Stufe 2 falsch"
fi
: > "$LOG"
echo 10090 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/out4" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "3" ] && grep -q 'stage3 skipped: no sysfs device' "$TMP/out4"; then
  ok "Stufe 3 bricht ohne Geraet sauber ab"
else
  bad "Stufe 3 ohne Geraet fehlerhaft"
fi
echo 10179 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/out5" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "3" ]; then ok "Backoff 90 s blockt zu frueh"; else bad "Backoff 90 s nicht wirksam"; fi
echo 10180 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/out6" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "4" ] && grep -q 'attempt=4 stage=1' "$TMP/out6"; then
  ok "Nach Backoff Zyklus beginnt bei Stufe 1"
else
  bad "Backoff-Zyklus falsch"
fi

# 4) USB-Reset: korrekte Interface-ID, kein Host-/Treiber-Hardcode
reset_case
mkdir -p "$RUN/wlan-recovery"
echo 2 > "$RUN/wlan-recovery/usbfake.count"
echo 0 > "$RUN/wlan-recovery/usbfake.last"
DEV_ROOT="$SYS/devices/usb1/1-8/1-8.4"
DEV_IF="$DEV_ROOT/1-8.4:1.0"
DRV_DIR="$SYS/bus/usb/drivers/fakedrv"
mkdir -p "$DEV_IF" "$DRV_DIR" "$SYS/bus/usb/devices" "$SYS/class/net/usbfake/wireless"
ln -s "$SYS/bus/usb" "$DEV_IF/subsystem"
ln -s "$DRV_DIR" "$DEV_IF/driver"
ln -s "$DEV_IF" "$SYS/class/net/usbfake/device"
: > "$DRV_DIR/unbind"
: > "$DRV_DIR/bind"
: > "$DRV_DIR/1-8.4:1.0"
cat > "$TMP/udev-hook.sh" <<'SH'
#!/bin/sh
if [ "$1" = "settle" ]; then
  if [ ! -e "$DRV_DIR/1-8.4:1.0" ] && [ -s "$DRV_DIR/bind" ]; then
    : > "$DRV_DIR/1-8.4:1.0"
  elif [ "$(cat "$DRV_DIR/unbind" 2>/dev/null || true)" = "1-8.4:1.0" ] && [ -e "$DRV_DIR/1-8.4:1.0" ]; then
    rm -f "$DRV_DIR/1-8.4:1.0"
  fi
fi
exit 0
SH
chmod +x "$TMP/udev-hook.sh"
export DRV_DIR
export FAKE_UDEV_HOOK="$TMP/udev-hook.sh"
: > "$LOG"
echo 20000 > "$NOW"
"$FIX/wlan-recovery" usbfake > "$TMP/usb.out" 2>&1
echo 20000 > "$NOW"
if [ "$(cat "$DRV_DIR/unbind")" = "1-8.4:1.0" ] && [ "$(cat "$DRV_DIR/bind")" = "1-8.4:1.0" ]; then
  ok "USB-Reset nutzt USB-Interface-ID 1-8.4:1.0"
else
  bad "USB-Reset schreibt falsche ID: unbind=$(cat "$DRV_DIR/unbind" 2>/dev/null || true) bind=$(cat "$DRV_DIR/bind" 2>/dev/null || true)"
fi
if grep -q 'attempt-action=stage3' "$TMP/usb.out" && grep -q 'ip link set usbfake up' "$LOG"; then
  ok "USB-Reset Stufe 3 generisch ausgefuehrt"
else
  bad "USB-Reset Stufe 3 nicht ausgefuehrt"
fi

# 5) USB-Entfernung waehrend des Resets: kein Bind, kein Absturz
reset_case
mkdir -p "$RUN/wlan-recovery" "$SYS/class/net/usbfake/wireless"
rm -rf "$SYS/devices/usb1/1-8/1-8.4"
mkdir -p "$DEV_IF" "$DRV_DIR"
ln -sfn "$SYS/bus/usb" "$DEV_IF/subsystem"
ln -sfn "$DRV_DIR" "$DEV_IF/driver"
ln -sfn "$DEV_IF" "$SYS/class/net/usbfake/device"
: > "$DRV_DIR/unbind"
: > "$DRV_DIR/bind"
: > "$DRV_DIR/1-8.4:1.0"
cat > "$TMP/udev-remove-hook.sh" <<'SH'
#!/bin/sh
if [ "$1" = "settle" ]; then
  rm -rf "$DEV_ROOT"
  rm -rf "$SYS/class/net/usbfake"
fi
exit 0
SH
chmod +x "$TMP/udev-remove-hook.sh"
export DEV_ROOT
export FAKE_UDEV_HOOK="$TMP/udev-remove-hook.sh"
echo 0 > "$RUN/wlan-recovery/usbfake.last"
echo 2 > "$RUN/wlan-recovery/usbfake.count"
: > "$LOG"
echo 30000 > "$NOW"
"$FIX/wlan-recovery" usbfake > "$TMP/remove.out" 2>&1
if [ ! -s "$DRV_DIR/bind" ] && grep -q 'device removed during reset; skip bind' "$TMP/remove.out" && ! grep -q 'ip link set usbfake up' "$LOG"; then
  ok "USB-Entfernung waehrend Reset bricht Bind sauber ab"
else
  bad "USB-Entfernung waehrend Reset nicht sauber"
fi

# 6) Nicht aufloesbare Bindung / fehlender Adapter
reset_case
mkdir -p "$RUN/wlan-recovery" "$SYS/class/net/usbfake/wireless"
mkdir -p "$SYS/devices/usb1/1-8/1-8.4/1-8.4:1.0"
ln -sfn "$SYS/bus/usb" "$SYS/devices/usb1/1-8/1-8.4/1-8.4:1.0/subsystem"
ln -sfn "$SYS/devices/usb1/1-8/1-8.4/1-8.4:1.0" "$SYS/class/net/usbfake/device"
echo 0 > "$RUN/wlan-recovery/usbfake.last"
echo 2 > "$RUN/wlan-recovery/usbfake.count"
export FAKE_UDEV_HOOK=""
echo 40000 > "$NOW"
"$FIX/wlan-recovery" usbfake > "$TMP/nodrv.out" 2>&1
if grep -q 'stage3 skipped: no driver binding' "$TMP/nodrv.out" && [ ! -e "$SYS/class/net/usbfake/device/driver" ]; then
  ok "Nicht aufloesbare USB-Bindung bricht sauber ab"
else
  bad "Nicht aufloesbare USB-Bindung"
fi

rm -rf "$SYS/class/net/usbfake" "$SYS/class/net/wlan0"
reset_case
: > "$LOG"
if "$FIX/wlan-recovery" --sweep && [ ! -s "$LOG" ]; then
  ok "Sweep ohne WLAN-Adapter ist still und sauber"
else
  bad "Sweep ohne WLAN-Adapter fehlerhaft"
fi

# 7) Gesunder Zustand loescht Recovery-Zustand
reset_case
mkdir -p "$SYS/class/net/wlan0/wireless"
mkdir -p "$RUN/wlan-recovery"
echo 123 > "$RUN/wlan-recovery/wlan0.count"
echo 456 > "$RUN/wlan-recovery/wlan0.last"
FAKE_WPA_STATE=COMPLETED "$FIX/wlan-recovery" wlan0 > "$TMP/healthy.out" 2>&1
if [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && [ ! -e "$RUN/wlan-recovery/wlan0.last" ] && ! grep -q 'ip link' "$LOG"; then
  ok "Gesunde Verbindung beendet Recovery und loescht Zustand"
else
  bad "Gesunde Verbindung laesst Zustand stehen oder greift ein"
fi

printf '\nVertragstest: %d PASS, %d FAIL\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
