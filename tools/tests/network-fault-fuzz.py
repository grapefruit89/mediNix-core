#!/usr/bin/env python3
"""Deterministic fault-injection fuzzer for the mediNix sticky-network contract v3.

The harness builds a real fixture from the current NixOS module and executes the
generated recovery/dispatcher scripts against a deterministic mocked sysfs,
wpa_supplicant, systemd, DHCP, DNS, routing and upstream environment.

It never touches a real network interface, never deploys and never emits secrets.
The network-layer model is a reproducible test fixture, not a claim about every
real-world failure mode.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import random
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
TRANSIENT_STATES = {
    "SCANNING",
    "ASSOCIATING",
    "ASSOCIATED",
    "AUTHENTICATING",
    "4WAY_HANDSHAKE",
    "GROUP_HANDSHAKE",
}
ASSOC_SEQUENCE = [
    "SCANNING",
    "ASSOCIATING",
    "AUTHENTICATING",
    "4WAY_HANDSHAKE",
    "GROUP_HANDSHAKE",
    "COMPLETED",
]
BLACKHOLE_FAIL_AFTER = 60
STUCK_NO_ACTION_AFTER = 120
STUCK_STALL_AFTER = 150
LEASE_TIME = 60
DEFAULT_DHCP_DELAY = 3

FLAKE = r'''{
  description = "mediNix network fault fuzz fixture";
  inputs = {
    mediNix-core.url = "path:@@REPO@@";
    nixpkgs.follows = "mediNix-core/nixpkgs";
  };
  outputs = { self, nixpkgs, mediNix-core, ... }:
    let
      lib = nixpkgs.lib;
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      cfg = (lib.nixosSystem {
        system = "x86_64-linux";
        modules = [ mediNix-core.nixosModules.default {
          medinix.role = "none";
          medinix.network.hotplug.enable = true;
          medinix.network.wlanRecovery.enable = true;
          system.stateVersion = "24.11";
          networking.hostName = "contract";
          networking.useDHCP = false;
          networking.wireless.enable = true;
          networking.wireless.networks."TestNet".pskRaw = "ext:test";
          nixpkgs.config.allowUnfree = true;
          boot.loader.grub.enable = false;
          fileSystems."/" = { device = "none"; fsType = "tmpfs"; };
        } ];
      }).config;
      lan = cfg.systemd.network.networks."10-lan-hotplug";
      wlan = cfg.systemd.network.networks."20-wlan-hotplug";
      configJson = builtins.toJSON {
        lanMetric = lan.dhcpV4Config.RouteMetric or 1024;
        wlanMetric = wlan.dhcpV4Config.RouteMetric or 1024;
        lanV6Metric = lan.ipv6AcceptRAConfig.RouteMetric or 1024;
        wlanV6Metric = wlan.ipv6AcceptRAConfig.RouteMetric or 1024;
        lanSendRelease = lan.dhcpV4Config.SendRelease or null;
        wlanSendRelease = wlan.dhcpV4Config.SendRelease or null;
        lanDNSDefaultRoute = lan.networkConfig.DNSDefaultRoute or null;
        wlanDNSDefaultRoute = wlan.networkConfig.DNSDefaultRoute or null;
        lanActivationPolicy = lan.linkConfig.ActivationPolicy or "";
        wlanActivationPolicy = wlan.linkConfig.ActivationPolicy or "";
        lanRequiredForOnline = lan.linkConfig.RequiredForOnline or "";
        wlanRequiredForOnline = wlan.linkConfig.RequiredForOnline or "";
        resetStates = cfg.services.networkd-dispatcher.rules."wlan-reset".onState or [ ];
        healthyStates = cfg.services.networkd-dispatcher.rules."wlan-healthy".onState or [ ];
        recoveryTimerPresent = builtins.hasAttr "medinix-wlan-recovery" (cfg.systemd.timers or { });
        recoveryServicePresent = builtins.hasAttr "medinix-wlan-recovery" (cfg.systemd.services or { });
        wpaRestart = cfg.systemd.services.wpa_supplicant.serviceConfig.Restart or "";
      };
      recovery = builtins.head (lib.splitString " " (toString cfg.systemd.services.medinix-wlan-recovery.serviceConfig.ExecStart));
      resetScript = pkgs.writeText "wlan-reset.sh" cfg.services.networkd-dispatcher.rules."wlan-reset".script;
      healthyScript = pkgs.writeText "wlan-healthy.sh" cfg.services.networkd-dispatcher.rules."wlan-healthy".script;
      fixture = pkgs.runCommand "network-fault-fuzz-fixture" { } ''
        mkdir -p $out
        cp ${resetScript} $out/wlan-reset
        cp ${healthyScript} $out/wlan-healthy
        cp ${recovery} $out/wlan-recovery
        chmod +x $out/wlan-recovery $out/wlan-reset $out/wlan-healthy
        cat > $out/network.json <<'EOF'
        ${configJson}
        EOF
      '';
    in {
      packages.x86_64-linux.fixture = fixture;
    };
}'''

STUBS = {
    "wpa_cli": r'''#!/bin/sh
echo "wpa_cli $*" >> "$SIM_LOG"
last=""
for a in "$@"; do last=$a; done
if [ "$last" = "status" ]; then
  if [ "$(cat "$SIM_SERVICE_ACTIVE" 2>/dev/null || echo 0)" = "1" ]; then
    if [ -s "$SIM_WPA_RAW" ]; then cat "$SIM_WPA_RAW"; else cat "$SIM_WPA_STATUS" 2>/dev/null || true; fi
  fi
elif [ "$last" = "list_networks" ]; then
  cat "$SIM_NETWORKS" 2>/dev/null || true
fi
exit 0
''',
    "ip": r'''#!/bin/sh
echo "ip $*" >> "$SIM_LOG"
ST="$SIM_STATE"
fam=4
while [ $# -gt 0 ]; do
  case "$1" in
    -4) fam=4; shift ;;
    -6) fam=6; shift ;;
    -o|-br|-j|-n) shift ;;
    *) break ;;
  esac
done
cmd="${1:-}"
[ -n "$cmd" ] || exit 0
shift
routefile="$ST/routes.v$fam"
case "$cmd" in
  link)
    exit 0
    ;;
  addr)
    iface=""
    prev=""
    for a in "$@"; do
      [ "$prev" = "dev" ] && iface="$a"
      prev="$a"
    done
    if [ -n "$iface" ] && [ "$(cat "$ST/carrier.$iface" 2>/dev/null || echo 0)" = "1" ] && [ "$(cat "$ST/bound.$iface" 2>/dev/null || echo 0)" = "1" ]; then
      if [ "$fam" = "4" ]; then
        echo "2: $iface    inet 192.0.2.10/24 scope global dynamic $iface"
      else
        echo "2: $iface    inet6 2001:db8::10/64 scope global dynamic"
      fi
    fi
    exit 0
    ;;
  neigh)
    [ "${1:-}" = "get" ] || exit 0
    gw="${2:-}"
    shift 2
    iface=""
    while [ $# -gt 0 ]; do
      if [ "$1" = "dev" ] && [ $# -ge 2 ]; then iface="$2"; shift 2; else shift; fi
    done
    if [ -n "$iface" ] && [ -n "$gw" ] \
      && [ "$(cat "$ST/carrier.$iface" 2>/dev/null || echo 0)" = "1" ] \
      && [ "$(cat "$ST/bound.$iface" 2>/dev/null || echo 0)" = "1" ] \
      && [ "$(cat "$ST/gateway_ok.$iface.$fam" 2>/dev/null || echo 0)" = "1" ] \
      && grep -q "^$iface " "$routefile" 2>/dev/null; then
      echo "$gw dev $iface lladdr aa:bb:cc:dd:ee:ff REACHABLE"
      exit 0
    fi
    exit 2
    ;;
  route)
    op="${1:-}"
    [ -n "$op" ] || exit 0
    shift
    touch "$routefile"
    gw=""
    iface=""
    metric=""
    while [ $# -gt 0 ]; do
      case "$1" in
        via) gw="${2:-}"; shift 2 ;;
        dev) iface="${2:-}"; shift 2 ;;
        metric) metric="${2:-}"; shift 2 ;;
        *) shift ;;
      esac
    done
    case "$op" in
      show)
        while read -r if m g; do
          [ -n "$if" ] || continue
          if [ -n "$iface" ] && [ "$if" != "$iface" ]; then continue; fi
          if [ "$g" = "-" ]; then
            echo "default dev $if metric $m"
          else
            echo "default via $g dev $if metric $m"
          fi
        done < "$routefile"
        exit 0
        ;;
      add|replace)
        [ -n "$iface" ] || exit 2
        [ -n "$metric" ] || exit 2
        [ -n "$gw" ] || gw="-"
        grep -v "^$iface $metric " "$routefile" > "$routefile.tmp" 2>/dev/null || true
        echo "$iface $metric $gw" >> "$routefile.tmp"
        mv "$routefile.tmp" "$routefile"
        exit 0
        ;;
      del)
        if [ -n "$iface" ] && [ -n "$metric" ]; then
          grep -v "^$iface $metric " "$routefile" > "$routefile.tmp" 2>/dev/null || true
        elif [ -n "$iface" ]; then
          grep -v "^$iface " "$routefile" > "$routefile.tmp" 2>/dev/null || true
        else
          : > "$routefile.tmp"
        fi
        mv "$routefile.tmp" "$routefile"
        exit 0
        ;;
    esac
    exit 0
    ;;
esac
exit 0
''',
    "networkctl": r'''#!/bin/sh
echo "networkctl $*" >> "$SIM_LOG"
ST="$SIM_STATE"
cmd="${1:-}"
iface="${2:-}"
if [ "$cmd" = "reconfigure" ] && [ -n "$iface" ]; then
  if [ "$(cat "$ST/carrier.$iface" 2>/dev/null || echo 0)" = "1" ] && [ "$(cat "$ST/bound.$iface" 2>/dev/null || echo 0)" = "1" ]; then
    metric=$(cat "$ST/metric.$iface" 2>/dev/null || true)
    if [ -n "$metric" ]; then
      for fam in 4 6; do
        rf="$ST/routes.v$fam"
        gw=$(cat "$ST/gw.$iface.$fam" 2>/dev/null || true)
        [ -n "$gw" ] || continue
        touch "$rf"
        grep -v "^$iface " "$rf" > "$rf.tmp" 2>/dev/null || true
        echo "$iface $metric $gw" >> "$rf.tmp"
        mv "$rf.tmp" "$rf"
      done
    fi
  fi
fi
exit 0
''',
    "curl": r'''#!/bin/sh
echo "curl $*" >> "$SIM_LOG"
ST="$SIM_STATE"
iface=""
url=""
while [ $# -gt 0 ]; do
  case "$1" in
    --interface) iface="${2:-}"; shift 2 ;;
    --connect-timeout|--max-time|--output|--write-out) shift 2 ;;
    --silent) shift ;;
    http://*|https://*) url="$1"; shift ;;
    *) shift ;;
  esac
done
[ -n "$iface" ] && [ -n "$url" ] || exit 7
fam=4
case "$url" in
  *\[*) fam=6 ;;
esac
[ "$(cat "$ST/carrier.$iface" 2>/dev/null || echo 0)" = "1" ] || exit 7
[ "$(cat "$ST/bound.$iface" 2>/dev/null || echo 0)" = "1" ] || exit 7
[ "$(cat "$ST/gateway_ok.$iface.$fam" 2>/dev/null || echo 0)" = "1" ] || exit 7
[ "$(cat "$ST/internet_ok.$iface.$fam" 2>/dev/null || echo 0)" = "1" ] || exit 7
grep -q "^$iface " "$ST/routes.v$fam" 2>/dev/null || exit 7
echo "0.012345"
exit 0
''',
    "getent": r'''#!/bin/sh
echo "getent $*" >> "$SIM_LOG"
if [ "$(cat "$SIM_STATE/dns_ok" 2>/dev/null || echo 0)" = "1" ]; then
  echo "93.184.216.34 STREAM ${2:-example.com}"
  exit 0
fi
exit 2
''',
    "iw": r'''#!/bin/sh
echo "iw $*" >> "$SIM_LOG"
exit 0
''',
    "systemctl": r'''#!/bin/sh
echo "systemctl $*" >> "$SIM_LOG"
case "$*" in
  *"is-active"*)
    if [ "$(cat "$SIM_SERVICE_ACTIVE" 2>/dev/null || echo 0)" = "1" ]; then exit 0; else exit 3; fi
    ;;
esac
exit 0
''',
    "journalctl": r'''#!/bin/sh
echo "journalctl $*" >> "$SIM_LOG"
cat "$SIM_JOURNAL" 2>/dev/null || true
exit 0
''',
    "date": r'''#!/bin/sh
cat "$SIM_NOW" 2>/dev/null || /usr/bin/date +%s
''',
    "udevadm": r'''#!/bin/sh
echo "udevadm $*" >> "$SIM_LOG"
if [ "$1" = "settle" ] && [ -n "${SIM_UDEV_HOOK:-}" ] && [ -x "$SIM_UDEV_HOOK" ]; then
  "$SIM_UDEV_HOOK" "$@"
fi
exit 0
''',
    "udev-hook.sh": r'''#!/bin/sh
drv="${SIM_DRV_DIR:?}"
id="${SIM_USBIF:?}"
if [ -s "$drv/unbind" ] && [ "$(cat "$drv/unbind")" = "$id" ]; then
  rm -f "$drv/$id"
fi
if [ -s "$drv/bind" ] && [ "$(cat "$drv/bind")" = "$id" ] && [ ! -e "$drv/$id" ]; then
  : > "$drv/$id"
fi
exit 0
''',
}


def write_exec(path: Path, text: str) -> None:
    path.write_text(text)
    path.chmod(0o755)


def build_fixture() -> Path:
    with tempfile.TemporaryDirectory(prefix="medinix-fuzz-flake-") as tmp:
        flake = FLAKE.replace("@@REPO@@", str(REPO_ROOT))
        (Path(tmp) / "flake.nix").write_text(flake)
        proc = subprocess.run(
            [
                "nix",
                "build",
                "--no-link",
                "--print-out-paths",
                f"path:{tmp}#packages.x86_64-linux.fixture",
            ],
            text=True,
            capture_output=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(proc.stderr.strip() or proc.stdout.strip())
        lines = [line.strip() for line in proc.stdout.splitlines() if line.strip()]
        return Path(lines[-1])


def make_stubs() -> Path:
    path = Path(tempfile.mkdtemp(prefix="medinix-fuzz-stubs-"))
    for name, text in STUBS.items():
        write_exec(path / name, text)
    return path


@dataclass
class PathState:
    name: str
    metric: int
    kernel: str
    present: bool = True
    carrier: bool = True
    bound: bool = True
    lease_until: float = 0.0
    dhcp_bind_at: float | None = None
    dhcp_block: bool = False
    dhcp_delay: int = DEFAULT_DHCP_DELAY


@dataclass
class WlanExtra:
    service_active: bool = True
    service_locked_inactive: bool = False
    service_auto_restart_at: float | None = None
    wpa_state: str | None = "COMPLETED"
    assoc_idx: int = len(ASSOC_SEQUENCE) - 1
    assoc_next_at: float | None = None
    ap_available: bool = True
    auth_failed: bool = False
    unresponsive: bool = False
    stuck_event: dict[str, Any] | None = None
    last_action_at: float | None = None
    action_count: int = 0
    harmful_action: bool = False


class ScenarioEnv:
    def __init__(self, stubs: Path) -> None:
        self.td = tempfile.TemporaryDirectory(prefix="medinix-fuzz-scenario-")
        self.root = Path(self.td.name)
        self.stubs = stubs
        self.sys = self.root / "sys"
        self.run = self.root / "run"
        self.wpactl = self.root / "wpactl"
        self.run.mkdir()
        self.wpactl.mkdir()
        self.log = self.root / "stub.log"
        self.state = self.root / "state"
        self.state.mkdir()
        self.now_file = self.root / "now"
        self.service_file = self.root / "service_active"
        self.wpa_file = self.root / "wpa_status"
        self.raw_file = self.root / "wpa_raw"
        self.networks_file = self.root / "networks"
        self.journal_file = self.root / "journal"
        self.dev_if = self.sys / "devices/usb1/1-8/1-8.4/1-8.4:1.0"
        self.drv_dir = self.sys / "bus/usb/drivers/fakedrv"
        self.usbif = "1-8.4:1.0"
        pci_dev = self.sys / "devices/pci0000:00/0000:00:1f.6"
        (self.sys / "class/net/eno1").mkdir(parents=True)
        (self.sys / "class/net/eno1/carrier").write_text("1\n")
        pci_dev.mkdir(parents=True)
        (self.sys / "class/net/eno1/device").symlink_to(pci_dev)
        self.dev_if.mkdir(parents=True)
        self.drv_dir.mkdir(parents=True)
        (self.sys / "bus/usb/devices").mkdir(parents=True)
        (self.dev_if / "subsystem").symlink_to(self.sys / "bus/usb")
        (self.dev_if / "driver").symlink_to(self.drv_dir)
        (self.drv_dir / "bind").touch()
        (self.drv_dir / "unbind").touch()
        (self.drv_dir / self.usbif).touch()
        self.wlan_class = self.sys / "class/net/wlan0"
        self.set_wlan_present(True)
        self.log.touch()
        self.now_file.write_text("0")
        self.networks_file.write_text("network id / ssid / bssid / flags\n0 TestNet any\n")
        self.journal_file.write_text("")

    def close(self) -> None:
        self.td.cleanup()

    def set_wlan_present(self, present: bool) -> None:
        if present:
            if not self.wlan_class.exists():
                (self.wlan_class / "wireless").mkdir(parents=True)
                (self.wlan_class / "device").symlink_to(self.dev_if)
                (self.wlan_class / "carrier").write_text("1\n")
            if not (self.drv_dir / self.usbif).exists():
                (self.drv_dir / self.usbif).touch()
        elif self.wlan_class.exists():
            shutil.rmtree(self.wlan_class)

    def env_for(self, now: int, iface: str | None = None) -> dict[str, str]:
        self.now_file.write_text(str(now))
        env = os.environ.copy()
        env.update(
            {
                "MEDINIX_EXTRA_PATH": str(self.stubs),
                "MEDINIX_SYSFS_ROOT": str(self.sys),
                "MEDINIX_RUN_DIR": str(self.run),
                "MEDINIX_WPA_CTL_DIR": str(self.wpactl),
                "SIM_LOG": str(self.log),
                "SIM_STATE": str(self.state),
                "SIM_NOW": str(self.now_file),
                "SIM_SERVICE_ACTIVE": str(self.service_file),
                "SIM_WPA_STATUS": str(self.wpa_file),
                "SIM_WPA_RAW": str(self.raw_file),
                "SIM_NETWORKS": str(self.networks_file),
                "SIM_JOURNAL": str(self.journal_file),
                "SIM_DRV_DIR": str(self.drv_dir),
                "SIM_USBIF": self.usbif,
                "SIM_UDEV_HOOK": str(self.stubs / "udev-hook.sh"),
            }
        )
        if iface is not None:
            env["IFACE"] = iface
        return env


@dataclass
class ScenarioResult:
    seed: int
    ok: bool
    failures: list[str] = field(default_factory=list)
    events: list[dict[str, Any]] = field(default_factory=list)
    actions: list[dict[str, Any]] = field(default_factory=list)
    details: list[str] = field(default_factory=list)


class Simulator:
    def __init__(self, fixture: Path, config: dict[str, Any], stubs: Path, seed: int, events: list[dict[str, Any]]) -> None:
        self.seed = seed
        self.events = events
        self.env = ScenarioEnv(stubs)
        self.recovery = fixture / "wlan-recovery"
        self.reset = fixture / "wlan-reset"
        self.healthy = fixture / "wlan-healthy"
        self.eth = PathState("eth", int(config["lanMetric"]), "eno1")
        self.wlan_path = PathState("wlan", int(config["wlanMetric"]), "wlan0")
        self.paths = [self.eth, self.wlan_path]
        self.wlan = WlanExtra()
        self.eth.lease_until = LEASE_TIME
        self.wlan_path.lease_until = LEASE_TIME
        self.gateway_ok = {
            "eth": {"4": True, "6": True},
            "wlan": {"4": True, "6": True},
        }
        self.internet_ok = {
            "eth": {"4": True, "6": True},
            "wlan": {"4": True, "6": True},
        }
        self.gw = {
            "eth": {"4": "192.168.2.1", "6": "fe80::1"},
            "wlan": {"4": "192.168.2.2", "6": "fe80::2"},
        }
        self.dns_ok = True
        self.dns_fault = None
        self.t = 0
        self.failures: list[str] = []
        self.failure_details: list[str] = []
        self.actions: list[dict[str, Any]] = []
        self.events_seen: list[dict[str, Any]] = []
        self.blackhole_since: dict[str, int | None] = {"4": None, "6": None}
        self.blackhole_marked: dict[str, bool] = {"4": False, "6": False}
        self.transient_state: str | None = None
        self.transient_since: int | None = None
        self.stuck_marked = False
        self.stall_marked = False
        self.prev_carrier = {"eth": True, "wlan": True}
        self.prev_route = {
            "eth": {"4": True, "6": True},
            "wlan": {"4": True, "6": True},
        }
        self.prev_present = {"eth": True, "wlan": True}
        self.prev_wlan_auto_restart: int | None = None
        for p in self.paths:
            for fam in ("4", "6"):
                self.env.state.joinpath(f"gw.{p.kernel}.{fam}").write_text(self.gw[p.name][fam] + "\n")
            self.env.state.joinpath(f"metric.{p.kernel}").write_text(str(p.metric) + "\n")
            self.set_routes_for_iface(p, ("4", "6"), "install")

    def route_file(self, fam: str) -> Path:
        return self.env.state / f"routes.v{fam}"

    def read_route_entries(self, fam: str) -> list[tuple[str, int, str]]:
        path = self.route_file(fam)
        entries: list[tuple[str, int, str]] = []
        if not path.exists():
            return entries
        for line in path.read_text().splitlines():
            parts = line.split()
            if len(parts) < 3:
                continue
            try:
                metric = int(parts[1])
            except ValueError:
                continue
            entries.append((parts[0], metric, parts[2]))
        return entries

    def write_route_entries(self, fam: str, entries: list[tuple[str, int, str]]) -> None:
        self.route_file(fam).write_text(
            "".join(f"{iface} {metric} {gw}\n" for iface, metric, gw in entries)
        )

    def set_routes_for_iface(
        self, p: PathState, fams: tuple[str, ...], mode: str, metric: int | None = None
    ) -> None:
        for fam in fams:
            entries = [e for e in self.read_route_entries(fam) if e[0] != p.kernel]
            if mode != "remove":
                m = p.metric if metric is None else metric
                entries.append((p.kernel, m, self.gw[p.name][fam]))
            self.write_route_entries(fam, entries)

    def remove_routes_for_iface(self, p: PathState) -> None:
        self.set_routes_for_iface(p, ("4", "6"), "remove")

    def event_families(self, ev: dict[str, Any]) -> tuple[str, ...]:
        fam = str(ev.get("family", "both"))
        if fam in ("4", "6"):
            return (fam,)
        return ("4", "6")

    def fail(self, code: str, detail: str = "") -> None:
        if code not in self.failures:
            self.failures.append(code)
        if detail and detail not in self.failure_details:
            self.failure_details.append(detail)

    def derived_carrier(self, name: str) -> bool:
        if name == "eth":
            return self.eth.present and not self.active("eth_carrier_down", "eth")
        p = self.wlan_path
        w = self.wlan
        if not p.present or not w.service_active:
            return False
        if w.stuck_event is not None or w.unresponsive or w.auth_failed:
            return False
        if not w.ap_available:
            return False
        return w.wpa_state == "COMPLETED"

    def active(self, kind: str, iface: str | None = None) -> bool:
        for ev in self.events:
            if ev.get("kind") != kind or ev.get("cleared") or ev.get("_applied"):
                continue
            if iface is not None and ev.get("iface") != iface:
                continue
            dur = int(ev.get("duration", 0))
            if dur <= 0:
                continue
            if int(ev["start"]) <= self.t < int(ev["start"]) + dur:
                return True
        return False

    def active_events(self, kind: str, iface: str | None = None) -> list[dict[str, Any]]:
        out = []
        for ev in self.events:
            if ev.get("kind") != kind or ev.get("kind") == "_applied" or ev.get("cleared"):
                continue
            if iface is not None and ev.get("iface") != iface:
                continue
            dur = int(ev.get("duration", 0))
            if dur <= 0:
                continue
            if int(ev["start"]) <= self.t < int(ev["start"]) + dur:
                out.append(ev)
        return out

    def active_family(self, kind: str, iface: str, fam: str) -> bool:
        for ev in self.active_events(kind, iface):
            if str(ev.get("family", "both")) in ("both", fam):
                return True
        return False

    def apply_one_shot(self, ev: dict[str, Any]) -> None:
        if ev.get("_applied"):
            return
        ev["_applied"] = True
        kind = ev["kind"]
        iface = str(ev.get("iface", "wlan"))
        p = self.eth if iface == "eth" else self.wlan_path
        if kind == "wpa_service_inactive":
            self.wlan.service_active = False
            self.wlan.service_locked_inactive = True
            self.wlan.service_auto_restart_at = None
            self.wlan.assoc_next_at = None
        elif kind == "wpa_crash":
            self.wlan.service_active = False
            self.wlan.service_locked_inactive = False
            self.wlan.service_auto_restart_at = self.t + 2
            self.wlan.assoc_next_at = None
        elif kind == "dhcp_lease_loss":
            p.bound = False
            p.lease_until = 0
            p.dhcp_bind_at = None
            self.remove_routes_for_iface(p)
        elif kind == "route_missing":
            self.set_routes_for_iface(p, self.event_families(ev), "remove")
        elif kind == "metric_wrong":
            self.set_routes_for_iface(
                p, self.event_families(ev), "install", int(ev.get("metric", 50))
            )
        elif kind == "resume_lost_assoc":
            if self.wlan.service_active:
                self.wlan.wpa_state = "DISCONNECTED"
                self.wlan.assoc_idx = 0
                self.wlan.assoc_next_at = None
        elif kind == "dhcp_renew_fail":
            p.bound = False
            p.lease_until = 0
            p.dhcp_bind_at = None
            self.remove_routes_for_iface(p)

    def apply_fault_flags(self) -> None:
        w = self.wlan
        p_w = self.wlan_path
        p_e = self.eth
        # One-shot events.
        for ev in self.events:
            if int(ev["start"]) == self.t and int(ev.get("duration", 0)) <= 0:
                self.apply_one_shot(ev)
                self.events_seen.append(ev)
        # WLAN AP/authentication/supplicant faults.
        w.ap_available = not (self.active("ap_gone_short", "wlan") or self.active("ap_gone_long", "wlan") or self.active("ap_unreachable", "wlan"))
        w.auth_failed = self.active("auth_fail", "wlan")
        w.unresponsive = self.active("wpa_unresponsive", "wlan")
        stuck_active = []
        for kind, state in (
            ("wpa_stuck_scanning", "SCANNING"),
            ("wpa_stuck_associating", "ASSOCIATING"),
            ("wpa_stuck_authenticating", "AUTHENTICATING"),
            ("wpa_stuck_handshake", "4WAY_HANDSHAKE"),
        ):
            for ev in self.active_events(kind, "wlan"):
                stuck_active.append((ev, state))
        if stuck_active:
            stuck_active.sort(key=lambda x: int(x[0]["start"]))
            ev, state = stuck_active[0]
            w.stuck_event = ev
            w.stuck_event["_state"] = state
        elif w.stuck_event is not None:
            # Event ended or was cleared by a successful recovery stage.
            w.stuck_event = None
        # Hardware / carrier / DHCP / routing / DNS faults.
        p_w.present = not (
            self.active("wlan_disappear", "wlan") or self.active("usb_unbind_bind", "wlan")
        )
        for p in (p_e, p_w):
            for ev in self.active_events("dhcp_renew_fail", p.name):
                if not ev.get("lease_dropped"):
                    ev["lease_dropped"] = True
                    p.bound = False
                    p.lease_until = 0
                    p.dhcp_bind_at = None
                    self.remove_routes_for_iface(p)
            p.dhcp_block = self.active("dhcp_no_answer", p.name) or self.active("dhcp_renew_fail", p.name)
            delays = []
            for ev in self.active_events("dhcp_delayed", p.name):
                delays.append(int(ev.get("delay", 20)))
            p.dhcp_delay = max(delays) if delays else DEFAULT_DHCP_DELAY
            for fam in ("4", "6"):
                gw_dead = self.active_family("gateway_unreachable", p.name, fam)
                up_dead = self.active_family("upstream_dead", p.name, fam) or self.active_family(
                    "eth_link_up_upstream_dead", p.name, fam
                )
                self.gateway_ok[p.name][fam] = not gw_dead
                self.internet_ok[p.name][fam] = not (gw_dead or up_dead)
        dns_faults = [
            ev
            for ev in self.events
            if ev.get("kind") in {"dns_unreachable", "dns_timeout", "dns_wrong_answer"}
            and int(ev["start"]) <= self.t < int(ev["start"]) + int(ev.get("duration", 0))
            and not ev.get("cleared")
        ]
        self.dns_ok = not dns_faults
        self.dns_fault = dns_faults[0]["kind"] if dns_faults else None

    def update_wpa(self) -> None:
        p_w = self.wlan_path
        w = self.wlan
        if p_w.present != self.prev_present["wlan"]:
            if p_w.present:
                self.env.set_wlan_present(True)
                w.service_active = False
                w.service_locked_inactive = False
                w.service_auto_restart_at = self.t + 2
                w.wpa_state = None
                w.assoc_idx = 0
                w.assoc_next_at = None
                w.stuck_event = None
            else:
                self.env.set_wlan_present(False)
                w.service_active = False
                w.service_locked_inactive = False
                w.service_auto_restart_at = self.t + 2
                w.wpa_state = None
                w.assoc_idx = 0
                w.assoc_next_at = None
        if p_w.present and not w.service_active:
            if not w.service_locked_inactive and w.service_auto_restart_at is not None and self.t >= w.service_auto_restart_at:
                w.service_active = True
                w.service_auto_restart_at = None
                w.wpa_state = None
                w.assoc_idx = 0
                w.assoc_next_at = None
            elif not w.service_locked_inactive and w.service_auto_restart_at is not None and self.t < w.service_auto_restart_at:
                pass
            elif not w.service_locked_inactive and w.service_auto_restart_at is None and not p_w.present:
                w.service_auto_restart_at = self.t + 2
        if not p_w.present:
            w.wpa_state = None
            w.assoc_next_at = None
            return
        if not w.service_active:
            w.wpa_state = None
            w.assoc_next_at = None
            return
        if w.stuck_event is not None:
            w.wpa_state = str(w.stuck_event.get("_state", "SCANNING"))
            w.assoc_next_at = None
            return
        if w.unresponsive:
            w.wpa_state = None
            w.assoc_next_at = None
            return
        if w.auth_failed:
            w.wpa_state = "DISCONNECTED"
            w.assoc_next_at = None
            return
        if not w.ap_available:
            w.wpa_state = "SCANNING"
            w.assoc_next_at = None
            return
        if w.wpa_state == "COMPLETED":
            return
        if w.assoc_next_at is None:
            w.assoc_idx = 0
            w.wpa_state = ASSOC_SEQUENCE[0]
            w.assoc_next_at = self.t + 1
        elif self.t >= w.assoc_next_at and w.assoc_idx < len(ASSOC_SEQUENCE) - 1:
            w.assoc_idx += 1
            w.wpa_state = ASSOC_SEQUENCE[w.assoc_idx]
            w.assoc_next_at = self.t + 1

    def update_paths(self) -> None:
        old_carrier = {p.name: p.carrier for p in self.paths}
        self.eth.carrier = self.derived_carrier("eth")
        self.wlan_path.carrier = self.derived_carrier("wlan")
        for p in self.paths:
            if old_carrier[p.name] and not p.carrier:
                # Carrier loss clears the link configuration; DHCP is retried on return.
                p.bound = False
                p.lease_until = 0
                p.dhcp_bind_at = None
                self.remove_routes_for_iface(p)
            if not p.present or not p.carrier:
                if p.bound:
                    p.bound = False
                    self.remove_routes_for_iface(p)
                p.dhcp_bind_at = None
                p.lease_until = 0
                continue
            if not p.bound:
                if p.dhcp_block:
                    p.dhcp_bind_at = None
                else:
                    if p.dhcp_bind_at is None:
                        p.dhcp_bind_at = self.t + p.dhcp_delay
                    if self.t >= p.dhcp_bind_at:
                        p.bound = True
                        p.dhcp_bind_at = None
                        p.lease_until = self.t + LEASE_TIME
                        self.set_routes_for_iface(p, ("4", "6"), "install")
            else:
                if p.dhcp_block:
                    if p.lease_until <= self.t:
                        p.bound = False
                        p.dhcp_bind_at = None
                        p.lease_until = 0
                        self.remove_routes_for_iface(p)
                else:
                    p.lease_until = max(p.lease_until, self.t + LEASE_TIME)

    def derived(self) -> dict[str, dict[str, Any]]:
        out: dict[str, dict[str, Any]] = {}
        route_cache = {fam: self.read_route_entries(fam) for fam in ("4", "6")}
        for p in self.paths:
            ip = p.present and p.carrier and p.bound
            families: dict[str, dict[str, Any]] = {}
            for fam in ("4", "6"):
                entries = [e for e in route_cache[fam] if e[0] == p.kernel]
                routes = [(metric, gw) for _, metric, gw in entries]
                route = ip and bool(routes)
                metrics = [metric for metric, _ in routes] if route else []
                min_metric = min(metrics) if metrics else None
                gw_ok = bool(self.gateway_ok[p.name][fam])
                inet_ok = bool(self.internet_ok[p.name][fam])
                families[fam] = {
                    "route": route,
                    "metrics": metrics,
                    "min_metric": min_metric,
                    "gateway_ok": gw_ok,
                    "internet_ok": inet_ok,
                    "healthy": route and gw_ok and inet_ok,
                }
            out[p.name] = {
                "present": p.present,
                "carrier": p.carrier,
                "ip": ip,
                "families": families,
            }
        return out

    def default_path_for_family(self, d: dict[str, dict[str, Any]], fam: str) -> str | None:
        eligible: list[tuple[str, int]] = []
        for name, info in d.items():
            fi = info["families"][fam]
            if fi["route"] and fi["min_metric"] is not None:
                eligible.append((name, int(fi["min_metric"])))
        if not eligible:
            return None
        eligible.sort(key=lambda item: (item[1], 0 if item[0] == "eth" else 1))
        return eligible[0][0]

    def write_state_files(self) -> None:
        w = self.wlan
        self.env.service_file.write_text("1" if w.service_active else "0")
        if w.unresponsive and w.service_active:
            self.env.raw_file.write_text("no status available\n")
        else:
            self.env.raw_file.write_text("")
        if w.service_active and w.wpa_state:
            self.env.wpa_file.write_text(f"wpa_state={w.wpa_state}\n")
        else:
            self.env.wpa_file.write_text("")
        self.env.journal_file.write_text(
            "wlan0: WPA: 4-Way Handshake failed - pre-shared key may be incorrect\n"
            if w.auth_failed
            else ""
        )
        state = self.env.state
        state.joinpath("dns_ok").write_text("1\n" if self.dns_ok else "0\n")
        for p in self.paths:
            carrier_up = p.present and p.carrier
            bound_up = p.present and p.bound
            state.joinpath(f"metric.{p.kernel}").write_text(str(p.metric) + "\n")
            state.joinpath(f"carrier.{p.kernel}").write_text("1\n" if carrier_up else "0\n")
            state.joinpath(f"bound.{p.kernel}").write_text("1\n" if bound_up else "0\n")
            for fam in ("4", "6"):
                state.joinpath(f"gw.{p.kernel}.{fam}").write_text(self.gw[p.name][fam] + "\n")
                state.joinpath(f"gateway_ok.{p.kernel}.{fam}").write_text(
                    "1\n" if self.gateway_ok[p.name][fam] else "0\n"
                )
                state.joinpath(f"internet_ok.{p.kernel}.{fam}").write_text(
                    "1\n" if self.internet_ok[p.name][fam] else "0\n"
                )
            netdir = self.env.sys / "class/net" / p.kernel
            if netdir.is_dir():
                netdir.joinpath("carrier").write_text("1\n" if carrier_up else "0\n")

    def run_script(self, script: Path, args: list[str], source: str, iface_env: str | None = None) -> None:
        if script in (self.reset, self.healthy) and iface_env == "wlan0" and not self.wlan_path.present:
            return
        self.write_state_files()
        self.env.now_file.write_text(str(self.t))
        self.env.log.write_text("")
        env = self.env.env_for(self.t, iface=iface_env)
        try:
            subprocess.run(
                [str(script), *args],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=10,
                check=False,
            )
        except subprocess.TimeoutExpired:
            self.fail("script_timeout", f"{source} at t={self.t}")
            return
        text = self.env.log.read_text(errors="replace")
        self.apply_script_log(text, source)

    def apply_script_log(self, text: str, source: str) -> None:
        stage = 0
        start_service = False
        restart_service = False
        for line in text.splitlines():
            if line.startswith("systemctl start wpa_supplicant.service"):
                start_service = True
            if line.startswith("systemctl restart wpa_supplicant.service"):
                restart_service = True
            if line.startswith("ip link set wlan0 down"):
                stage = max(stage, 2)
            if line.startswith("udevadm settle"):
                stage = max(stage, 3)
            if line.startswith("wpa_cli ") and line.rstrip().endswith(" reassociate"):
                stage = max(stage, 1)
        if start_service or restart_service:
            self.wlan.service_active = True
            self.wlan.service_locked_inactive = False
            self.wlan.service_auto_restart_at = None
            if restart_service and self.wlan.unresponsive:
                for ev in self.events:
                    if ev.get("kind") == "wpa_unresponsive" and not ev.get("cleared"):
                        if int(ev["start"]) <= self.t < int(ev["start"]) + int(ev.get("duration", 0)):
                            ev["cleared"] = True
                self.wlan.unresponsive = False
            self.wlan.assoc_next_at = None
            self.wlan.last_action_at = self.t
            self.wlan.action_count += 1
            stage = max(stage, 1) if restart_service else stage
        if stage > 0:
            w = self.wlan
            w.last_action_at = self.t
            w.action_count += 1
            if w.stuck_event is not None:
                req = int(w.stuck_event.get("required_stage", 1))
                if stage >= req:
                    w.stuck_event["cleared"] = True
                    w.stuck_event = None
                    w.assoc_next_at = None
            if w.auth_failed and stage >= 2:
                w.harmful_action = True
            if stage >= 2:
                w.wpa_state = None if not w.auth_failed else "DISCONNECTED"
                w.assoc_idx = 0
                w.assoc_next_at = None
        if start_service or restart_service or stage > 0:
            self.actions.append({"t": self.t, "source": source, "stage": stage, "start": start_service, "restart": restart_service})

    def check_monitors(self, d: dict[str, dict[str, Any]]) -> None:
        for fam in ("4", "6"):
            dp = self.default_path_for_family(d, fam)
            healthy_other = any(
                d[name]["families"][fam]["healthy"] for name in d if name != dp
            )
            if dp is not None:
                fi = d[dp]["families"][fam]
                dp_healthy = fi["healthy"]
                # A route selected by metric but not end-to-end usable while another
                # path is fully healthy: silent upstream / gateway blackhole.
                if not dp_healthy and healthy_other:
                    if self.blackhole_since[fam] is None:
                        self.blackhole_since[fam] = self.t
                    since = self.blackhole_since[fam]
                    assert since is not None
                    if not self.blackhole_marked[fam] and self.t - since >= BLACKHOLE_FAIL_AFTER:
                        self.blackhole_marked[fam] = True
                        self.fail(
                            "blackhole_priority",
                            f"t={self.t} family=v{fam} default={dp} metric={fi['min_metric']} gateway={fi['gateway_ok']} internet={fi['internet_ok']} other healthy",
                        )
                else:
                    self.blackhole_since[fam] = None
                    self.blackhole_marked[fam] = False
            else:
                self.blackhole_since[fam] = None
                self.blackhole_marked[fam] = False
        # Hanging WLAN intermediate state without any recovery action.
        w = self.wlan
        state = w.wpa_state
        if self.wlan_path.present and w.service_active and state in TRANSIENT_STATES:
            if self.transient_state != state:
                self.transient_state = state
                self.transient_since = self.t
                self.stuck_marked = False
                self.stall_marked = False
            assert self.transient_since is not None
            since = self.transient_since
            last = w.last_action_at
            if (not self.stuck_marked) and ((last is None) or (last < since)):
                if self.t - since >= STUCK_NO_ACTION_AFTER:
                    self.stuck_marked = True
                    self.fail("stuck_no_recovery", f"t={self.t} state={state} since={since} last_action={last}")
            if not self.stall_marked:
                base = max(since, last if last is not None else since)
                if self.t - base >= STUCK_STALL_AFTER:
                    self.stall_marked = True
                    self.fail("stuck_recovery_stalled", f"t={self.t} state={state} since={since} last_action={last}")
        else:
            self.transient_state = None
            self.transient_since = None
            self.stuck_marked = False
            self.stall_marked = False
        if w.auth_failed and w.harmful_action:
            self.fail("auth_failed_harmful_reset", f"t={self.t} stage>=2 during auth rejection")

    def step(self) -> None:
        self.apply_fault_flags()
        self.update_wpa()
        self.update_paths()
        d = self.derived()
        # Dispatcher events on link/route state changes for every managed path.
        for p in self.paths:
            name = p.name
            if name == "wlan" and not p.present:
                self.env.set_wlan_present(False)
                continue
            if self.prev_carrier[name] and not d[name]["carrier"]:
                self.run_script(self.reset, [], f"dispatcher-reset-{name}", iface_env=p.kernel)
                self.update_paths()
                d = self.derived()
            became_routable = any(
                not self.prev_route[name][fam] and d[name]["families"][fam]["route"]
                for fam in ("4", "6")
            )
            if became_routable:
                self.run_script(self.healthy, [], f"dispatcher-healthy-{name}", iface_env=p.kernel)
                self.update_paths()
                d = self.derived()
        # Ereignisbasierte Recovery (#185): kein Dauertimer. Der Simulator
        # modelliert den 60-s-Watch nur bei vorhandenem WLAN-Adapter und
        # fehlender Routbarkeit als Sweep-Ereignis.
        if self.t >= 60 and self.t % 60 == 0 and self.prev_present.get("wlan"):
            self.run_script(self.recovery, ["--sweep"], "event-watch-sweep")
            self.update_paths()
            d = self.derived()
        self.prev_carrier = {name: info["carrier"] for name, info in d.items()}
        self.prev_route = {
            name: {fam: info["families"][fam]["route"] for fam in ("4", "6")}
            for name, info in d.items()
        }
        self.prev_present = {"eth": d["eth"]["present"], "wlan": d["wlan"]["present"]}
        self.check_monitors(d)

    def run(self, end_time: int) -> ScenarioResult:
        for t in range(0, end_time + 1):
            self.t = t
            self.step()
        d = self.derived()
        self.write_state_files()
        # Final active checks; all finite faults should have ended before settle.
        if not self.dns_ok:
            self.fail("final_dns_not_recovered")
        for fam in ("4", "6"):
            dp = self.default_path_for_family(d, fam)
            if dp is None or not d[dp]["families"][fam]["healthy"]:
                self.fail(
                    "final_not_online",
                    f"family=v{fam} default={dp} derived={json.dumps(d, sort_keys=True)} dns_ok={self.dns_ok}",
                )
        for p in self.paths:
            name = p.name
            info = d[name]
            if not info["present"]:
                self.fail(f"path_not_recovered:{name}:absent")
                continue
            for fam in ("4", "6"):
                fi = info["families"][fam]
                if not fi["healthy"]:
                    self.fail(
                        f"path_not_recovered:{name}",
                        f"family=v{fam} route={fi['route']} gateway={fi['gateway_ok']} internet={fi['internet_ok']}",
                    )
                if not fi["route"]:
                    self.fail(f"route_not_restored:{name}", f"family=v{fam}")
                elif fi["min_metric"] != p.metric:
                    self.fail(
                        f"metric_not_restored:{name}",
                        f"family=v{fam} got={fi['min_metric']} want={p.metric}",
                    )
            if name == "wlan" and self.wlan.wpa_state != "COMPLETED":
                self.fail(f"wlan_not_associated:{self.wlan.wpa_state}")
        if self.wlan.harmful_action:
            self.fail("auth_failed_harmful_reset")
        result = ScenarioResult(
            seed=self.seed,
            ok=not self.failures,
            failures=list(self.failures),
            events=self.events,
            actions=self.actions,
            details=list(self.failure_details),
        )
        self.env.close()
        return result


# Fault catalog: kind, interface hint, weight, duration range, extra.
FAULT_SPECS: list[tuple[str, str, float, tuple[int, int], dict[str, Any]]] = [
    ("wpa_service_inactive", "wlan", 1.0, (0, 0), {}),
    ("wpa_crash", "wlan", 1.0, (0, 0), {}),
    ("wpa_unresponsive", "wlan", 1.0, (15, 90), {}),
    ("wpa_stuck_scanning", "wlan", 1.0, (30, 150), {"state": "SCANNING"}),
    ("wpa_stuck_associating", "wlan", 1.0, (30, 150), {"state": "ASSOCIATING"}),
    ("wpa_stuck_authenticating", "wlan", 1.0, (30, 150), {"state": "AUTHENTICATING"}),
    ("wpa_stuck_handshake", "wlan", 1.0, (30, 150), {"state": "4WAY_HANDSHAKE"}),
    ("ap_gone_short", "wlan", 1.0, (5, 25), {}),
    ("ap_gone_long", "wlan", 0.8, (40, 150), {}),
    ("auth_fail", "wlan", 1.0, (15, 100), {}),
    ("ap_unreachable", "wlan", 0.9, (30, 120), {}),
    ("dhcp_no_answer", "eth|wlan", 1.0, (10, 120), {}),
    ("dhcp_delayed", "eth|wlan", 1.0, (10, 90), {"delay": 20}),
    ("dhcp_lease_loss", "eth|wlan", 1.0, (0, 0), {}),
    ("dhcp_renew_fail", "eth|wlan", 1.0, (10, 100), {}),
    ("dns_unreachable", "dns", 1.0, (10, 120), {}),
    ("dns_timeout", "dns", 1.0, (10, 120), {}),
    ("dns_wrong_answer", "dns", 1.0, (10, 120), {}),
    ("route_missing", "eth|wlan", 0.6, (0, 0), {}),
    ("metric_wrong", "eth|wlan", 0.6, (0, 0), {}),
    ("gateway_unreachable", "eth|wlan", 0.8, (15, 150), {}),
    ("upstream_dead", "eth|wlan", 0.8, (15, 150), {}),
    ("eth_carrier_down", "eth", 1.0, (2, 50), {}),
    ("wlan_disappear", "wlan", 1.0, (5, 60), {}),
    ("usb_unbind_bind", "wlan", 1.0, (2, 8), {}),
    ("resume_lost_assoc", "wlan", 1.0, (0, 0), {}),
]
FAULT_BY_KIND = {spec[0]: spec for spec in FAULT_SPECS}
FAULT_KINDS = [spec[0] for spec in FAULT_SPECS]


def make_event(rng: random.Random, kind: str, start: int, duration: int | None = None) -> dict[str, Any]:
    _, iface_hint, _, dur_range, extra = FAULT_BY_KIND[kind]
    iface = kind.split("_")[0] if False else iface_hint
    if iface_hint == "eth|wlan":
        iface = rng.choice(["eth", "wlan"])
    elif iface_hint == "wlan":
        iface = "wlan"
    elif iface_hint == "eth":
        iface = "eth"
    else:
        iface = "dns"
    if duration is None:
        lo, hi = dur_range
        duration = 0 if lo == 0 and hi == 0 else rng.randint(lo, hi)
    ev: dict[str, Any] = {"kind": kind, "iface": iface, "start": int(start), "duration": int(duration)}
    ev.update(extra)
    if kind == "dhcp_delayed":
        ev["delay"] = rng.choice([10, 20, 30])
    if kind.startswith("wpa_stuck_"):
        ev["required_stage"] = rng.choices([1, 2, 3], weights=[3, 2, 1])[0]
    if kind == "metric_wrong":
        ev["metric"] = rng.choice([700, 900, 1024]) if iface == "eth" else rng.choice([50, 80, 90])
    if kind in {
        "route_missing",
        "metric_wrong",
        "gateway_unreachable",
        "upstream_dead",
        "eth_link_up_upstream_dead",
    }:
        # Deterministic IPv4/IPv6 selection without consuming rng state.
        idx = (int(start) + int(duration) + len(kind)) % 3
        ev["family"] = ("4", "6", "both")[idx]
    return ev


def generate_scenario(seed: int) -> tuple[list[dict[str, Any]], int]:
    rng = random.Random(seed)
    events: list[dict[str, Any]] = []
    kind_weights = [spec[2] for spec in FAULT_SPECS]
    count = rng.randint(4, 8)
    for _ in range(count):
        kind = rng.choices(FAULT_KINDS, weights=kind_weights)[0]
        start = rng.randint(0, 180)
        if rng.random() < 0.15:
            start = 0
        events.append(make_event(rng, kind, start))
    # Simultaneous faults: align a second fault near an existing one.
    if len(events) >= 2 and rng.random() < 0.45:
        a, b = rng.sample(range(len(events)), 2)
        shift = rng.choice([0, 1, 2])
        new_start = max(0, min(360, int(events[a]["start"]) + shift))
        if events[b]["duration"] > 0:
            events[b]["start"] = new_start
        else:
            events[b]["start"] = new_start
    # Repeated flaps / fast transitions.
    if rng.random() < 0.45:
        flaps = rng.randint(2, 4)
        base = rng.randint(0, 150)
        for i in range(flaps):
            kind = rng.choice(["eth_carrier_down", "ap_gone_short", "wpa_crash", "wlan_disappear"])
            ev = make_event(rng, kind, base + i * rng.randint(2, 8), duration=rng.randint(1, 6))
            events.append(ev)
    # Ensure a boot-without-network variant is represented.
    if rng.random() < 0.12:
        kind = rng.choice(["wlan_disappear", "ap_gone_long", "dhcp_no_answer"])
        ev = make_event(rng, kind, 0, duration=rng.randint(20, 80))
        if event_ok(ev):
            events.append(ev)
    end = max((int(ev["start"]) + int(ev.get("duration", 0)) for ev in events), default=0)
    end += 120
    return events, end


def event_ok(ev: dict[str, Any]) -> bool:
    return ev.get("kind") in FAULT_BY_KIND


def check_config(config: dict[str, Any]) -> None:
    required_true = {
        "lanMetric < wlanMetric": config["lanMetric"] < config["wlanMetric"],
        "lanV6Metric < wlanV6Metric": config["lanV6Metric"] < config["wlanV6Metric"],
        "lanSendRelease false": config["lanSendRelease"] is False,
        "wlanSendRelease false": config["wlanSendRelease"] is False,
        "lanDNSDefaultRoute false": config["lanDNSDefaultRoute"] is False,
        "wlanDNSDefaultRoute false": config["wlanDNSDefaultRoute"] is False,
        "activation policy up": config["lanActivationPolicy"] == "up" and config["wlanActivationPolicy"] == "up",
        "required online no": config["lanRequiredForOnline"] == "no" and config["wlanRequiredForOnline"] == "no",
        "wpa restart always": config["wpaRestart"] == "always",
        "dispatcher reset states": all(s in config["resetStates"] for s in ("no-carrier", "off", "dormant")),
        "dispatcher healthy states": all(s in config["healthyStates"] for s in ("routable", "configured")),
        "event-driven recovery, no timer (#185)": config.get("recoveryTimerPresent") is False and config.get("recoveryServicePresent") is True,
    }
    bad = [name for name, ok in required_true.items() if not ok]
    if bad:
        raise RuntimeError("fixture config failed setup checks: " + ", ".join(bad))


def run_seed(
    seed: int, fixture: str, config: dict[str, Any], stubs: str
) -> ScenarioResult:
    events, end_time = generate_scenario(seed)
    sim = Simulator(Path(fixture), config, Path(stubs), seed, events)
    return sim.run(end_time)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scenarios", type=int, default=500)
    parser.add_argument("--base-seed", type=int, default=20261216)
    parser.add_argument("--seed", type=int, action="append", default=[])
    parser.add_argument("--failures-out", type=Path, default=None)
    parser.add_argument("--jobs", type=int, default=max(1, min(10, os.cpu_count() or 1)))
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args()

    fixture = build_fixture()
    config = json.loads((fixture / "network.json").read_text())
    check_config(config)
    stubs = make_stubs()
    try:
        if args.seed:
            seeds = list(args.seed)
        else:
            seeds = [args.base_seed + i for i in range(args.scenarios)]
        if args.jobs <= 1 or len(seeds) == 1:
            results = [run_seed(seed, str(fixture), config, str(stubs)) for seed in seeds]
        else:
            with concurrent.futures.ProcessPoolExecutor(max_workers=args.jobs) as pool:
                results = list(
                    pool.map(
                        run_seed,
                        seeds,
                        [str(fixture)] * len(seeds),
                        [config] * len(seeds),
                        [str(stubs)] * len(seeds),
                    )
                )
        coverage: dict[str, int] = {kind: 0 for kind in FAULT_KINDS}
        for res in results:
            for ev in res.events:
                coverage[ev["kind"]] = coverage.get(ev["kind"], 0) + 1
        for idx, res in enumerate(results):
            if not args.quiet and (res.ok is False or idx < 3):
                status = "PASS" if res.ok else "FAIL"
                if not res.ok:
                    print(
                        f"{status} seed={res.seed} failures={','.join(res.failures)}",
                        file=sys.stderr,
                    )
        passed = sum(1 for r in results if r.ok)
        failed = len(results) - passed
        cause_counts: dict[str, int] = {}
        for r in results:
            for f in r.failures:
                cause_counts[f] = cause_counts.get(f, 0) + 1
        failure_payload = {
            "schema": "mediNix.network-fuzz-failures.v1",
            "base_seed": args.base_seed if not args.seed else args.seed[0],
            "scenario_count": len(seeds),
            "pass": passed,
            "fail": failed,
            "failure_causes": dict(sorted(cause_counts.items())),
            "failure_seeds": [
                {
                    "seed": r.seed,
                    "failures": r.failures,
                    "events": r.events,
                }
                for r in results
                if not r.ok
            ],
        }
        if args.failures_out is not None:
            args.failures_out.parent.mkdir(parents=True, exist_ok=True)
            args.failures_out.write_text(json.dumps(failure_payload, indent=2, sort_keys=True) + "\n")
        # Deterministic summary; not using a timestamp keeps reruns comparable.
        print(f"scenarios={len(seeds)} pass={passed} fail={failed}")  # kein elapsed: Zwei-Laeufe byte-gleich (#185)
        print("failure_causes=" + json.dumps(dict(sorted(cause_counts.items())), sort_keys=True))
        print("fault_coverage=" + json.dumps(dict(sorted(coverage.items())), sort_keys=True))
        missing = [kind for kind, count in coverage.items() if count == 0]
        if missing:
            print("fault_coverage_missing=" + ",".join(missing))
        failing_seeds = [r.seed for r in results if not r.ok]
        print("failing_seed_count=" + str(len(failing_seeds)))
        if failing_seeds:
            print("failing_seeds_head=" + ",".join(str(s) for s in failing_seeds[:20]))
        if args.failures_out is not None:
            print(f"failures_file={args.failures_out}")
        # #246: a fuzz run with failures must fail loudly; returning 0
        # unconditionally would make any future gate wiring meaningless.
        return 1 if failed or missing else 0
    finally:
        shutil.rmtree(stubs, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
