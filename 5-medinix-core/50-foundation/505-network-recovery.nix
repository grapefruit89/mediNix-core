# ---
# id: "network-recovery"
# kind: module
# num: 505
# title: "Generic WLAN recovery: powersave, wpa_supplicant runtime, reset, S3 resume"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "site-reliability-engineering"]
# upstream: "intern"
# ---
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.medinix;
  # Allgemeine Standardwerte (keine Host-Policy).
  lanRouteMetric = 100;
  wlanRouteMetric = 600;
  httpsPort = 443;
  defaultProbeDnsName = "example.com";
in
{
  options.medinix.network.wlanRecovery = {
    enable = lib.mkEnableOption "Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime-Verzeichnis, 3-Stufen-Hotplug-Reset, S3-Resume)";
    usbReset = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Aktiviert Stufe 3 der Recovery (USB unbind/bind mit udevadm settle).";
    };
    health = lib.mkOption {
      type = lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Aktiviert passive Routen-/Metrik-Reconciliation und interfacegebundene TCP-Health-Probes.";
          };
          upstreamTargetsV4 = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  host = lib.mkOption { type = lib.types.str; };
                  port = lib.mkOption { type = lib.types.port; };
                };
              }
            );
            default = [
              {
                host = "1.1.1.1";
                port = httpsPort;
              }
              {
                host = "9.9.9.9";
                port = httpsPort;
              }
            ];
            description = "Zwei oder mehr unabhaengige IPv4-TCP-Pruefziele (mindestens zwei konfigurierbar).";
          };
          upstreamTargetsV6 = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  host = lib.mkOption { type = lib.types.str; };
                  port = lib.mkOption { type = lib.types.port; };
                };
              }
            );
            default = [
              {
                host = lib.concatStringsSep ":" [
                  "2606"
                  "4700"
                  "4700"
                  ""
                  "1111"
                ];
                port = httpsPort;
              }
              {
                host = "2620:fe::fe";
                port = httpsPort;
              }
            ];
            description = "Zwei oder mehr unabhaengige IPv6-TCP-Pruefziele (mindestens zwei konfigurierbar).";
          };
          timeoutSec = lib.mkOption {
            type = lib.types.ints.between 1 10;
            default = 2;
            description = "Verbindungs-/Antworttimeout je TCP-Probe in Sekunden.";
          };
          failThreshold = lib.mkOption {
            type = lib.types.ints.between 2 10;
            default = 2;
            description = "Anzahl aufeinanderfolgender Fehlproben vor einer Zurueckstufung (mindestens 2).";
          };
          successThreshold = lib.mkOption {
            type = lib.types.ints.between 2 10;
            default = 2;
            description = "Anzahl aufeinanderfolgender Erfolgsproben vor Failback (mindestens 2).";
          };
          cooldownSec = lib.mkOption {
            type = lib.types.ints.between 0 3600;
            default = 120;
            description = "Mindestabstand gegen erneute Zurueckstufung nach Failback (Flapping-Schutz).";
          };
          dnsProbeName = lib.mkOption {
            type = lib.types.str;
            default = defaultProbeDnsName;
            description = "Name fuer die separate DNS-Diagnose; beeinflusst nie die Pfadgesundheit.";
          };
        };
      };
      default = { };
      description = "Health-Probing und Routen-Reconciliation im bestehenden Recovery-Dienst.";
    };
  };

  config = lib.mkMerge [
    # ── Generische WLAN-Recovery (Powersave, wpa_supplicant-Runtime, Reset) ──
    (lib.mkIf cfg.network.wlanRecovery.enable (
      let
        secretsFile =
          if (config.networking.wireless.secretsFile or null) != null then
            lib.escapeShellArg (toString config.networking.wireless.secretsFile)
          else
            "";
        health = cfg.network.wlanRecovery.health;
        maxRouteMetric = lib.foldl' lib.max 0 [
          lanRouteMetric
          wlanRouteMetric
        ];
        demoteMetric = maxRouteMetric + 1000;
        upstreamTargetsV4 = lib.concatMapStringsSep " " (
          t: "${t.host} ${toString t.port}"
        ) health.upstreamTargetsV4;
        upstreamTargetsV6 = lib.concatMapStringsSep " " (
          t: "${t.host} ${toString t.port}"
        ) health.upstreamTargetsV6;
        toolPath = lib.makeBinPath [
          pkgs.coreutils
          pkgs.curl
          pkgs.glibc.bin
          pkgs.gnugrep
          pkgs.util-linux
          pkgs.systemd
          pkgs.iw
          pkgs.iproute2
          pkgs.wpa_supplicant
        ];
        recoveryScript = pkgs.writeShellScript "medinix-wlan-recovery" ''
          #!/bin/sh
          set -u
          if [ -n "''${MEDINIX_EXTRA_PATH:-}" ]; then
            export PATH="''${MEDINIX_EXTRA_PATH}:${toolPath}:/run/current-system/sw/bin"
          else
            export PATH="${toolPath}:/run/current-system/sw/bin"
          fi
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          RUN_ROOT="''${MEDINIX_RUN_DIR:-/run}"
          STATE_DIR="$RUN_ROOT/wlan-recovery"
          LOCK_FILE="$STATE_DIR/lock"
          WPA_CTL_DIR="''${MEDINIX_WPA_CTL_DIR:-/run/wpa_supplicant}"
          SECRETS_FILE=${secretsFile}
          HEALTH_ENABLE=${if health.enable then "1" else "0"}
          WATCH_INTERVAL_SECONDS="''${MEDINIX_WATCH_INTERVAL_SEC:-60}"
          LAN_METRIC=${toString lanRouteMetric}
          WLAN_METRIC=${toString wlanRouteMetric}
          DEMOTE_METRIC=${toString demoteMetric}
          HEALTH_TIMEOUT=${toString health.timeoutSec}
          FAIL_THRESHOLD=${toString health.failThreshold}
          OK_THRESHOLD=${toString health.successThreshold}
          COOLDOWN_SECONDS=${toString health.cooldownSec}
          DNS_PROBE_NAME=${lib.escapeShellArg health.dnsProbeName}
          UPSTREAM_V4=${lib.escapeShellArg upstreamTargetsV4}
          UPSTREAM_V6=${lib.escapeShellArg upstreamTargetsV6}

          is_wireless() {
            [ -d "$SYSFS_ROOT/class/net/$1" ] || return 1
            [ -d "$SYSFS_ROOT/class/net/$1/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$1/phy80211" ]
          }

          wpa_status() {
            wpa_cli -p "$WPA_CTL_DIR" -i "$1" status 2>/dev/null || true
          }

          wpa_networks() {
            wpa_cli -p "$WPA_CTL_DIR" -i "$1" list_networks 2>/dev/null || true
          }

          set_diag() {
            iface=$1
            diag=$2
            diag_file="$STATE_DIR/$iface.diag"
            old=$(cat "$diag_file" 2>/dev/null || true)
            if [ "$old" = "$diag" ]; then
              return 0
            fi
            if [ -z "$diag" ]; then
              rm -f "$diag_file" 2>/dev/null || true
              return 0
            fi
            echo "$diag" > "$diag_file" 2>/dev/null || true
            case "$diag" in
              no-wlan-config)
                echo "[wlan-recovery] $iface no configured WLAN network; skipping USB reset escalation" >&2
                ;;
              secret-missing)
                echo "[wlan-recovery] $iface configured WLAN secret file missing or unreadable; skipping USB reset escalation" >&2
                ;;
              auth-failed)
                echo "[wlan-recovery] $iface WLAN authentication failed (check credentials); skipping USB reset escalation" >&2
                ;;
              supplicant-inactive)
                echo "[wlan-recovery] $iface WLAN configuration/supplicant unavailable; recovery waiting" >&2
                ;;
              ap-unreachable)
                echo "[wlan-recovery] $iface WLAN AP unreachable; normal recovery active" >&2
                ;;
              device-missing)
                echo "[wlan-recovery] $iface device disappeared from sysfs" >&2
                ;;
              *)
                echo "[wlan-recovery] $iface diagnosis=$diag" >&2
                ;;
            esac
          }

          diagnose_iface() {
            iface=$1
            status=$2
            if ! systemctl is-active --quiet wpa_supplicant.service 2>/dev/null; then
              DIAG="supplicant-inactive"
              return 0
            fi
            if journalctl -u wpa_supplicant --since "-90s" --no-pager 2>/dev/null | grep -Eq '4-Way Handshake failed|pre-shared key may be incorrect|CTRL-EVENT-AUTH-REJECT|CTRL-EVENT-ASSOC-REJECT'; then
              DIAG="auth-failed"
              return 0
            fi
            if ! echo "$status" | grep -q '^wpa_state='; then
              DIAG="supplicant-unresponsive"
              return 0
            fi
            networks=$(wpa_networks "$iface")
            if ! echo "$networks" | grep -Eq '^[0-9]+[[:space:]]'; then
              DIAG="no-wlan-config"
              return 0
            fi
            # Systemd-Credentials liegen nur im Mount-Namespace der
            # Ziel-Unit (/run/credentials/<unit>/<name>); der Recovery-Dienst
            # darf sie nicht aus seinem eigenen Namespace als fehlend werten.
            if [ -n "$SECRETS_FILE" ] \
              && [ "''${SECRETS_FILE#/run/credentials/}" = "$SECRETS_FILE" ] \
              && [ ! -r "$SECRETS_FILE" ]; then
              DIAG="secret-missing"
              return 0
            fi
            DIAG="ap-unreachable"
            return 0
          }

          is_escalation_suppressed() {
            case "$1" in
              no-wlan-config|secret-missing|auth-failed|supplicant-inactive) return 0 ;;
              *) return 1 ;;
            esac
          }

          state_paths() {
            STATE_LAST="$STATE_DIR/$1.last"
            STATE_COUNT="$STATE_DIR/$1.count"
          }

          clear_state() {
            state_paths "$1"
            rm -f "$STATE_LAST" "$STATE_COUNT" "$STATE_DIR/$1.diag" "$STATE_DIR/$1.transient" 2>/dev/null || true
          }

          is_connected() {
            echo "$1" | grep -Eq '^wpa_state=COMPLETED$'
          }

          # Zwischenzustaende sind nur kurz gesund; ein haengender Zustand wird
          # nach einer Grace-Zeit ueber den bestehenden Recovery-Pfad eskaliert.
          is_transient() {
            echo "$1" | grep -Eq '^wpa_state=(SCANNING|ASSOCIATING|ASSOCIATED|AUTHENTICATING|4WAY_HANDSHAKE|GROUP_HANDSHAKE)$'
          }

          # --- Generische Pfadgesundheit, Routen- und Metrik-Reconciliation ---
          managed_iface() {
            iface=$1
            [ -n "$iface" ] || return 1
            case "$iface" in */*|.|..) return 1 ;; esac
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 1
            [ -e "$SYSFS_ROOT/class/net/$iface/device" ] || return 1
            return 0
          }

          iface_carrier_up() {
            c="$SYSFS_ROOT/class/net/$1/carrier"
            if [ -r "$c" ]; then
              [ "$(cat "$c" 2>/dev/null || echo 0)" = "1" ]
            else
              return 0
            fi
          }

          iface_metric() {
            if is_wireless "$1"; then
              printf '%s' "$WLAN_METRIC"
            else
              printf '%s' "$LAN_METRIC"
            fi
          }

          read_num() {
            v=$(cat "$1" 2>/dev/null || true)
            case "$v" in
              ""|*[!0-9]*) printf '%s' "$2" ;;
              *) printf '%s' "$v" ;;
            esac
          }

          default_routes() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              ip -4 route show default dev "$iface" 2>/dev/null || true
            else
              ip -6 route show default dev "$iface" 2>/dev/null || true
            fi
          }

          route_metric_of() {
            m=$(printf '%s\n' "$1" | grep -o 'metric [0-9][0-9]*' | head -n1 | cut -d' ' -f2)
            if [ -n "$m" ]; then printf '%s' "$m"; else printf '1024'; fi
          }

          route_gw_of() {
            g=$(printf '%s\n' "$1" | grep -o 'via [^ ]*' | head -n1 | cut -d' ' -f2)
            printf '%s' "$g"
          }

          route_has_metric() {
            family=$1
            iface=$2
            wanted=$3
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 1
            found=0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              if [ "$(route_metric_of "$line")" = "$wanted" ]; then found=1; fi
            done <<NETROUTES
          $lines
          NETROUTES
            [ "$found" -eq 1 ]
          }

          route_all_metrics() {
            family=$1
            iface=$2
            wanted=$3
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 1
            ok=0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              if [ "$(route_metric_of "$line")" != "$wanted" ]; then return 1; fi
              ok=1
            done <<NETROUTES
          $lines
          NETROUTES
            [ "$ok" -eq 1 ]
          }

          has_global_addr() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              [ -n "$(ip -4 -o addr show dev "$iface" scope global 2>/dev/null | grep 'inet ')" ]
            else
              [ -n "$(ip -6 -o addr show dev "$iface" scope global 2>/dev/null | grep 'inet6 ')" ]
            fi
          }

          family_active() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              has_global_addr 4 "$iface"
              return $?
            fi
            if has_global_addr 6 "$iface"; then return 0; fi
            [ -n "$(default_routes 6 "$iface")" ]
          }

          route_del_line() {
            family=$1
            iface=$2
            line=$3
            m=$(route_metric_of "$line")
            gw=$(route_gw_of "$line")
            if [ -n "$gw" ]; then
              if [ "$family" = "4" ]; then
                ip -4 route del default via "$gw" dev "$iface" metric "$m" 2>/dev/null || true
              else
                ip -6 route del default via "$gw" dev "$iface" metric "$m" 2>/dev/null || true
              fi
            else
              if [ "$family" = "4" ]; then
                ip -4 route del default dev "$iface" metric "$m" 2>/dev/null || true
              else
                ip -6 route del default dev "$iface" metric "$m" 2>/dev/null || true
              fi
            fi
          }

          remove_defaults_except_metric() {
            family=$1
            iface=$2
            keep=$3
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 0
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              [ "$(route_metric_of "$line")" = "$keep" ] && continue
              route_del_line "$family" "$iface" "$line"
            done <<NETROUTES
          $lines
          NETROUTES
          }

          add_default_route() {
            family=$1
            iface=$2
            gw=$3
            metric=$4
            if [ -n "$gw" ]; then
              if [ "$family" = "4" ]; then
                ip -4 route add default via "$gw" dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -4 route replace default via "$gw" dev "$iface" metric "$metric" 2>/dev/null
              else
                ip -6 route add default via "$gw" dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -6 route replace default via "$gw" dev "$iface" metric "$metric" 2>/dev/null
              fi
            else
              if [ "$family" = "4" ]; then
                ip -4 route add default dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -4 route replace default dev "$iface" metric "$metric" 2>/dev/null
              else
                ip -6 route add default dev "$iface" metric "$metric" 2>/dev/null \
                  || ip -6 route replace default dev "$iface" metric "$metric" 2>/dev/null
              fi
            fi
          }

          is_demoted() {
            [ -f "$STATE_DIR/health/$2.$1.demoted" ]
          }

          reconcile_route() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            is_demoted "$family" "$iface" && return 0
            family_active "$family" "$iface" || return 0
            iface_carrier_up "$iface" || return 0
            expected=$(iface_metric "$iface")
            lines=$(default_routes "$family" "$iface")
            gw=""
            if [ -n "$lines" ]; then
              gw=$(route_gw_of "$(printf '%s\n' "$lines" | head -n1)")
              if [ -n "$gw" ]; then printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true; fi
            else
              gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            fi
            if route_all_metrics "$family" "$iface" "$expected"; then
              return 0
            fi
            echo "[network-health] $iface v$family route-mismatch expected=$expected action=reconcile" >&2
            if [ -n "$lines" ]; then
              while IFS= read -r line; do
                [ -n "$line" ] || continue
                route_del_line "$family" "$iface" "$line"
              done <<NETROUTES
          $lines
          NETROUTES
            fi
            networkctl reconfigure "$iface" >/dev/null 2>&1 || true
            if ! route_has_metric "$family" "$iface" "$expected"; then
              if [ -n "$gw" ]; then add_default_route "$family" "$iface" "$gw" "$expected" || true; fi
            fi
            route_all_metrics "$family" "$iface" "$expected" || remove_defaults_except_metric "$family" "$iface" "$expected"
            printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.reconcile" 2>/dev/null || true
            if route_all_metrics "$family" "$iface" "$expected"; then
              echo "[network-health] $iface v$family route-restored metric=$expected" >&2
            else
              echo "[network-health] $iface v$family route-restore-pending" >&2
            fi
          }

          maintain_demoted() {
            family=$1
            iface=$2
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            is_demoted "$family" "$iface" || return 0
            family_active "$family" "$iface" || return 0
            iface_carrier_up "$iface" || return 0
            gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            if [ -z "$gw" ]; then
              lines=$(default_routes "$family" "$iface")
              if [ -n "$lines" ]; then
                gw=$(route_gw_of "$(printf '%s\n' "$lines" | head -n1)")
                if [ -n "$gw" ]; then printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true; fi
              fi
            fi
            if ! route_has_metric "$family" "$iface" "$DEMOTE_METRIC"; then
              if add_default_route "$family" "$iface" "$gw" "$DEMOTE_METRIC"; then
                echo "[network-health] $iface v$family demoted-route-restored metric=$DEMOTE_METRIC" >&2
              else
                echo "[network-health] $iface v$family demoted-route-add-failed" >&2
                return 1
              fi
            fi
            remove_defaults_except_metric "$family" "$iface" "$DEMOTE_METRIC"
            return 0
          }

          demote_path() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 1
            is_demoted "$family" "$iface" && return 0
            last_restore=$(read_num "$STATE_DIR/health/$iface.$family.last_restore" 0)
            if [ "$last_restore" -gt 0 ] && [ $((now - last_restore)) -lt "$COOLDOWN_SECONDS" ]; then
              echo "[network-health] $iface v$family demote-cooldown" >&2
              return 0
            fi
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 0
            first=$(printf '%s\n' "$lines" | head -n1)
            gw=$(route_gw_of "$first")
            if [ -n "$gw" ]; then printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true; fi
            if ! add_default_route "$family" "$iface" "$gw" "$DEMOTE_METRIC"; then
              echo "[network-health] $iface v$family demote-add-failed" >&2
              return 1
            fi
            remove_defaults_except_metric "$family" "$iface" "$DEMOTE_METRIC"
            printf '1\n' > "$STATE_DIR/health/$iface.$family.demoted" 2>/dev/null || true
            printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.demoted_at" 2>/dev/null || true
            printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.last_demote" 2>/dev/null || true
            echo "[network-health] $iface v$family demoted metric=$DEMOTE_METRIC" >&2
            return 0
          }

          restore_path() {
            family=$1
            iface=$2
            now=$3
            is_demoted "$family" "$iface" || return 0
            expected=$(iface_metric "$iface")
            gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            if ! route_has_metric "$family" "$iface" "$expected"; then
              if [ -n "$gw" ]; then add_default_route "$family" "$iface" "$gw" "$expected" || true; fi
            fi
            if route_has_metric "$family" "$iface" "$expected"; then
              remove_defaults_except_metric "$family" "$iface" "$expected"
              rm -f "$STATE_DIR/health/$iface.$family.demoted" "$STATE_DIR/health/$iface.$family.demoted_at" 2>/dev/null || true
              printf '%s\n' "$now" > "$STATE_DIR/health/$iface.$family.last_restore" 2>/dev/null || true
              printf '0\n' > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
              printf '0\n' > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
              echo "[network-health] $iface v$family restored metric=$expected" >&2
              return 0
            fi
            echo "[network-health] $iface v$family restore-pending" >&2
            return 1
          }

          probe_tcp() {
            family=$1
            iface=$2
            host=$3
            port=$4
            if [ "$family" = "4" ]; then
              url="http://$host:$port/"
            else
              url="http://[$host]:$port/"
            fi
            tc=$(curl --interface "$iface" --connect-timeout "$HEALTH_TIMEOUT" --max-time "$HEALTH_TIMEOUT" --silent --output /dev/null --write-out '%{time_connect}' "$url" 2>/dev/null || true)
            case "$tc" in
              ""|"0"|"0.000000") return 1 ;;
              *) return 0 ;;
            esac
          }

          upstream_probe_any() {
            family=$1
            iface=$2
            if [ "$family" = "4" ]; then
              targets="$UPSTREAM_V4"
            else
              targets="$UPSTREAM_V6"
            fi
            [ -n "$targets" ] || return 1
            set -- $targets
            while [ "$#" -ge 2 ]; do
              host=$1
              port=$2
              shift 2
              if probe_tcp "$family" "$iface" "$host" "$port"; then
                return 0
              fi
            done
            return 1
          }

          probe_gateway_neighbor() {
            family=$1
            iface=$2
            gw=$3
            [ -n "$gw" ] || return 1
            neigh=$(ip -"$family" neigh get "$gw" dev "$iface" 2>/dev/null || true)
            printf '%s\n' "$neigh" | grep -q 'lladdr' || return 1
            if printf '%s\n' "$neigh" | grep -Eq 'FAILED|INCOMPLETE'; then return 1; fi
            return 0
          }

          managed_ifaces() {
            for p in "$SYSFS_ROOT"/class/net/*; do
              [ -e "$p" ] || [ -L "$p" ] || continue
              iface=$(basename "$p")
              [ "$iface" = "lo" ] && continue
              managed_iface "$iface" || continue
              printf '%s\n' "$iface"
            done
          }

          iface_effective_metric() {
            family=$1
            iface=$2
            lines=$(default_routes "$family" "$iface")
            [ -n "$lines" ] || return 1
            min=""
            while IFS= read -r line; do
              [ -n "$line" ] || continue
              m=$(route_metric_of "$line")
              if [ -z "$min" ] || [ "$m" -lt "$min" ]; then min=$m; fi
            done <<NETROUTES
          $lines
          NETROUTES
            [ -n "$min" ] || return 1
            printf '%s' "$min"
          }

          preferred_iface() {
            family=$1
            best=""
            best_metric=""
            for iface in $(managed_ifaces); do
              iface_carrier_up "$iface" || continue
              m=$(iface_effective_metric "$family" "$iface" 2>/dev/null || true)
              [ -n "$m" ] || continue
              if [ -z "$best_metric" ] || [ "$m" -lt "$best_metric" ]; then
                best=$iface
                best_metric=$m
              fi
            done
            printf '%s' "$best"
          }

          has_healthy_alternate() {
            family=$1
            iface=$2
            for other in $(managed_ifaces); do
              [ "$other" = "$iface" ] && continue
              if is_demoted "$family" "$other"; then continue; fi
              if [ "$(cat "$STATE_DIR/health/$other.$family.probe" 2>/dev/null || true)" = "ok" ] \
                && [ -n "$(default_routes "$family" "$other")" ]; then
                return 0
              fi
            done
            return 1
          }

          probe_path() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            managed_iface "$iface" || return 0
            pfile="$STATE_DIR/health/$iface.$family.probe"
            if ! iface_carrier_up "$iface"; then
              printf 'skip\n' > "$pfile" 2>/dev/null || true
              return 0
            fi
            if is_demoted "$family" "$iface"; then
              maintain_demoted "$family" "$iface" || true
            else
              reconcile_route "$family" "$iface" "$now" || true
            fi
            if ! family_active "$family" "$iface"; then
              printf 'skip\n' > "$pfile" 2>/dev/null || true
              return 0
            fi
            lines=$(default_routes "$family" "$iface")
            if [ -z "$lines" ]; then
              printf 'fail\n' > "$pfile" 2>/dev/null || true
              return 0
            fi
            first=$(printf '%s\n' "$lines" | head -n1)
            gw=$(route_gw_of "$first")
            if [ -n "$gw" ]; then
              printf '%s\n' "$gw" > "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true
            else
              gw=$(cat "$STATE_DIR/health/$iface.$family.gw" 2>/dev/null || true)
            fi
            upstream_ok=0
            if upstream_probe_any "$family" "$iface"; then upstream_ok=1; fi
            gateway_ok=0
            if [ "$upstream_ok" -eq 1 ]; then
              gateway_ok=1
            elif probe_gateway_neighbor "$family" "$iface" "$gw"; then
              gateway_ok=1
            fi
            result=fail
            if [ "$gateway_ok" -eq 1 ] && [ "$upstream_ok" -eq 1 ]; then result=ok; fi
            old=$(cat "$pfile" 2>/dev/null || true)
            printf '%s\n' "$result" > "$pfile" 2>/dev/null || true
            if [ "$old" != "$result" ]; then
              echo "[network-health] $iface v$family probe=$result gateway=$gateway_ok upstream=$upstream_ok" >&2
            fi
          }

          dns_probe() {
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            if timeout "$HEALTH_TIMEOUT" getent ahostsv4 "$DNS_PROBE_NAME" >/dev/null 2>&1; then
              result=ok
            else
              result=fail
            fi
            f="$STATE_DIR/health/dns.probe"
            old=$(cat "$f" 2>/dev/null || true)
            printf '%s\n' "$result" > "$f" 2>/dev/null || true
            if [ "$old" != "$result" ]; then
              echo "[network-health] dns probe=$result name=$DNS_PROBE_NAME" >&2
            fi
          }

          apply_health() {
            family=$1
            iface=$2
            now=$3
            mkdir -p "$STATE_DIR/health" 2>/dev/null || return 0
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            managed_iface "$iface" || return 0
            result=$(cat "$STATE_DIR/health/$iface.$family.probe" 2>/dev/null || true)
            fail=$(read_num "$STATE_DIR/health/$iface.$family.fail" 0)
            okn=$(read_num "$STATE_DIR/health/$iface.$family.ok" 0)
            if [ "$result" = "ok" ]; then
              fail=0
              okn=$((okn + 1))
              if [ "$okn" -gt "$OK_THRESHOLD" ]; then okn=$OK_THRESHOLD; fi
              if is_demoted "$family" "$iface"; then
                if [ "$okn" -ge "$OK_THRESHOLD" ]; then
                  restore_path "$family" "$iface" "$now" || true
                fi
              fi
              printf '%s\n' "$fail" > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
              printf '%s\n' "$okn" > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
              return 0
            fi
            if [ "$result" = "fail" ]; then
              okn=0
              fail=$((fail + 1))
              printf '%s\n' "$fail" > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
              printf '%s\n' "$okn" > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
              if is_demoted "$family" "$iface"; then
                maintain_demoted "$family" "$iface" || true
                return 0
              fi
              if [ "$fail" -lt "$FAIL_THRESHOLD" ]; then return 0; fi
              pref=$(preferred_iface "$family")
              if [ "$pref" != "$iface" ]; then return 0; fi
              if ! has_healthy_alternate "$family" "$iface"; then
                echo "[network-health] $iface v$family fail-no-healthy-alternate" >&2
                return 0
              fi
              demote_path "$family" "$iface" "$now" || true
              return 0
            fi
            printf '0\n' > "$STATE_DIR/health/$iface.$family.fail" 2>/dev/null || true
            printf '0\n' > "$STATE_DIR/health/$iface.$family.ok" 2>/dev/null || true
            return 0
          }

          health_sweep() {
            [ "$HEALTH_ENABLE" = "1" ] || return 0
            ifaces=$(managed_ifaces)
            [ -n "$ifaces" ] || return 0
            now=$(date +%s)
            dns_probe
            for family in 4 6; do
              for iface in $ifaces; do
                probe_path "$family" "$iface" "$now"
              done
              for iface in $ifaces; do
                apply_health "$family" "$iface" "$now"
              done
            done
          }

          internet_healthy() {
            if [ "$HEALTH_ENABLE" = "1" ]; then
              for iface in $(managed_ifaces); do
                [ "$(cat "$STATE_DIR/health/$iface.4.probe" 2>/dev/null || true)" = "ok" ] && return 0
                [ "$(cat "$STATE_DIR/health/$iface.6.probe" 2>/dev/null || true)" = "ok" ] && return 0
              done
              return 1
            fi
            for p in "$SYSFS_ROOT"/class/net/*; do
              [ -e "$p" ] || [ -L "$p" ] || continue
              iface=$(basename "$p")
              is_wireless "$iface" || continue
              if is_connected "$(wpa_status "$iface")"; then return 0; fi
            done
            return 1
          }

          watch_sweep() {
            while :; do
              any_wireless=0
              for p in "$SYSFS_ROOT"/class/net/*; do
                [ -e "$p" ] || [ -L "$p" ] || continue
                iface=$(basename "$p")
                is_wireless "$iface" || continue
                any_wireless=1
                handle_iface "$iface"
              done
              # Kein WLAN-Adapter (mehr) vorhanden: sofort beenden, kein Dauerlauf.
              [ "$any_wireless" -eq 1 ] || return 0
              health_sweep
              internet_healthy && return 0
              sleep "$WATCH_INTERVAL_SECONDS"
            done
          }

          stage1() {
            iface=$1
            status=$2
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            echo "[wlan-recovery] $iface attempt-action=stage1"
            ip link set "$iface" up 2>/dev/null || true
            if ! echo "$status" | grep -q '^wpa_state='; then
              echo "[wlan-recovery] $iface no wpa state/control socket; restarting wpa_supplicant" >&2
              systemctl restart wpa_supplicant.service 2>/dev/null || true
              return 0
            fi
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" bssid_ignore clear 2>/dev/null || true
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" reassociate 2>/dev/null || true
          }

          stage2() {
            iface=$1
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            echo "[wlan-recovery] $iface attempt-action=stage2"
            ip link set "$iface" down 2>/dev/null || true
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            ip link set "$iface" up 2>/dev/null || true
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" bssid_ignore clear 2>/dev/null || true
            wpa_cli -p "$WPA_CTL_DIR" -i "$iface" reassociate 2>/dev/null || true
          }

          stage3_usb_reset() {
            iface=$1
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            dev=$(readlink -f "$SYSFS_ROOT/class/net/$iface/device" 2>/dev/null || true)
            if [ -z "$dev" ] || [ ! -d "$dev" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: no sysfs device" >&2
              return 0
            fi
            subsys=$(readlink -f "$dev/subsystem" 2>/dev/null || true)
            case "$subsys" in
              */bus/usb) ;;
              *)
                echo "[wlan-recovery] $iface stage3 skipped: not USB-bound" >&2
                return 0
                ;;
            esac
            usbif=$(basename "$dev")
            case "$usbif" in
              *:*) ;;
              *)
                echo "[wlan-recovery] $iface stage3 skipped: no USB interface id" >&2
                return 0
                ;;
            esac
            usbdev_dir=$(dirname "$dev")
            if [ ! -e "$dev/driver" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: no driver binding" >&2
              return 0
            fi
            drv_dir=$(readlink -f "$dev/driver" 2>/dev/null || true)
            if [ -z "$drv_dir" ] || [ ! -d "$drv_dir" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: driver path unresolved" >&2
              return 0
            fi
            if [ ! -w "$drv_dir/unbind" ] || [ ! -w "$drv_dir/bind" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: unbind/bind not writable" >&2
              return 0
            fi
            # Bindungs-Race vor dem Reset erneut pruefen.
            [ -e "$SYSFS_ROOT/class/net/$iface" ] || return 0
            cur_dev=$(readlink -f "$SYSFS_ROOT/class/net/$iface/device" 2>/dev/null || true)
            [ "$cur_dev" = "$dev" ] || return 0
            if [ ! -e "$drv_dir/$usbif" ]; then
              echo "[wlan-recovery] $iface stage3 skipped: interface $usbif not bound" >&2
              return 0
            fi
            echo "[wlan-recovery] $iface attempt-action=stage3 driver=$(basename "$drv_dir") interface=$usbif"
            if ! printf '%s' "$usbif" > "$drv_dir/unbind" 2>/dev/null; then
              echo "[wlan-recovery] $iface stage3 unbind failed" >&2
              return 0
            fi
            udevadm settle --timeout=5 2>/dev/null || true
            if [ ! -d "$usbdev_dir" ] || { [ ! -e "$dev" ] && [ ! -e "$SYSFS_ROOT/bus/usb/devices/$usbif" ]; }; then
              echo "[wlan-recovery] $iface stage3 device removed during reset; skip bind" >&2
              return 0
            fi
            if [ -e "$drv_dir/$usbif" ]; then
              echo "[wlan-recovery] $iface stage3 still bound after unbind; skip bind" >&2
              return 0
            fi
            if [ ! -w "$drv_dir/bind" ]; then
              echo "[wlan-recovery] $iface stage3 bind not writable" >&2
              return 0
            fi
            if ! printf '%s' "$usbif" > "$drv_dir/bind" 2>/dev/null; then
              echo "[wlan-recovery] $iface stage3 bind failed" >&2
              return 0
            fi
            udevadm settle --timeout=10 2>/dev/null || true
            if [ -e "$SYSFS_ROOT/class/net/$iface" ]; then
              ip link set "$iface" up 2>/dev/null || true
            fi
            status=$(wpa_status "$iface")
            if ! echo "$status" | grep -q '^wpa_state='; then
              systemctl restart wpa_supplicant.service 2>/dev/null || true
            fi
          }

          handle_iface() {
            iface=$1
            [ -n "$iface" ] || return 0
            case "$iface" in
              */*|.|..) return 0 ;;
            esac
            state_paths "$iface"
            if [ ! -e "$SYSFS_ROOT/class/net/$iface" ]; then
              [ -d "$STATE_DIR" ] || return 0
              set_diag "$iface" "device-missing"
              return 0
            fi
            is_wireless "$iface" || return 0
            status=$(wpa_status "$iface")
            if is_connected "$status"; then
              if [ -f "$STATE_LAST" ] || [ -f "$STATE_COUNT" ] || [ -f "$STATE_DIR/$iface.diag" ] || [ -f "$STATE_DIR/$iface.transient" ]; then
                echo "[wlan-recovery] $iface healthy; clearing recovery state"
                clear_state "$iface"
              fi
              return 0
            fi
            if is_transient "$status"; then
              transient_state=$(echo "$status" | grep '^wpa_state=' | cut -d= -f2 | head -n1)
              mkdir -p "$STATE_DIR" 2>/dev/null || return 0
              tnow=$(date +%s)
              transient_file="$STATE_DIR/$iface.transient"
              prev=$(cat "$transient_file" 2>/dev/null || true)
              prev_state=''${prev%% *}
              prev_since=''${prev##* }
              case "$prev_since" in ""|*[!0-9]*) prev_since=0 ;; esac
              if [ "$prev_state" != "$transient_state" ] || [ "$prev_since" -eq 0 ]; then
                printf '%s %s\n' "$transient_state" "$tnow" > "$transient_file" 2>/dev/null || true
                return 0
              fi
              if [ $((tnow - prev_since)) -lt 45 ]; then
                return 0
              fi
            else
              rm -f "$STATE_DIR/$iface.transient" 2>/dev/null || true
            fi
            mkdir -p "$STATE_DIR" 2>/dev/null || return 0
            prev_diag=""
            if [ -f "$STATE_DIR/$iface.diag" ]; then
              prev_diag=$(cat "$STATE_DIR/$iface.diag" 2>/dev/null || true)
            fi
            diagnose_iface "$iface" "$status"
            set_diag "$iface" "$DIAG"
            if [ "$DIAG" = "supplicant-inactive" ]; then
              echo "[wlan-recovery] $iface supplicant inactive; starting wpa_supplicant" >&2
              systemctl start wpa_supplicant.service 2>/dev/null || true
              return 0
            fi
            last=0
            count=0
            if [ -f "$STATE_LAST" ]; then last=$(cat "$STATE_LAST" 2>/dev/null || echo 0); fi
            if [ -f "$STATE_COUNT" ]; then count=$(cat "$STATE_COUNT" 2>/dev/null || echo 0); fi
            case "$last" in ""|*[!0-9]*) last=0 ;; esac
            case "$count" in ""|*[!0-9]*) count=0 ;; esac
            now=$(date +%s)
            suppressed=0
            if is_escalation_suppressed "$DIAG"; then suppressed=1; fi
            # Supprimierte Diagnosen duerfen keinen alten Eskalationszaehler
            # in einen spaeteren echten Recovery-Fall tragen.
            if [ "$suppressed" -eq 0 ] && is_escalation_suppressed "$prev_diag"; then
              last=0
              count=0
            fi
            if [ "$suppressed" -eq 1 ]; then
              if [ "$count" -le 0 ]; then
                wait_s=0
              elif [ "$count" -le 1 ]; then
                wait_s=300
              else
                wait_s=600
              fi
            elif [ "$count" -le 0 ]; then
              wait_s=0
            elif [ "$count" -le 2 ]; then
              wait_s=45
            else
              wait_s=90
              i=3
              while [ "$i" -lt "$count" ] && [ "$wait_s" -lt 600 ]; do
                wait_s=$((wait_s * 2))
                i=$((i + 1))
              done
              if [ "$wait_s" -gt 600 ]; then wait_s=600; fi
            fi
            if [ "$last" -gt 0 ] && [ $((now - last)) -lt "$wait_s" ]; then
              return 0
            fi
            stage=$((count % 3 + 1))
            if [ "$suppressed" -eq 1 ]; then stage=1; fi
            next_count=$((count + 1))
            echo "$now" > "$STATE_LAST" 2>/dev/null || true
            echo "$next_count" > "$STATE_COUNT" 2>/dev/null || true
            echo "[wlan-recovery] $iface unhealthy; attempt=$next_count stage=$stage cooldown=$wait_s reason=$DIAG"
            case "$stage" in
              1) stage1 "$iface" "$status" ;;
              2) stage2 "$iface" ;;
              3) stage3_usb_reset "$iface" ;;
            esac
            return 0
          }

          mkdir -p "$STATE_DIR" 2>/dev/null || exit 0
          exec 9>"$LOCK_FILE"
          flock -n 9 || exit 0

          case "''${1:-}" in
            --health)
              health_sweep
              ;;
            --watch)
              watch_sweep
              ;;
            --sweep)
              for p in "$SYSFS_ROOT"/class/net/*; do
                [ -e "$p" ] || [ -L "$p" ] || continue
                iface=$(basename "$p")
                handle_iface "$iface"
              done
              health_sweep
              ;;
            *)
              iface="''${IFACE:-''${1:-}}"
              [ -n "$iface" ] || exit 0
              handle_iface "$iface"
              health_sweep
              ;;
          esac
        '';
        resetScript = ''
          #!/bin/sh
          # networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
          IFACE="''${IFACE:-''${1:-}}"
          [ -n "$IFACE" ] || exit 0
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          [ -e "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
          if [ -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/device" ]; then
            ${recoveryScript} "$IFACE" || true
            SYSTEMCTL="${pkgs.systemd}/bin/systemctl"
            if [ -n "''${MEDINIX_SYSTEMCTL:-}" ]; then SYSTEMCTL="$MEDINIX_SYSTEMCTL"; fi
            "$SYSTEMCTL" --no-block start medinix-wlan-recovery.service >/dev/null 2>&1 || true
          fi
          exit 0
        '';
        healthyScript = ''
          #!/bin/sh
          if [ -n "''${MEDINIX_EXTRA_PATH:-}" ]; then
            export PATH="''${MEDINIX_EXTRA_PATH}:${toolPath}:/run/current-system/sw/bin"
          else
            export PATH="${toolPath}:/run/current-system/sw/bin"
          fi
          # networkd-dispatcher uebergibt den Namen in der Umgebung (IFACE), nicht als $1.
          IFACE="''${IFACE:-''${1:-}}"
          [ -n "$IFACE" ] || exit 0
          SYSFS_ROOT="''${MEDINIX_SYSFS_ROOT:-/sys}"
          [ -e "$SYSFS_ROOT/class/net/$IFACE" ] || exit 0
          is_wlan=0
          if [ -d "$SYSFS_ROOT/class/net/$IFACE/wireless" ] || [ -e "$SYSFS_ROOT/class/net/$IFACE/phy80211" ]; then
            is_wlan=1
          fi
          if [ "$is_wlan" = "1" ]; then
            RUN_ROOT="''${MEDINIX_RUN_DIR:-/run}"
            rm -f "$RUN_ROOT/wlan-recovery/$IFACE.last" "$RUN_ROOT/wlan-recovery/$IFACE.count" "$RUN_ROOT/wlan-recovery/$IFACE.diag" "$RUN_ROOT/wlan-recovery/$IFACE.transient" 2>/dev/null || true
            iw dev "$IFACE" set power_save off 2>/dev/null || true
          elif [ ! -e "$SYSFS_ROOT/class/net/$IFACE/device" ]; then
            exit 0
          fi
          ${recoveryScript} --health || true
          SYSTEMCTL="${pkgs.systemd}/bin/systemctl"
          if [ -n "''${MEDINIX_SYSTEMCTL:-}" ]; then SYSTEMCTL="$MEDINIX_SYSTEMCTL"; fi
          "$SYSTEMCTL" --no-block start medinix-wlan-recovery.service >/dev/null 2>&1 || true
        '';
        resumeCommands = ''
          for p in /sys/class/net/*; do
            [ -d "$p/wireless" ] || [ -e "$p/phy80211" ] || continue
            iface=$(${pkgs.coreutils}/bin/basename "$p")
            ${pkgs.iw}/bin/iw dev "$iface" set power_save off || true
            ${pkgs.iproute2}/bin/ip link set "$iface" up || true
            ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" bssid_ignore clear || true
            ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant -i "$iface" reassociate || true
          done
          SYSTEMCTL="${pkgs.systemd}/bin/systemctl"
          if [ -n "''${MEDINIX_SYSTEMCTL:-}" ]; then SYSTEMCTL="$MEDINIX_SYSTEMCTL"; fi
          "$SYSTEMCTL" --no-block start medinix-wlan-recovery.service || true
        '';
      in
      {
        services.udev.extraRules = lib.mkAfter ''
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iw}/bin/iw dev %k set power_save off"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="${pkgs.iproute2}/bin/ip link set %k up"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="/run/current-system/systemd/bin/systemctl --no-block restart wpa_supplicant.service"
          ACTION=="add", SUBSYSTEM=="net", ENV{DEVTYPE}=="wlan", RUN+="/run/current-system/systemd/bin/systemctl --no-block start medinix-wlan-recovery.service"
        '';

        systemd.tmpfiles.rules = [
          "d /run/wpa_supplicant 0755 wpa_supplicant wpa_supplicant -"
          "d /run/wpa_supplicant/client 2770 root wpa_supplicant -"
        ];

        networking.wireless.extraConfig = lib.mkDefault "ctrl_interface=DIR=/run/wpa_supplicant\n";

        # NixOS bindet networking.wireless.secretsFile zusaetzlich per
        # BindReadOnlyPaths in die wpa_supplicant-Unit. Bei einem Pfad im
        # Credential-Namespace (/run/credentials/<unit>/...) existiert die
        # Quelle im Host-Namespace nicht; systemd bricht dann mit
        # 226/NAMESPACE ab. Die Datei kommt bereits ueber LoadCredentialEncrypted;
        # die Basis-Binds fuer /nix/store und /etc/ bleiben erhalten.
        systemd.services.wpa_supplicant = {
          unitConfig.StartLimitIntervalSec = 0;
          serviceConfig = {
            RuntimeDirectoryPreserve = "yes";
            Restart = "always";
            RestartSec = "2s";
          }
          //
            lib.optionalAttrs
              (lib.hasPrefix "/run/credentials/" (toString (config.networking.wireless.secretsFile or "")))
              {
                BindReadOnlyPaths = lib.mkForce [
                  "/nix/store"
                  "/etc/"
                ];
              };
        };

        # Rechte-/Faehigkeitenmatrix (bewusst schmal):
        # - udev: Geraeteereignis, power_save/link-up nur fuer DEVTYPE=wlan
        # - systemd-networkd: Link/DHCP (Metrik 100/600, generischer Match)
        # - wpa_supplicant: Authentifizierung/PSK, laeuft als eigener Benutzer
        # - networkd-dispatcher: Event-Weiterleitung an das Recovery-Skript
        # - medinix-wlan-recovery.service: root nur fuer Link-/USB-Sysfs-Reset;
        #   CapabilityBoundingSet auf CAP_NET_ADMIN + CAP_DAC_OVERRIDE begrenzt
        #   (wpa_cli-Socket ist wpa_supplicant:wpa_supplicant 0770), Sandbox aktiv.
        systemd.services.medinix-wlan-recovery = {
          description = "mediNix generic WLAN recovery sweep";
          serviceConfig = {
            Type = "simple";
            ExecStart = "${recoveryScript} --watch";
            CapabilityBoundingSet = [
              "CAP_NET_ADMIN"
              "CAP_DAC_OVERRIDE"
            ];
            NoNewPrivileges = true;
            PrivateTmp = true;
            ProtectHome = true;
            ProtectHostname = true;
            ProtectSystem = "strict";
            ReadWritePaths = [ "/run" ];
            ProtectControlGroups = true;
            ProtectKernelModules = true;
            ProtectKernelLogs = true;
            ProtectClock = true;
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_NETLINK"
              "AF_INET"
              "AF_INET6"
            ];
            SystemCallArchitectures = "native";
            UMask = "0077";
          };
        };

        # Kein periodischer Recovery-Timer: Ereignisse (udev, networkd-dispatcher,
        # Resume) starten den Dienst; --watch prueft nur bei fehlendem Internet
        # und vorhandenem WLAN-Adapter einmal pro Minute, bis es wieder geht.
        powerManagement.resumeCommands = resumeCommands;

        services.networkd-dispatcher = {
          enable = true;
          rules."wlan-reset" = {
            onState = [
              "no-carrier"
              "off"
              "dormant"
            ];
            script = resetScript;
          };
          rules."wlan-healthy" = {
            onState = [
              "routable"
              "configured"
            ];
            script = healthyScript;
          };
        };
      }
    ))

  ];
}
