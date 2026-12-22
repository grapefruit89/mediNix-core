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

mkdir -p "$TMP/wrapper"
cat > "$TMP/wrapper/flake.nix" <<'NIX'
{
  description = "contract fixture";
  inputs = {
    mediNix-core.url = "path:@REPO@";
    nixpkgs.follows = "mediNix-core/nixpkgs";
  };
  outputs = { self, nixpkgs, mediNix-core, ... }:
    let
      lib = nixpkgs.lib;
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      base = {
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
        fileSystems."/" = {
          device = "none";
          fsType = "tmpfs";
        };
      };
      mkCfg = extra: lib.nixosSystem {
        system = "x86_64-linux";
        modules = [ mediNix-core.nixosModules.default base extra ];
      };
      cfg = (mkCfg { }).config;
      cfgMissingSecret = (mkCfg ({ ... }: {
        networking.wireless.secretsFile = "/nonexistent/medinix-wireless.env";
      })).config;
      cfgStatic = (mkCfg ({ ... }: {
        medinix.host.networkMode = "static";
        medinix.host.lanIp = "192.0.2.10";
        medinix.host.lanGateway = "192.0.2.1";
      })).config;
      recoveryOf = c:
        let
          execStart = toString c.systemd.services.medinix-wlan-recovery.serviceConfig.ExecStart;
        in
        builtins.head (lib.splitString " " execStart);
      recovery = recoveryOf cfg;
      recoveryMissingSecret = recoveryOf cfgMissingSecret;
      cfgSecret = (mkCfg ({ ... }: {
        networking.wireless.secretsFile = "@SECRET_PATH@";
      })).config;
      recoverySecret = recoveryOf cfgSecret;
      cfgCredentialSecret = (mkCfg ({ ... }: {
        networking.wireless.secretsFile = "/run/credentials/wpa_supplicant.service/wireless-env";
      })).config;
      recoveryCredentialSecret = recoveryOf cfgCredentialSecret;
      svc = cfg.systemd.services.medinix-wlan-recovery.serviceConfig;

      assertionBase = {
        medinix.role = "none";
        medinix.network.hotplug.enable = true;
        medinix.network.wlanRecovery.enable = true;
        system.stateVersion = "24.11";
        networking.hostName = "contract";
        networking.useDHCP = false;
        networking.wireless.enable = true;
        networking.wireless.networks."TestNet".pskRaw = "ext:test";
        networking.wireless.secretsFile = "@SECRET_PATH@";
        nixpkgs.config.allowUnfree = true;
        boot.loader.grub.enable = false;
        fileSystems."/" = {
          device = "none";
          fsType = "tmpfs";
        };
      };
      failed = extra:
        let
          sys = lib.nixosSystem {
            system = "x86_64-linux";
            modules = [ mediNix-core.nixosModules.default assertionBase extra ];
          };
          hits = builtins.filter
            (a: !a.assertion && lib.hasPrefix "[mediNix/network]" a.message)
            sys.config.assertions;
        in
        map (a: a.message) hits;
      assertionResult = {
        positive = failed { };
        custom_allowlist_ok = failed {
          medinix.host.allowedDhcpServers = [ "10.20.30.1" ];
        };
        networkmanager = failed ({ lib, ... }: {
          networking.networkmanager.enable = lib.mkForce true;
        });
        iwd = failed ({ lib, ... }: {
          networking.wireless.iwd.enable = lib.mkForce true;
        });
        usedhcp = failed ({ lib, ... }: {
          networking.useDHCP = lib.mkForce true;
        });
        metric_lan = failed {
          systemd.network.networks."10-lan-hotplug".dhcpV4Config.RouteMetric = lib.mkForce 700;
        };
        metric_wlan = failed {
          systemd.network.networks."20-wlan-hotplug".dhcpV4Config.RouteMetric = lib.mkForce 50;
        };
        allowlist_mismatch = failed ({ lib, ... }: {
          medinix.host.allowedDhcpServers = [ "10.20.30.1" ];
          systemd.network.networks."10-lan-hotplug".dhcpV4Config.AllowList = lib.mkForce [ "192.0.2.99" ];
        });
        missing_wifi_config = failed ({ lib, ... }: {
          networking.wireless.enable = lib.mkForce false;
        });
        missing_wifi_networks = failed ({ lib, ... }: {
          networking.wireless.enable = lib.mkForce true;
          networking.wireless.networks = lib.mkForce { };
        });
        wireless_interfaces_bad = failed ({ lib, ... }: {
          networking.wireless.interfaces = lib.mkForce [ "wlan0" ];
        });
        wireless_network_no_key = failed ({ lib, ... }: {
          networking.wireless.networks = lib.mkForce {
            "TestNet" = { };
          };
        });
        usb_wifi_link_bad = failed ({ lib, ... }: {
          systemd.network.links."10-usb-wifi" = {
            matchConfig.MACAddress = "00:11:22:33:44:55";
            linkConfig.Name = "wlan0";
          };
        });
        udev_mac_pin_bad = failed ({ lib, ... }: {
          services.udev.extraRules = lib.mkAfter ''
            ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", ATTR{address}=="00:11:22:33:44:55", RUN+="/bin/true"
          '';
        });
        no_wlan_ok = failed ({ lib, ... }: {
          networking.wireless.enable = lib.mkForce false;
          networking.wireless.networks = lib.mkForce { };
        });
        wlan_recovery_disabled_ok = failed ({ lib, ... }: {
          medinix.network.wlanRecovery.enable = lib.mkForce false;
          networking.wireless.enable = lib.mkForce false;
          networking.wireless.networks = lib.mkForce { };
        });
        static_lan_ok = failed {
          medinix.host.networkMode = "static";
          medinix.host.lanIp = "192.0.2.10";
          medinix.host.lanGateway = "192.0.2.1";
        };
        static_lan_metric_bad = failed {
          medinix.host.networkMode = "static";
          medinix.host.lanIp = "192.0.2.10";
          medinix.host.lanGateway = "192.0.2.1";
          systemd.network.networks."10-lan-hotplug".routes = lib.mkForce [
            {
              Destination = "0.0.0.0/0";
              Gateway = "192.0.2.1";
              Metric = 700;
            }
          ];
        };
        static_lan_route_missing = failed {
          medinix.host.networkMode = "static";
          medinix.host.lanIp = "192.0.2.10";
          medinix.host.lanGateway = "192.0.2.1";
          systemd.network.networks."10-lan-hotplug".routes = lib.mkForce [ ];
        };
        metric_lan_v6 = failed {
          systemd.network.networks."10-lan-hotplug".ipv6AcceptRAConfig.RouteMetric = lib.mkForce 700;
        };
        dns_default_route_bad = failed {
          systemd.network.networks."20-wlan-hotplug".networkConfig.DNSDefaultRoute = lib.mkForce true;
        };
        use_dns_bad = failed ({ lib, ... }: {
          systemd.network.networks."20-wlan-hotplug".ipv6AcceptRAConfig = lib.mkForce {
            RouteMetric = 600;
            UseDNS = !false;
            UseDomains = false;
          };
        });
        send_release_bad = failed {
          systemd.network.networks."20-wlan-hotplug".dhcpV4Config.SendRelease = lib.mkForce true;
        };
        activation_policy_bad = failed {
          systemd.network.networks."20-wlan-hotplug".linkConfig.ActivationPolicy = lib.mkForce "manual";
        };
        wpa_restart_bad = failed ({ lib, ... }: {
          systemd.services.wpa_supplicant.serviceConfig.Restart = lib.mkForce "on-failure";
        });
        networkd_disabled = failed ({ lib, ... }: {
          systemd.network.enable = lib.mkForce false;
        });
        autodetect_disabled = failed ({ lib, ... }: {
          networking.wireless.autoDetectInterfaces = lib.mkForce false;
        });
        fixed_lan_name = failed ({ lib, ... }: {
          systemd.network.networks."10-lan-hotplug".matchConfig.Name = lib.mkForce "eno1";
        });
        fixed_wlan_name = failed ({ lib, ... }: {
          systemd.network.networks."20-wlan-hotplug".matchConfig.Name = lib.mkForce "wlan0";
        });
        health_single_target = failed {
          medinix.network.wlanRecovery.health.upstreamTargetsV4 = lib.mkForce [
            { host = "1.1.1.1"; port = 443; }
          ];
        };
        health_duplicate_v6 = failed {
          medinix.network.wlanRecovery.health.upstreamTargetsV6 = lib.mkForce [
            { host = "2620:fe::fe"; port = 443; }
            { host = "2620:fe::fe"; port = 853; }
          ];
        };
        health_dns_empty = failed {
          medinix.network.wlanRecovery.health.dnsProbeName = lib.mkForce "";
        };
      };
      fixture = pkgs.runCommand "wlan-recovery-contract-fixture" { } ''
        mkdir -p $out
        cp ${recovery} $out/wlan-recovery
        cp ${recoveryMissingSecret} $out/wlan-recovery-secret-missing
        cp ${recoverySecret} $out/wlan-recovery-with-secret
        cp ${recoveryCredentialSecret} $out/wlan-recovery-credential-secret
        cp ${pkgs.writeText "wlan-reset.sh" cfg.services.networkd-dispatcher.rules."wlan-reset".script} $out/wlan-reset
        cp ${pkgs.writeText "wlan-healthy.sh" cfg.services.networkd-dispatcher.rules."wlan-healthy".script} $out/wlan-healthy
        chmod +x $out/wlan-recovery $out/wlan-recovery-secret-missing $out/wlan-recovery-with-secret $out/wlan-recovery-credential-secret $out/wlan-reset $out/wlan-healthy
        cat > $out/network.json <<'EOF'
        ${builtins.toJSON {
          systemdNetworkEnable = cfg.systemd.network.enable or false;
          networkmanager = cfg.networking.networkmanager.enable or false;
          iwd = cfg.networking.wireless.iwd.enable or false;
          useDHCP = cfg.networking.useDHCP or false;
          autoDetectInterfaces = cfg.networking.wireless.autoDetectInterfaces or null;
          lanMatch = cfg.systemd.network.networks."10-lan-hotplug".matchConfig;
          wlanMatch = cfg.systemd.network.networks."20-wlan-hotplug".matchConfig;
          lanDhcp = cfg.systemd.network.networks."10-lan-hotplug".networkConfig.DHCP or null;
          wlanDhcp = cfg.systemd.network.networks."20-wlan-hotplug".networkConfig.DHCP or null;
          lanMetric = cfg.systemd.network.networks."10-lan-hotplug".dhcpV4Config.RouteMetric or null;
          wlanMetric = cfg.systemd.network.networks."20-wlan-hotplug".dhcpV4Config.RouteMetric or null;
          lanV6Metric = cfg.systemd.network.networks."10-lan-hotplug".ipv6AcceptRAConfig.RouteMetric or null;
          wlanV6Metric = cfg.systemd.network.networks."20-wlan-hotplug".ipv6AcceptRAConfig.RouteMetric or null;
          lanUseDNS = cfg.systemd.network.networks."10-lan-hotplug".dhcpV4Config.UseDNS or null;
          wlanUseDNS = cfg.systemd.network.networks."20-wlan-hotplug".dhcpV4Config.UseDNS or null;
          lanV6UseDNS = cfg.systemd.network.networks."10-lan-hotplug".ipv6AcceptRAConfig.UseDNS or null;
          wlanV6UseDNS = cfg.systemd.network.networks."20-wlan-hotplug".ipv6AcceptRAConfig.UseDNS or null;
          lanDNSDefaultRoute = cfg.systemd.network.networks."10-lan-hotplug".networkConfig.DNSDefaultRoute or null;
          wlanDNSDefaultRoute = cfg.systemd.network.networks."20-wlan-hotplug".networkConfig.DNSDefaultRoute or null;
          lanSendRelease = cfg.systemd.network.networks."10-lan-hotplug".dhcpV4Config.SendRelease or null;
          wlanSendRelease = cfg.systemd.network.networks."20-wlan-hotplug".dhcpV4Config.SendRelease or null;
          lanActivationPolicy = cfg.systemd.network.networks."10-lan-hotplug".linkConfig.ActivationPolicy or null;
          wlanActivationPolicy = cfg.systemd.network.networks."20-wlan-hotplug".linkConfig.ActivationPolicy or null;
          lanRequiredForOnline = cfg.systemd.network.networks."10-lan-hotplug".linkConfig.RequiredForOnline or null;
          wlanRequiredForOnline = cfg.systemd.network.networks."20-wlan-hotplug".linkConfig.RequiredForOnline or null;
          lanIPv6AcceptRA = cfg.systemd.network.networks."10-lan-hotplug".networkConfig.IPv6AcceptRA or null;
          wlanIPv6AcceptRA = cfg.systemd.network.networks."20-wlan-hotplug".networkConfig.IPv6AcceptRA or null;
          lanAllowList = cfg.systemd.network.networks."10-lan-hotplug".dhcpV4Config.AllowList or [ ];
          wlanAllowList = cfg.systemd.network.networks."20-wlan-hotplug".dhcpV4Config.AllowList or [ ];
          allowedDhcpServers = cfg.medinix.host.allowedDhcpServers or [ ];
          dispatcherEnable = cfg.services.networkd-dispatcher.enable or false;
          dispatcherRules = builtins.mapAttrs (_n: r: {
            onState = r.onState or [ ];
            hasScript = (r.script or "") != "";
          }) cfg.services.networkd-dispatcher.rules;
          recoveryService = builtins.hasAttr "medinix-wlan-recovery" cfg.systemd.services;
          recoveryTimerPresent = builtins.hasAttr "medinix-wlan-recovery" cfg.systemd.timers;
          recoveryType = cfg.systemd.services.medinix-wlan-recovery.serviceConfig.Type or "";
          recoveryWatch = lib.hasInfix "--watch" (toString cfg.systemd.services.medinix-wlan-recovery.serviceConfig.ExecStart);
          wpaServiceRestart = cfg.systemd.services.wpa_supplicant.serviceConfig.Restart or "";
          wpaStartLimitIntervalSec = cfg.systemd.services.wpa_supplicant.unitConfig.StartLimitIntervalSec or null;
          wpaRuntimeDirectoryPreserve = cfg.systemd.services.wpa_supplicant.serviceConfig.RuntimeDirectoryPreserve or "";
          healthEnable = cfg.medinix.network.wlanRecovery.health.enable or false;
          healthUpstreamV4 = map (t: { host = t.host; port = t.port; }) (cfg.medinix.network.wlanRecovery.health.upstreamTargetsV4 or [ ]);
          healthUpstreamV6 = map (t: { host = t.host; port = t.port; }) (cfg.medinix.network.wlanRecovery.health.upstreamTargetsV6 or [ ]);
          healthTimeoutSec = cfg.medinix.network.wlanRecovery.health.timeoutSec or null;
          healthFailThreshold = cfg.medinix.network.wlanRecovery.health.failThreshold or null;
          healthSuccessThreshold = cfg.medinix.network.wlanRecovery.health.successThreshold or null;
          healthCooldownSec = cfg.medinix.network.wlanRecovery.health.cooldownSec or null;
          healthDnsProbeName = cfg.medinix.network.wlanRecovery.health.dnsProbeName or "";
        }}
        EOF
        cat > $out/network-static.json <<'EOF'
        ${builtins.toJSON {
          lanNetworkConfig = cfgStatic.systemd.network.networks."10-lan-hotplug".networkConfig;
          lanRoutes = cfgStatic.systemd.network.networks."10-lan-hotplug".routes or [ ];
          lanV6Metric = cfgStatic.systemd.network.networks."10-lan-hotplug".ipv6AcceptRAConfig.RouteMetric or null;
          lanDhcp = cfgStatic.systemd.network.networks."10-lan-hotplug".networkConfig.DHCP or null;
        }}
        EOF
        cat > $out/udev-rules <<'EOF'
        ${cfg.services.udev.extraRules}
        EOF
        cat > $out/resume-commands <<'EOF'
        ${cfg.powerManagement.resumeCommands}
        EOF
        cat > $out/service-security <<'EOF'
        caps=${builtins.concatStringsSep "," (svc.CapabilityBoundingSet or [ ])}
        protect=${toString (svc.ProtectSystem or "")}
        readwrite=${builtins.concatStringsSep "," (svc.ReadWritePaths or [ ])}
        nonewpriv=${if svc.NoNewPrivileges or false then "true" else "false"}
        EOF
        cp ${pkgs.writeText "assertions.json" (builtins.toJSON assertionResult)} $out/assertions.json
      '';
    in
    {
      packages.x86_64-linux.fixture = fixture;
    };
}
NIX
sed -i -e "s|@REPO@|$REPO_ROOT|g" -e "s|@SECRET_PATH@|$TMP/secret.env|g" "$TMP/wrapper/flake.nix"
FIX="$(nix build --no-link --print-out-paths "path:$TMP/wrapper#packages.x86_64-linux.fixture")"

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
for f in wlan-recovery wlan-recovery-secret-missing wlan-recovery-credential-secret wlan-reset wlan-healthy; do
  if sh -n "$FIX/$f"; then ok "syntax $f"; else bad "syntax $f"; fi
