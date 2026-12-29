#!/usr/bin/env bash
# origin: 5-medinix-core/50-foundation/509-installer.nix:162-193 (main e0f8948, extrahiert #244)
# purpose: GPU-Hersteller aus PCI-Sysfs erkennen, je Zeile nvidia/intel-legacy/intel-modern/amd ausgeben (Binary medinix-detect-gpu)
# invocation: medinix-install (GPU-Autoerkennung) oder direkt; keine Argumente
# contract: Args: keine (ignoriert). Env: keine. Exit: immer 0 (explizit). State: nur lesend /sys/bus/pci/devices. Secrets: keine
# used-by: 509-installer-install.sh via MEDINIX_INSTALL_DETECT_GPU_BIN; environment.systemPackages
# issue: #244 (Scripting-Umbau #248)
# status: active
set -eu
has_nvidia=0
has_intel_legacy=0
has_intel_modern=0
has_amd=0
for dev in /sys/bus/pci/devices/*; do
  [ -r "$dev/class" ] || continue
  class="$(cat "$dev/class")"
  case "$class" in
    0x0300*|0x0380*) ;;
    *) continue ;;
  esac
  vendor="$(cat "$dev/vendor")"
  device="$(cat "$dev/device")"
  case "$vendor" in
    0x10de) has_nvidia=1 ;;
    0x1002) has_amd=1 ;;
    0x8086)
      case "$device" in
        0x19*|0x59*|0x3e*|0x9b*|0x8a*) has_intel_legacy=1 ;;
        *) has_intel_modern=1 ;;
      esac
      ;;
  esac
done
if [ "$has_nvidia" -eq 1 ]; then echo nvidia; fi
if [ "$has_intel_legacy" -eq 1 ]; then echo intel-legacy; fi
if [ "$has_intel_modern" -eq 1 ]; then echo intel-modern; fi
if [ "$has_amd" -eq 1 ]; then echo amd; fi
exit 0