done

if grep -q '^caps=CAP_NET_ADMIN,CAP_DAC_OVERRIDE$' "$FIX/service-security" \
  && grep -q '^protect=strict$' "$FIX/service-security" \
  && grep -q '^readwrite=/run$' "$FIX/service-security" \
  && grep -q '^nonewpriv=true$' "$FIX/service-security"; then
  ok "Recovery-Dienst: schmale Faehigkeiten und Sandbox"
else
  bad "Recovery-Dienst: Faehigkeiten/Sandbox unerwartet: $(tr '\n' ' ' < "$FIX/service-security")"
fi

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
if grep -q 'power_save off' "$FIX/udev-rules" \
  && grep -q 'ip link set %k up' "$FIX/udev-rules"; then
  ok "udev-Regel setzt Power-Save aus und Link-Up bei WLAN-Hotplug"
else
  bad "udev-Regel ohne Power-Save/Link-Up"
fi
if grep -q 'restart wpa_supplicant.service' "$FIX/udev-rules"; then
  ok "udev-Regel startet wpa_supplicant bei WLAN-Hotplug neu"
else
  bad "udev-Regel ohne wpa_supplicant-Neustart"
fi
if grep -q '/sys/class/net/wl\*' "$FIX/resume-commands"; then
  bad "Resume-Schleife nutzt Interface-Namenspraefix"
else
  ok "Resume-Schleife nutzt Sysfs-Erkennung"
fi
if grep -q '/sys/class/net/\*' "$FIX/resume-commands" \
  && grep -q 'power_save off' "$FIX/resume-commands" \
  && grep -q 'bssid_ignore clear' "$FIX/resume-commands" \
  && grep -q 'reassociate' "$FIX/resume-commands" \
  && grep -q 'phy80211' "$FIX/resume-commands"; then
  ok "Resume-Pfad erkennt Wireless dynamisch und reassoziiert"
else
  bad "Resume-Pfad erkennt Wireless nicht dynamisch oder reassoziiert nicht"
fi
if grep -Eq 'wlan0|eno1|rtl8xxxu|0bda:8179|a8:42:a1|1-8\.4|s740|q958' \
  "$FIX/wlan-recovery" "$FIX/wlan-recovery-secret-missing" "$FIX/wlan-recovery-with-secret" "$FIX/wlan-recovery-credential-secret" \
  "$FIX/wlan-reset" "$FIX/wlan-healthy" "$FIX/udev-rules" "$FIX/resume-commands"; then
  bad "generierte Netzwerkartefakte enthalten feste Host-/Hardware-Kennungen"
else
  ok "generierte Netzwerkartefakte sind host-/hardwareunabhaengig"
fi
if grep -Eq 'wlan0|eno1|rtl8xxxu|0bda:8179|a8:42:a1|1-8\.4|s740|q958|KERNEL=="wl' \
  "$REPO_ROOT/5-medinix-core/50-foundation/500-host-baseline.nix"; then
  bad "generischer Netzwerk-Core enthaelt feste Host-/Hardware-Kennungen"
else
  ok "generischer Netzwerk-Core enthaelt keine festen Host-/Hardware-Kennungen"
fi
recovery_services="$(grep -R -l --include='*.nix' 'systemd\.services\.medinix-wlan-recovery' "$REPO_ROOT/5-medinix-core" 2>/dev/null | wc -l | tr -d '[:space:]' || true)"
recovery_timers="$(grep -R -l --include='*.nix' 'systemd\.timers\.medinix-wlan-recovery[[:space:]]*=' "$REPO_ROOT/5-medinix-core" 2>/dev/null | wc -l | tr -d '[:space:]' || true)"
if [ "$recovery_services" = "1" ] && [ "$recovery_timers" = "0" ]; then
  ok "genau eine Recovery-Dienst-Definition und kein periodischer Timer im Core"
else
  bad "konkurrierende/fehlende Recovery-Dienstdefinition oder periodischer Timer (services=$recovery_services timers=$recovery_timers)"
fi
if python3 - "$FIX/network.json" > "$TMP/network-results.txt" <<'PYEOF'
import json, sys
n = json.load(open(sys.argv[1]))
checks = [
    ("Netz-Konfig: systemd-networkd aktiv, kein konkurrierender Manager", n["systemdNetworkEnable"] and not n["networkmanager"] and not n["iwd"] and not n["useDHCP"]),
    ("Ethernet-Hotplug generisch: Type=ether, Kind=!*, DHCP, kein Name", n["lanMatch"].get("Type") == "ether" and n["lanMatch"].get("Kind") == "!*" and "Name" not in n["lanMatch"] and n["lanDhcp"] == "yes"),
    ("WLAN-Hotplug generisch: Type=wlan, DHCP, kein Name", n["wlanMatch"].get("Type") == "wlan" and "Name" not in n["wlanMatch"] and n["wlanDhcp"] == "yes"),
    ("Prioritaet IPv4: Ethernet-Metrik < WLAN-Fallback-Metrik", isinstance(n["lanMetric"], int) and isinstance(n["wlanMetric"], int) and 0 < n["lanMetric"] < n["wlanMetric"]),
    ("Prioritaet IPv6-RA: Ethernet-Metrik < WLAN-Fallback-Metrik", isinstance(n["lanV6Metric"], int) and isinstance(n["wlanV6Metric"], int) and 0 < n["lanV6Metric"] < n["wlanV6Metric"]),
    ("DNS: kein DHCP/RA-DNS und DNSDefaultRoute=false", n["lanUseDNS"] is False and n["wlanUseDNS"] is False and n["lanV6UseDNS"] is False and n["wlanV6UseDNS"] is False and n["lanDNSDefaultRoute"] is False and n["wlanDNSDefaultRoute"] is False),
    ("DHCP: Lease wird bei Link-Flap nicht freigegeben (SendRelease=false)", n["lanSendRelease"] is False and n["wlanSendRelease"] is False),
    ("Link-Autonomie: ActivationPolicy=up und RequiredForOnline=no", n["lanActivationPolicy"] == "up" and n["wlanActivationPolicy"] == "up" and n["lanRequiredForOnline"] == "no" and n["wlanRequiredForOnline"] == "no"),
    ("DHCP-Allowlist bleibt auf LAN und WLAN erhalten", n["lanAllowList"] == n["allowedDhcpServers"] and n["wlanAllowList"] == n["allowedDhcpServers"]),
    ("WLAN-Autoerkennung aktiv", n["autoDetectInterfaces"] is True),
    ("Recovery-Komponenten aktiv, eventbasiert und ohne Dauertimer", n["dispatcherEnable"] and n["recoveryService"] and not n["recoveryTimerPresent"] and n["recoveryType"] == "simple" and n["recoveryWatch"] and n["wpaServiceRestart"] == "always" and n["wpaStartLimitIntervalSec"] == 0 and n["wpaRuntimeDirectoryPreserve"] == "yes"),
    ("Dispatcher-Regeln wlan-reset/wlan-healthy vollstaendig", bool(n["dispatcherRules"].get("wlan-reset", {}).get("hasScript")) and bool(n["dispatcherRules"].get("wlan-healthy", {}).get("hasScript")) and all(s in n["dispatcherRules"]["wlan-reset"]["onState"] for s in ("no-carrier", "off", "dormant")) and all(s in n["dispatcherRules"]["wlan-healthy"]["onState"] for s in ("routable", "configured"))),
    ("Health-Ziele: mindestens zwei unabhaengige TCP-Ziele je IPv4/IPv6", n["healthEnable"] is True and isinstance(n["healthUpstreamV4"], list) and len(n["healthUpstreamV4"]) >= 2 and len({t["host"] for t in n["healthUpstreamV4"]}) == len(n["healthUpstreamV4"]) and all(t["host"] and t["port"] > 0 for t in n["healthUpstreamV4"]) and isinstance(n["healthUpstreamV6"], list) and len(n["healthUpstreamV6"]) >= 2 and len({t["host"] for t in n["healthUpstreamV6"]}) == len(n["healthUpstreamV6"]) and all(t["host"] and t["port"] > 0 for t in n["healthUpstreamV6"])),
    ("Health-Hysterese: Schwellen >=2, Timeout/Cooldown/DNS-Name gesetzt", isinstance(n["healthTimeoutSec"], int) and 1 <= n["healthTimeoutSec"] <= 10 and isinstance(n["healthFailThreshold"], int) and n["healthFailThreshold"] >= 2 and isinstance(n["healthSuccessThreshold"], int) and n["healthSuccessThreshold"] >= 2 and isinstance(n["healthCooldownSec"], int) and n["healthCooldownSec"] > 0 and bool(n["healthDnsProbeName"])),
]
for name, ok in checks:
    print(("PASS" if ok else "FAIL") + "\t" + name)
PYEOF
then
  while IFS=$'\t' read -r status name; do
    if [ "$status" = "PASS" ]; then ok "$name"; else bad "$name"; fi
  done < "$TMP/network-results.txt"
else
  bad "Netz-Konfigurationsauswertung fehlgeschlagen"
fi
if python3 - "$FIX/network-static.json" > "$TMP/network-static-results.txt" <<'PYEOF'
import json, sys
s = json.load(open(sys.argv[1]))
routes = s.get("lanRoutes") or []
metrics = [r.get("Metric") for r in routes if r.get("Destination") == "0.0.0.0/0"]
checks = [
    ("Statisches LAN: Default-Route explizit mit Metrik 100", metrics == [100]),
    ("Statisches LAN: kein Gateway-Duplikat im networkConfig", "Gateway" not in s.get("lanNetworkConfig", {})),
    ("Statisches LAN: kein DHCP aktiv", s.get("lanDhcp") is None),
    ("Statisches LAN: IPv6-RA-Metrik 100 gesetzt", s.get("lanV6Metric") == 100),
]
for name, ok in checks:
    print(("PASS" if ok else "FAIL") + "\t" + name)
PYEOF
then
  while IFS=$'\t' read -r status name; do
    if [ "$status" = "PASS" ]; then ok "$name"; else bad "$name"; fi
  done < "$TMP/network-static-results.txt"
else
  bad "Statische LAN-Konfigurationsauswertung fehlgeschlagen"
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
  if [ -n "${FAKE_WPA_STATUS_RAW:-}" ]; then printf '%s\n' "$FAKE_WPA_STATUS_RAW"; exit 0; fi
  if [ -n "${FAKE_WPA_FILE:-}" ] && [ -f "$FAKE_WPA_FILE" ]; then cat "$FAKE_WPA_FILE"; else echo "wpa_state=${FAKE_WPA_STATE:-DISCONNECTED}"; fi
elif [ "$last" = "list_networks" ]; then
  networks="${FAKE_WPA_NETWORKS-0 TestNet any}"
  [ -n "$networks" ] || exit 0
  echo "network id / ssid / bssid / flags"
  printf '%s\n' "$networks"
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
case "$*" in
  *"is-active"*)
    if [ "${FAKE_WPA_SERVICE_ACTIVE:-1}" = "0" ]; then exit 3; fi
    ;;
esac
exit 0
SH
cat > "$STUBS/udevadm" <<'SH'
#!/bin/sh
echo "udevadm $*" >> "$STUB_LOG"
if [ -n "${FAKE_UDEV_HOOK:-}" ] && [ -x "$FAKE_UDEV_HOOK" ]; then "$FAKE_UDEV_HOOK" "$@"; fi
exit 0
SH
cat > "$STUBS/journalctl" <<'SH'
#!/bin/sh
echo "journalctl $*" >> "$STUB_LOG"
if [ -n "${FAKE_WPA_JOURNAL:-}" ]; then printf '%s\n' "$FAKE_WPA_JOURNAL"; fi
exit 0
SH
cat > "$STUBS/date" <<'SH'
#!/bin/sh
if [ -n "${FAKE_DATE_FILE:-}" ] && [ -f "$FAKE_DATE_FILE" ]; then cat "$FAKE_DATE_FILE"; else echo "${FAKE_NOW:-1700000000}"; fi
SH
chmod +x "$STUBS"/*

export MEDINIX_EXTRA_PATH="$STUBS"
export MEDINIX_SYSTEMCTL="$STUBS/systemctl"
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
echo "SCANNING 1" > "$RUN/wlan-recovery/wlan0.transient"
echo 1 > "$RUN/wlan-recovery/eno1.count"
if env -u IFACE "$FIX/wlan-healthy" wlan0; then ok "healthy mit Argument"; else bad "healthy mit Argument"; fi
if [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && [ ! -e "$RUN/wlan-recovery/wlan0.last" ] && [ ! -e "$RUN/wlan-recovery/wlan0.transient" ] && grep -q 'iw dev wlan0 set power_save off' "$LOG"; then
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
if grep -q 'bssid_ignore clear' "$LOG" && grep -q 'reassociate' "$LOG"; then
  ok "Stufe 1 reconnectet nach Beacon-Loss (bssid_ignore clear + reassociate)"
else
  bad "Stufe 1 Reconnect-Kommando fehlt"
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
if MEDINIX_WATCH_INTERVAL_SEC=0 "$FIX/wlan-recovery" --watch && [ ! -s "$LOG" ]; then
  ok "Watch-Sweep ohne WLAN-Adapter beendet sich sofort"
else
  bad "Watch-Sweep ohne WLAN-Adapter fehlerhaft"
fi

# 6b) Preflight-Diagnose: Eskalation unterdruecken, Recovery aber nicht blockieren
reset_case
mkdir -p "$RUN/wlan-recovery" "$SYS/class/net/wlan0/wireless"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo 50000 > "$NOW"
FAKE_WPA_NETWORKS="" "$FIX/wlan-recovery" wlan0 > "$TMP/noconf.out" 2>&1
if grep -q 'no configured WLAN network' "$TMP/noconf.out" \
  && grep -q 'attempt=3 stage=1' "$TMP/noconf.out" \
  && ! grep -Eq 'ip link set wlan0 down|stage3' "$TMP/noconf.out"; then
  ok "Keine WLAN-Konfiguration: klare Meldung, Stufe 1 bleibt, keine Eskalation"
else
  bad "Keine WLAN-Konfiguration nicht sauber behandelt"
fi

reset_case
mkdir -p "$RUN/wlan-recovery"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo 51000 > "$NOW"
FAKE_WPA_JOURNAL="wlan0: WPA: 4-Way Handshake failed - pre-shared key may be incorrect" "$FIX/wlan-recovery" wlan0 > "$TMP/authfail.out" 2>&1
if grep -q 'WLAN authentication failed' "$TMP/authfail.out" \
  && grep -q 'reason=auth-failed' "$TMP/authfail.out" \
  && ! grep -Eq 'ip link set wlan0 down|stage3' "$TMP/authfail.out"; then
  ok "Falsches Passwort: klare Diagnose, kein USB-Reset"
else
  bad "Authentifizierungsfehler nicht sauber behandelt"
fi

reset_case
mkdir -p "$RUN/wlan-recovery"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo 52000 > "$NOW"
"$FIX/wlan-recovery-secret-missing" wlan0 > "$TMP/secretmiss.out" 2>&1
if grep -q 'secret file missing or unreadable' "$TMP/secretmiss.out" \
  && grep -q 'reason=secret-missing' "$TMP/secretmiss.out" \
  && ! grep -Eq 'ip link set wlan0 down|stage3' "$TMP/secretmiss.out"; then
  ok "Fehlende Secret-Datei: klare Diagnose, kein USB-Reset"
else
  bad "Fehlende Secret-Datei nicht sauber behandelt"
fi

reset_case
mkdir -p "$RUN/wlan-recovery" "$SYS/class/net/wlan0/wireless"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo 52500 > "$NOW"
"$FIX/wlan-recovery-credential-secret" wlan0 > "$TMP/credsecret.out" 2>&1
if grep -q 'attempt=3 stage=3' "$TMP/credsecret.out" \
  && ! grep -q 'secret-missing' "$TMP/credsecret.out" \
  && grep -q 'reason=ap-unreachable' "$TMP/credsecret.out"; then
  ok "Credential-Mount der Ziel-Unit: kein falsches secret-missing, Eskalation bleibt aktiv"
else
  bad "Credential-Mount der Ziel-Unit wird faelschlich als fehlend gewertet"
fi

reset_case
mkdir -p "$RUN/wlan-recovery"
echo 53000 > "$NOW"
FAKE_WPA_SERVICE_ACTIVE=0 "$FIX/wlan-recovery" wlan0 > "$TMP/suppinactive.out" 2>&1
if grep -q 'configuration/supplicant unavailable' "$TMP/suppinactive.out" \
  && grep -q 'supplicant inactive; starting wpa_supplicant' "$TMP/suppinactive.out" \
  && grep -q 'systemctl start wpa_supplicant.service' "$LOG" \
  && [ ! -e "$RUN/wlan-recovery/wlan0.count" ] \
  && ! grep -q 'attempt-action' "$TMP/suppinactive.out"; then
  ok "Supplicant inaktiv: verstaendliche Meldung und Startversuch, kein Zustandsverbrauch"
else
  bad "Supplicant inaktiv nicht sauber behandelt"
fi

reset_case
mkdir -p "$RUN/wlan-recovery"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo 54000 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/apdown.out" 2>&1
if grep -q 'attempt=3 stage=3' "$TMP/apdown.out" \
  && grep -q 'stage3 skipped: no sysfs device' "$TMP/apdown.out"; then
  ok "AP nicht erreichbar: normale Eskalation nicht durch Preflight blockiert"
else
  bad "AP-nicht-erreichbar-Pfad blockiert"
fi

# 7) Gesunder Zustand loescht Recovery-Zustand
reset_case
mkdir -p "$SYS/class/net/wlan0/wireless"
mkdir -p "$RUN/wlan-recovery"
echo 123 > "$RUN/wlan-recovery/wlan0.count"
echo 456 > "$RUN/wlan-recovery/wlan0.last"
echo "ASSOCIATING 1" > "$RUN/wlan-recovery/wlan0.transient"
FAKE_WPA_STATE=COMPLETED "$FIX/wlan-recovery" wlan0 > "$TMP/healthy.out" 2>&1
if [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && [ ! -e "$RUN/wlan-recovery/wlan0.last" ] && [ ! -e "$RUN/wlan-recovery/wlan0.transient" ] && ! grep -q 'ip link' "$LOG"; then
  ok "Gesunde Verbindung beendet Recovery und loescht Zustand"
else
  bad "Gesunde Verbindung laesst Zustand stehen oder greift ein"
fi

# 7b) Zwischenzustand SCANNING: 45-s-Grace, danach Eskalation ueber bestehenden Pfad
reset_case
mkdir -p "$SYS/class/net/wlan0/wireless"
echo 60000 > "$NOW"
FAKE_WPA_STATE=SCANNING "$FIX/wlan-recovery" wlan0 > "$TMP/transient1.out" 2>&1
if [ -f "$RUN/wlan-recovery/wlan0.transient" ] && [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && ! grep -q 'attempt-action' "$TMP/transient1.out"; then
  ok "SCANNING startet 45-s-Grace ohne Aktion"
else
  bad "SCANNING Grace nicht gestartet"
fi
echo 60030 > "$NOW"
FAKE_WPA_STATE=SCANNING "$FIX/wlan-recovery" wlan0 > "$TMP/transient2.out" 2>&1
if [ ! -e "$RUN/wlan-recovery/wlan0.count" ] && ! grep -q 'attempt-action' "$TMP/transient2.out"; then
  ok "SCANNING innerhalb Grace ohne Aktion"
else
  bad "SCANNING Grace zu kurz"
fi
echo 60046 > "$NOW"
FAKE_WPA_STATE=SCANNING "$FIX/wlan-recovery" wlan0 > "$TMP/transient3.out" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count" 2>/dev/null || true)" = "1" ] \
  && grep -q 'attempt=1 stage=1' "$TMP/transient3.out" \
  && grep -q 'reassociate' "$LOG"; then
  ok "Haengendes SCANNING eskaliert nach Grace"
else
  bad "Haengendes SCANNING nicht eskaliert"
fi

# 8) Nix-Eval-Assertions: positive und negative Invarianten
if python3 - "$FIX/assertions.json" > "$TMP/assertion-results.txt" <<'PYEOF'
import json, sys
d = json.load(open(sys.argv[1]))
checks = [
    ("Assertion positiv: Standardkonfiguration", not d["positive"], d["positive"]),
    ("Assertion positiv: eigene DHCP-Allowlist erhalten", not d["custom_allowlist_ok"], d["custom_allowlist_ok"]),
    ("Assertion negativ: WLAN-Recovery ohne WLAN-Konfiguration", bool(d["no_wlan_ok"]) and any("WLAN-Recovery verlangt" in m for m in d["no_wlan_ok"]), d["no_wlan_ok"]),
    ("Assertion positiv: explizite Ausnahme wlanRecovery aus gueltig", not d["wlan_recovery_disabled_ok"], d["wlan_recovery_disabled_ok"]),
    ("Assertion positiv: statisches LAN mit WLAN gueltig", not d["static_lan_ok"], d["static_lan_ok"]),
    ("Assertion negativ: NetworkManager-Konflikt", bool(d["networkmanager"]) and any("NetworkManager" in m for m in d["networkmanager"]), d["networkmanager"]),
    ("Assertion negativ: iwd-Konflikt", bool(d["iwd"]) and any("iwd" in m for m in d["iwd"]), d["iwd"]),
    ("Assertion negativ: useDHCP-Konflikt", bool(d["usedhcp"]) and any("useDHCP" in m for m in d["usedhcp"]), d["usedhcp"]),
    ("Assertion negativ: Ethernet-Metrik nicht bevorzugt", bool(d["metric_lan"]) and any("bevorzugt" in m for m in d["metric_lan"]), d["metric_lan"]),
    ("Assertion negativ: WLAN-Metrik nicht Fallback", bool(d["metric_wlan"]) and any("bevorzugt" in m for m in d["metric_wlan"]), d["metric_wlan"]),
    ("Assertion negativ: statische LAN-Metrik nicht bevorzugt", bool(d["static_lan_metric_bad"]) and any("bevorzugt" in m for m in d["static_lan_metric_bad"]), d["static_lan_metric_bad"]),
    ("Assertion negativ: statische Default-Route fehlt", bool(d["static_lan_route_missing"]) and any("bevorzugt" in m for m in d["static_lan_route_missing"]), d["static_lan_route_missing"]),
    ("Assertion negativ: IPv6-RA-Metrik nicht bevorzugt", bool(d["metric_lan_v6"]) and any("IPv6-Router-Advertisement" in m for m in d["metric_lan_v6"]), d["metric_lan_v6"]),
    ("Assertion negativ: DNSDefaultRoute aktiv", bool(d["dns_default_route_bad"]) and any("DNSDefaultRoute" in m for m in d["dns_default_route_bad"]), d["dns_default_route_bad"]),
    ("Assertion negativ: DHCP/RA UseDNS aktiv", bool(d["use_dns_bad"]) and any("UseDNS" in m for m in d["use_dns_bad"]), d["use_dns_bad"]),
    ("Assertion negativ: DHCP-SendRelease aktiv", bool(d["send_release_bad"]) and any("SendRelease" in m for m in d["send_release_bad"]), d["send_release_bad"]),
    ("Assertion negativ: Link-ActivationPolicy nicht autonom", bool(d["activation_policy_bad"]) and any("ActivationPolicy" in m for m in d["activation_policy_bad"]), d["activation_policy_bad"]),
    ("Assertion negativ: wpa_supplicant nicht dauerhaft neu startend", bool(d["wpa_restart_bad"]) and any("wpa_supplicant" in m for m in d["wpa_restart_bad"]), d["wpa_restart_bad"]),
    ("Assertion negativ: DHCP-Allowlist ueberschrieben", bool(d["allowlist_mismatch"]) and any("Allowlist" in m for m in d["allowlist_mismatch"]), d["allowlist_mismatch"]),
    ("Assertion negativ: WLAN-Konfiguration fehlt", bool(d["missing_wifi_config"]) and any("WLAN-Recovery verlangt" in m for m in d["missing_wifi_config"]), d["missing_wifi_config"]),
    ("Assertion negativ: WLAN-Netze leer", bool(d["missing_wifi_networks"]) and any("WLAN-Recovery verlangt" in m for m in d["missing_wifi_networks"]), d["missing_wifi_networks"]),
    ("Assertion negativ: feste WLAN-Interface-Liste", bool(d["wireless_interfaces_bad"]) and any("feste Interface-Listen" in m for m in d["wireless_interfaces_bad"]), d["wireless_interfaces_bad"]),
    ("Assertion negativ: WLAN-Profil ohne Schluessel", bool(d["wireless_network_no_key"]) and any("Jedes WLAN-Profil" in m for m in d["wireless_network_no_key"]), d["wireless_network_no_key"]),
    ("Assertion negativ: 10-usb-wifi-Link", bool(d["usb_wifi_link_bad"]) and any("10-usb-wifi" in m for m in d["usb_wifi_link_bad"]), d["usb_wifi_link_bad"]),
    ("Assertion negativ: udev-MAC-Pin", bool(d["udev_mac_pin_bad"]) and any("generisch ueber DEVTYPE==wlan" in m for m in d["udev_mac_pin_bad"]), d["udev_mac_pin_bad"]),
    ("Assertion negativ: systemd-networkd deaktiviert", bool(d["networkd_disabled"]) and any("systemd-networkd" in m for m in d["networkd_disabled"]), d["networkd_disabled"]),
    ("Assertion negativ: WLAN-Autoerkennung deaktiviert", bool(d["autodetect_disabled"]) and any("autoDetectInterfaces" in m for m in d["autodetect_disabled"]), d["autodetect_disabled"]),
    ("Assertion negativ: fester LAN-Interfacename", bool(d["fixed_lan_name"]) and any("Schnittstellenbezeichnung" in m for m in d["fixed_lan_name"]), d["fixed_lan_name"]),
    ("Assertion negativ: fester WLAN-Interfacename", bool(d["fixed_wlan_name"]) and any("Schnittstellenbezeichnung" in m for m in d["fixed_wlan_name"]), d["fixed_wlan_name"]),
    ("Assertion negativ: Health nur ein IPv4-Ziel", bool(d["health_single_target"]) and any("Health-Probe" in m for m in d["health_single_target"]), d["health_single_target"]),
    ("Assertion negativ: Health doppelte IPv6-Ziele", bool(d["health_duplicate_v6"]) and any("Health-Probe" in m for m in d["health_duplicate_v6"]), d["health_duplicate_v6"]),
    ("Assertion negativ: Health leerer DNS-Diagnosename", bool(d["health_dns_empty"]) and any("Health-Probe" in m for m in d["health_dns_empty"]), d["health_dns_empty"]),
]
for name, ok, detail in checks:
    print(("PASS" if ok else "FAIL") + "\t" + name + ("" if ok else " -> " + str(detail)))
PYEOF
then
  while IFS=$'\t' read -r status name; do
    if [ "$status" = "PASS" ]; then ok "$name"; else bad "$name"; fi
  done < "$TMP/assertion-results.txt"
else
  bad "Assertions-Auswertung fehlgeschlagen"
fi

# 9) Keine Geheimnis-Ausgabe im Recovery-Skript
if grep -Eq 'cat[^#]*SECRETS_FILE|echo[^#]*SECRETS_FILE|printenv' \
  "$FIX/wlan-recovery" "$FIX/wlan-recovery-secret-missing" "$FIX/wlan-recovery-with-secret" "$FIX/wlan-recovery-credential-secret"; then
  bad "Recovery-Skript koennte Secrets ausgeben"
else
  ok "Recovery-Skript prueft Secrets nur auf Lesbarkeit, ohne Ausgabe"
fi

# 10) Zusaetzliche Vertragstests: Backoff-Deckel, Diagnose, Secret-Sentinel
reset_case
mkdir -p "$RUN/wlan-recovery"
echo 6 > "$RUN/wlan-recovery/wlan0.count"
echo 1000 > "$RUN/wlan-recovery/wlan0.last"
echo 1599 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/cap-wait.out" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "6" ] && ! grep -q 'attempt-action' "$TMP/cap-wait.out"; then
  ok "Backoff-Deckel 600 s blockt zu frueh"
else
  bad "Backoff-Deckel 600 s nicht wirksam"
fi
echo 1600 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/cap-run.out" 2>&1
if [ "$(cat "$RUN/wlan-recovery/wlan0.count")" = "7" ] && grep -q 'attempt=7 stage=1' "$TMP/cap-run.out"; then
  ok "Nach 600-s-Deckel greift Recovery wieder"
else
  bad "Recovery nach 600-s-Deckel fehlerhaft"
fi

reset_case
mkdir -p "$SYS/class/net/wlan0/wireless"
echo 53500 > "$NOW"
FAKE_WPA_STATUS_RAW="no status available" "$FIX/wlan-recovery" wlan0 > "$TMP/suppunresp.out" 2>&1
if grep -q 'diagnosis=supplicant-unresponsive' "$TMP/suppunresp.out" \
  && grep -q 'attempt=1 stage=1' "$TMP/suppunresp.out" \
  && grep -q 'reason=supplicant-unresponsive' "$TMP/suppunresp.out" \
  && grep -q 'restarting wpa_supplicant' "$TMP/suppunresp.out" \
  && grep -q 'systemctl restart wpa_supplicant.service' "$LOG" \
  && ! grep -Eq 'ip link set wlan0 down|stage3' "$TMP/suppunresp.out"; then
  ok "Supplicant antwortet nicht: eindeutige Diagnose, Stufe 1, kein USB-Reset"
else
  bad "Supplicant-unresponsive nicht sauber behandelt"
fi

reset_case
mkdir -p "$SYS/class/net/wlan0/wireless"
echo 53600 > "$NOW"
FAKE_WPA_JOURNAL="wlan0: WPA: 4-Way Handshake failed - pre-shared key may be incorrect" "$FIX/wlan-recovery" wlan0 > "$TMP/authsupp.out" 2>&1
if grep -q 'WLAN authentication failed' "$TMP/authsupp.out" \
  && grep -q 'attempt=1 stage=1' "$TMP/authsupp.out" \
  && grep -q 'reason=auth-failed' "$TMP/authsupp.out" \
  && grep -q 'reassociate' "$LOG" \
  && ! grep -Eq 'ip link set wlan0 down|udevadm settle|stage3' "$TMP/authsupp.out"; then
  ok "Auth-Fehler: Diagnose gewinnt, Stufe 1, kein Link-/USB-Reset"
else
  bad "Auth-Fehler nicht vor Eskalation geschuetzt"
fi

reset_case
mkdir -p "$SYS/class/net/wlan0/wireless"
echo 53700 > "$NOW"
FAKE_WPA_STATUS_RAW="no status available" \
  FAKE_WPA_JOURNAL="wlan0: WPA: 4-Way Handshake failed - pre-shared key may be incorrect" \
  "$FIX/wlan-recovery" wlan0 > "$TMP/authsupp2.out" 2>&1
if grep -q 'WLAN authentication failed' "$TMP/authsupp2.out" \
  && grep -q 'attempt=1 stage=1' "$TMP/authsupp2.out" \
  && grep -q 'reason=auth-failed' "$TMP/authsupp2.out" \
  && grep -q 'restarting wpa_supplicant' "$TMP/authsupp2.out" \
  && ! grep -Eq 'ip link set wlan0 down|udevadm settle|stage3' "$TMP/authsupp2.out"; then
  ok "Auth-Fehler plus unresponsive: Stufe 1, kein Eskalationsreset"
else
  bad "Auth-Fehler plus unresponsive eskaliert unzulaessig"
fi

reset_case
mkdir -p "$RUN/wlan-recovery"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo "auth-failed" > "$RUN/wlan-recovery/wlan0.diag"
echo 53800 > "$NOW"
"$FIX/wlan-recovery" wlan0 > "$TMP/suppreset.out" 2>&1
if grep -q 'WLAN AP unreachable' "$TMP/suppreset.out" \
  && grep -q 'attempt=1 stage=1 cooldown=0' "$TMP/suppreset.out" \
  && ! grep -Eq 'ip link set wlan0 down|stage3' "$TMP/suppreset.out"; then
  ok "Supprimierter Altzaehler springt nicht in Stufe 2/3"
else
  bad "Supprimierter Altzaehler verfaelscht Eskalation"
fi

reset_case
mkdir -p "$RUN/wlan-recovery"
echo 1 > "$RUN/wlan-recovery/wlan0.count"
rm -rf "$SYS/class/net/wlan0"
"$FIX/wlan-recovery" wlan0 > "$TMP/devicemissing.out" 2>&1
if grep -q 'device disappeared from sysfs' "$TMP/devicemissing.out" \
  && [ "$(cat "$RUN/wlan-recovery/wlan0.diag" 2>/dev/null || true)" = "device-missing" ] \
  && ! grep -q 'attempt-action' "$TMP/devicemissing.out"; then
  ok "Geraeteverlust: Diagnose device-missing, keine Aktion"
else
  bad "Geraeteverlust nicht sauber diagnostiziert"
fi
mkdir -p "$SYS/class/net/wlan0/wireless"

SECRET_SENTINEL="contract-secret-sentinel-$$"
printf 'PSK=%s\n' "$SECRET_SENTINEL" > "$TMP/secret.env"
reset_case
mkdir -p "$RUN/wlan-recovery" "$SYS/class/net/wlan0/wireless"
echo 2 > "$RUN/wlan-recovery/wlan0.count"
echo 0 > "$RUN/wlan-recovery/wlan0.last"
echo 52500 > "$NOW"
"$FIX/wlan-recovery-with-secret" wlan0 > "$TMP/secret-readable.out" 2>&1
if ! grep -q "$SECRET_SENTINEL" "$TMP/secret-readable.out" "$LOG"; then
  ok "Lesbare Secret-Datei: kein Secret-Inhalt in Ausgabe oder Stubs"
else
  bad "Secret-Inhalt gelangte in Ausgabe oder Logs"
fi

# 10) Health-/Routing-Vertrag: interfacegebundene TCP-Probes, zwei unabhaengige
#     Ziele je IP-Familie, getrennte Gateway-/DNS-Diagnose, Routen-Reconciliation
#     und Failover/Failback mit Hysterese, Cooldown und Schutz des letzten Pfads.
if grep -q -- '--interface' "$FIX/wlan-recovery" \
  && grep -q 'UPSTREAM_V4=.*1\.1\.1\.1.*9\.9\.9\.9' "$FIX/wlan-recovery" \
  && grep -q 'UPSTREAM_V6=.*2606:4700:4700::1111.*2620:fe::fe' "$FIX/wlan-recovery" \
  && ! grep -Eq '(^|[^[:alnum:]_])ping([^[:alnum:]_]|$)|CAP_NET_RAW' "$FIX/wlan-recovery"; then
  ok "Health-Skript: zwei unabhaengige Ziele je Familie, Interface-Bindung, kein ICMP/CAP_NET_RAW"
else
  bad "Health-Skript: Interface-/Zielbindung oder ICMP-Ausschluss fehlt"
fi
if grep -q 'LAN_METRIC=100' "$FIX/wlan-recovery" \
  && grep -q 'WLAN_METRIC=600' "$FIX/wlan-recovery" \
  && grep -q 'route show default dev' "$FIX/wlan-recovery" \
  && grep -q 'neigh get' "$FIX/wlan-recovery" \
  && grep -q 'networkctl reconfigure' "$FIX/wlan-recovery" \
  && grep -q 'getent ahostsv4' "$FIX/wlan-recovery"; then
  ok "Health-Skript: Routen-/Metrik-Reconciliation, Gateway-Neighbor und getrennte DNS-Probe"
else
  bad "Health-Skript: Routing-/Gateway-/DNS-Pruefpfad unvollstaendig"
fi

HS="$TMP/hstate"
export SIM_STATE="$HS"
cat > "$STUBS/ip" <<'SH'
#!/bin/sh
echo "ip $*" >> "$STUB_LOG"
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
  link) exit 0 ;;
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
          if [ "$g" = "-" ]; then echo "default dev $if metric $m"; else echo "default via $g dev $if metric $m"; fi
        done < "$routefile"
        exit 0
        ;;
      add|replace)
        [ -n "$iface" ] && [ -n "$metric" ] || exit 2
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
SH
cat > "$STUBS/networkctl" <<'SH'
#!/bin/sh
echo "networkctl $*" >> "$STUB_LOG"
ST="$SIM_STATE"
[ "${HS_NETWORKCTL_NOOP:-0}" = "1" ] && exit 0
if [ "${1:-}" = "reconfigure" ] && [ -n "${2:-}" ]; then
  iface="$2"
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
SH
cat > "$STUBS/curl" <<'SH'
#!/bin/sh
echo "curl $*" >> "$STUB_LOG"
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
if [ -n "${HS_CURL_FAIL_MATCH:-}" ]; then
  case "$url" in *"$HS_CURL_FAIL_MATCH"*) exit 7 ;; esac
fi
fam=4
case "$url" in *\[*) fam=6 ;; esac
[ "$(cat "$ST/carrier.$iface" 2>/dev/null || echo 0)" = "1" ] || exit 7
[ "$(cat "$ST/bound.$iface" 2>/dev/null || echo 0)" = "1" ] || exit 7
[ "$(cat "$ST/gateway_ok.$iface.$fam" 2>/dev/null || echo 0)" = "1" ] || exit 7
[ "$(cat "$ST/internet_ok.$iface.$fam" 2>/dev/null || echo 0)" = "1" ] || exit 7
grep -q "^$iface " "$ST/routes.v$fam" 2>/dev/null || exit 7
echo "0.012345"
exit 0
SH
cat > "$STUBS/getent" <<'SH'
#!/bin/sh
echo "getent $*" >> "$STUB_LOG"
if [ "$(cat "$SIM_STATE/dns_ok" 2>/dev/null || echo 0)" = "1" ]; then
  echo "93.184.216.34 STREAM ${2:-example.com}"
  exit 0
fi
exit 2
SH
chmod +x "$STUBS"/*

hs_reset() {
  reset_case
  rm -rf "$SYS/class/net/eno1" "$SYS/class/net/wlan0" "$HS"
  mkdir -p "$SYS/class/net/eno1/device" "$SYS/class/net/wlan0/wireless" "$SYS/class/net/wlan0/device" "$HS"
  printf '1\n' > "$SYS/class/net/eno1/carrier"
  printf '1\n' > "$SYS/class/net/wlan0/carrier"
  printf '192.168.2.1\n' > "$HS/gw.eno1.4"
  printf 'fe80::1\n' > "$HS/gw.eno1.6"
  printf '192.168.2.2\n' > "$HS/gw.wlan0.4"
  printf 'fe80::2\n' > "$HS/gw.wlan0.6"
  printf '100\n' > "$HS/metric.eno1"
  printf '600\n' > "$HS/metric.wlan0"
  printf '1\n' > "$HS/carrier.eno1"
  printf '1\n' > "$HS/carrier.wlan0"
  printf '1\n' > "$HS/bound.eno1"
  printf '1\n' > "$HS/bound.wlan0"
  for iface in eno1 wlan0; do
    for fam in 4 6; do
      printf '1\n' > "$HS/gateway_ok.$iface.$fam"
      printf '1\n' > "$HS/internet_ok.$iface.$fam"
    done
  done
  printf '1\n' > "$HS/dns_ok"
  printf 'eno1 100 192.168.2.1\nwlan0 600 192.168.2.2\n' > "$HS/routes.v4"
  printf 'eno1 100 fe80::1\nwlan0 600 fe80::2\n' > "$HS/routes.v6"
}
hs_run() {
  echo "$1" > "$NOW"
  "$FIX/wlan-recovery" --health > "$2" 2>&1 || true
}

hs_reset
echo 60000 > "$NOW"
HS_CURL_FAIL_MATCH="1.1.1.1" "$FIX/wlan-recovery" --health > "$TMP/h-two-targets.out" 2>&1 || true
if grep -q 'curl --interface eno1 .*http://1.1.1.1:443/' "$LOG" \
  && grep -q 'curl --interface eno1 .*http://9.9.9.9:443/' "$LOG" \
  && grep -q 'curl --interface wlan0 ' "$LOG" \
  && grep -q 'eno1 v4 probe=ok gateway=1 upstream=1' "$TMP/h-two-targets.out" \
  && grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4"; then
  ok "Health-Probe: Interface-Bindung und Ausweichen auf zweites unabhaengiges TCP-Ziel"
else
  bad "Health-Probe: Interface-Bindung/Zweit-Ziel-Ausweichen fehlerhaft"
fi

hs_reset
printf '0\n' > "$HS/gateway_ok.eno1.4"
printf '0\n' > "$HS/internet_ok.eno1.4"
hs_run 60000 "$TMP/h-fail1.out"
if grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4" \
  && ! grep -q ' 1600 ' "$HS/routes.v4" \
  && [ ! -e "$RUN/wlan-recovery/health/eno1.4.demoted" ]; then
  ok "Failover wartet auf mindestens zwei fehlgeschlagene Pruefungen"
else
  bad "Failover hat vor der zweiten Fehlprobe umgeschaltet"
fi
hs_run 60030 "$TMP/h-fail2.out"
if grep -q '^eno1 1600 192.168.2.1$' "$HS/routes.v4" \
  && ! grep -q '^eno1 100 ' "$HS/routes.v4" \
  && grep -q '^eno1 100 fe80::1$' "$HS/routes.v6" \
  && [ -f "$RUN/wlan-recovery/health/eno1.4.demoted" ] \
  && [ ! -e "$RUN/wlan-recovery/health/eno1.6.demoted" ]; then
  ok "Failover nach zwei Fehlern: nur IPv4-Zielpfad demotet, IPv6 getrennt"
else
  bad "Failover nach zwei Fehlern oder IPv4/IPv6-Trennung fehlerhaft"
fi
printf '1\n' > "$HS/gateway_ok.eno1.4"
printf '1\n' > "$HS/internet_ok.eno1.4"
hs_run 60060 "$TMP/h-ok1.out"
if grep -q '^eno1 1600 192.168.2.1$' "$HS/routes.v4" \
  && [ -f "$RUN/wlan-recovery/health/eno1.4.demoted" ]; then
  ok "Failback wartet auf mindestens zwei erfolgreiche Pruefungen"
else
  bad "Failback hat vor der zweiten Erfolgsprobe zurueckgeschaltet"
fi
: > "$LOG"
hs_run 60090 "$TMP/h-ok2.out"
if grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4" \
  && ! grep -q '^eno1 1600 ' "$HS/routes.v4" \
  && [ ! -e "$RUN/wlan-recovery/health/eno1.4.demoted" ] \
  && [ "$(cat "$RUN/wlan-recovery/health/eno1.4.last_restore" 2>/dev/null || true)" = "60090" ]; then
  ok "Failback nach zwei Erfolgen: Metrik 100 zurueck, Temp-Route entfernt"
else
  bad "Failback nach zwei Erfolgen fehlerhaft"
fi
add_line=$(grep -n 'ip -4 route add default via 192.168.2.1 dev eno1 metric 100' "$LOG" | head -n1 | cut -d: -f1)
del_line=$(grep -n 'ip -4 route del default via 192.168.2.1 dev eno1 metric 1600' "$LOG" | head -n1 | cut -d: -f1)
if [ -n "$add_line" ] && [ -n "$del_line" ] && [ "$add_line" -lt "$del_line" ]; then
  ok "Failback: neue Route vor Entfernen der Temp-Route angelegt"
else
  bad "Failback-Reihenfolge unsicher (add=$add_line del=$del_line)"
fi

printf '0\n' > "$HS/gateway_ok.eno1.4"
printf '0\n' > "$HS/internet_ok.eno1.4"
hs_run 60100 "$TMP/h-cooldown1.out"
hs_run 60130 "$TMP/h-cooldown2.out"
if grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4" \
  && ! grep -q ' 1600 ' "$HS/routes.v4"; then
  ok "Cooldown verhindert sofortiges erneutes Demoten nach Failback"
else
  bad "Cooldown nach Failback wirkungslos"
fi
hs_run 60220 "$TMP/h-cooldown3.out"
if grep -q '^eno1 1600 192.168.2.1$' "$HS/routes.v4"; then
  ok "Nach abgelaufenem Cooldown greift Failover wieder"
else
  bad "Failover nach Cooldown-Ablauf ausgeblieben"
fi

hs_reset
rm -rf "$SYS/class/net/wlan0"
printf '0\n' > "$HS/gateway_ok.eno1.4"
printf '0\n' > "$HS/internet_ok.eno1.4"
hs_run 60000 "$TMP/h-last1.out"
hs_run 60030 "$TMP/h-last2.out"
hs_run 60060 "$TMP/h-last3.out"
if grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4" \
  && ! grep -q ' 1600 ' "$HS/routes.v4" \
  && [ ! -e "$RUN/wlan-recovery/health/eno1.4.demoted" ] \
  && grep -q 'probe=fail' "$TMP/h-last1.out" "$TMP/h-last2.out" "$TMP/h-last3.out"; then
  ok "Letzter Pfad bleibt erhalten: kein Demoten/Entfernen ohne gesunden Alternativpfad"
else
  bad "Letzter Pfad wurde unzulaessig demotet oder entfernt"
fi

hs_reset
printf '1\n' > "$HS/gateway_ok.eno1.4"
printf '0\n' > "$HS/internet_ok.eno1.4"
hs_run 60000 "$TMP/h-gw-up.out"
if grep -q 'eno1 v4 probe=fail gateway=1 upstream=0' "$TMP/h-gw-up.out" \
  && grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4"; then
  ok "Gateway und Upstream getrennt diagnostiziert (Gateway erreichbar, Upstream tot)"
else
  bad "Gateway-/Upstream-Diagnose nicht getrennt"
fi

hs_reset
printf '0\n' > "$HS/dns_ok"
hs_run 60000 "$TMP/h-dns1.out"
if grep -q 'dns probe=fail' "$TMP/h-dns1.out" \
  && grep -q 'eno1 v4 probe=ok' "$TMP/h-dns1.out" \
  && ! grep -q 'probe=fail gateway' "$TMP/h-dns1.out" \
  && grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4"; then
  ok "DNS-Ausfall bleibt getrennt und gilt nicht als Link-/Pfadausfall"
else
  bad "DNS-Ausfall kontaminiert Pfadgesundheit"
fi
printf '1\n' > "$HS/dns_ok"
hs_run 60030 "$TMP/h-dns2.out"
if grep -q 'dns probe=ok' "$TMP/h-dns2.out"; then
  ok "DNS-Diagnose erholt sich unabhaengig"
else
  bad "DNS-Diagnose nach Wiederherstellung fehlerhaft"
fi

hs_reset
printf 'eno1 100 192.168.2.1\nwlan0 50 192.168.2.2\n' > "$HS/routes.v4"
echo 60000 > "$NOW"
HS_NETWORKCTL_NOOP=1 "$FIX/wlan-recovery" --health > "$TMP/h-metric.out" 2>&1 || true
if grep -q '^wlan0 600 192.168.2.2$' "$HS/routes.v4" \
  && ! grep -q '^wlan0 50 ' "$HS/routes.v4" \
  && grep -q 'networkctl reconfigure wlan0' "$LOG" \
  && grep -q 'ip -4 route add default via 192.168.2.2 dev wlan0 metric 600' "$LOG"; then
  ok "Falsche WLAN-Metrik wird ueber networkctl/ip-Fallback auf 600 reconciled"
else
  bad "Metrik-Reconciliation fehlerhaft"
fi

hs_reset
printf 'wlan0 600 192.168.2.2\n' > "$HS/routes.v4"
hs_run 60000 "$TMP/h-missing.out"
if grep -q '^eno1 100 192.168.2.1$' "$HS/routes.v4" \
  && grep -q 'networkctl reconfigure eno1' "$LOG" \
  && grep -q 'eno1 v4 probe=ok' "$TMP/h-missing.out"; then
  ok "Fehlende Default-Route wird erkannt und wiederhergestellt"
else
  bad "Fehlende Default-Route nicht wiederhergestellt"
fi

printf '\nVertragstest: %d PASS, %d FAIL\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
