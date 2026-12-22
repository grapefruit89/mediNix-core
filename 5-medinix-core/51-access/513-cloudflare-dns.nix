# ---
# id: "cloudflare-dns"
# kind: module
# num: 513
# title: "Anchor DDNS — wan A + explicit WAN-only CNAMEs (organ of 511)"
# status: active
# anchors: ["least-privilege", "defense-in-depth", "separation-of-concerns", "design-by-contract"]
# upstream: "intern"
# provides: ["ddns"]
# requires: ["service-factory", "ingress-access"]
# ---
# Orchestrator. Spricht NUR mit dem DNS-Provider (Cloudflare) und dem
# Router-Adapter (über medinix._internal.ddns.routerScripts).
# Weiß nichts über Speedport, OpenWrt oder Fritzbox — das ist im Adapter.
#
# Zwei Services:
#   cloudflare-ddns.service           → check (alle ddns.interval, idempotent)
#   cloudflare-ddns-reconnect.service → reconnect (05:00, EIN Reconnect, kein Retry)
#
# Login-Budget Speedport: 1 (reconnect) + N (checks) — kein Polling, keine
# Retry-Schleife im Orchestrator. Adapter macht alles in EINER Login-Session.
{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.medinix;
  ddns = cfg.dns.ddns;
  df = import ../lib/framework.nix { inherit lib; };
  cfIdent = df.deriveIdentity "cloudflare-ddns" 513; # UID 5130, StateDir /var/lib/cloudflare-ddns
  cfStateDir = cfIdent.baseStateDir;
  cfUid = cfIdent.uid;
  domain = if cfg.host.domain != null then cfg.host.domain else cfg.domain;
  zone = if ddns.zone != null then ddns.zone else domain;

  ia = import ../lib/ingress-access.nix { inherit lib; };
  manifest = config.medinix.manifest or { };

  # Cloudflare veroeffentlicht NUR die explizite WAN-Allowlist aus derselben
  # Routenquelle wie 511/515/518: aktive Dienste mit WAN-Klasse UND
  # wanAllowed. Kein Wildcard-CNAME, kein Apex-CNAME, keine LAN-only-Namen.
  routes = ia.routesOf cfg manifest;
  wanRoutes = lib.filterAttrs (_: r: r.wan && r.wanAllowed) routes;
  wanFqdns = lib.unique (lib.concatMap (r: r.domainHosts) (lib.attrValues wanRoutes));
  wanFqdnsStr = builtins.concatStringsSep " " wanFqdns;

  credPath = ddns.cloudflareTokenCredential or null;

  # Vom Router-Adapter bereitgestellte Skripte (siehe router-adapter-speedport.nix).
  # Leer = kein Router-Adapter konfiguriert → check nutzt externen Fallback.
  routerScripts = config.medinix._internal.ddns.routerScripts;
  hasReconnect = routerScripts ? reconnect;

  # ── Der gemeinsame Script-Generator ─────────────────────────────────────
  # Parametrisiert nach "check" oder "reconnect".
  # Generiert den Unit-Script-String inline, damit NixOS Tests den Payload
  # direkt auf c.systemd.services.cloudflare-ddns.script greppen können.
  mkDdnsScript = action: ''
    set -euo pipefail
    ACTION="${action}"

    # ── 1. IP vom Adapter holen ────────────────────────────────────────────
    if [ "$ACTION" = "reconnect" ]; then
      ${
        if hasReconnect then
          ''
            if ! WAN_IP=$("${routerScripts.reconnect}"); then
              echo "FATAL: router-adapter reconnect failed" >&2
              exit 1
            fi
          ''
        else
          ''
            echo "FATAL: reconnect requested but no router adapter configured" >&2
            exit 1
          ''
      }
    else
      ${
        if routerScripts ? check then
          ''
            if ! WAN_IP=$("${routerScripts.check}"); then
              echo "FATAL: router-adapter check failed" >&2
              exit 1
            fi
          ''
        else if ddns.wanIp.provider == "command" then
          ''
            ${ddns.wanIp.command or ""}
            if [ -z "''${WAN_IP:-}" ]; then
              echo "FATAL: custom command did not set WAN_IP" >&2
              exit 1
            fi
          ''
        else
          ''
            # Fallback: externe IP-Ermittlung
            WAN_IP=""
            for url in https://ifconfig.me https://api.ipify.org; do
              candidate=$(curl -s4 --fail-with-body --connect-timeout 5 --max-time 10 "$url" || true)
              if printf '%s' "$candidate" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
                WAN_IP="$candidate"
                break
              fi
            done
            if [ -z "$WAN_IP" ]; then
              echo "FATAL: no WAN IP from external providers" >&2
              exit 1
            fi
          ''
      }
    fi

    # ── 2. IP validieren (doppelt — Adapter hat schon validiert) ────────────
    if ! printf '%s' "$WAN_IP" | grep -Eq '^(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])){3}$'; then
      echo "FATAL: invalid IPv4: '$WAN_IP'" >&2
      exit 1
    fi
    case "$WAN_IP" in
      0.*|10.*|127.*|169.254.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*)
        echo "FATAL: non-public IPv4: $WAN_IP" >&2
        exit 1
        ;;
    esac

    # ── 2b. Gegenprobe: gemeldete IP vs. beobachtete oeffentliche IP ────────
    # Ersetzt die Stale-History-Pruefung aus Nix-Grok (dort: ddclient's
    # updates.json) ohne deren Cache: mediNix liest keinen Verlauf, sondern
    # vergleicht den GEMELDETEN Wert mit einem unabhaengigen Beobachter. Drift
    # wird dadurch laut (OnFailure -> ntfy), statt still einen falschen
    # A-Record zu schreiben — der Fall, den ein Router-Cache erzeugt.
    # Kein Beobachter erreichbar = nur Warnung: ein Netzproblem darf den Sync
    # nicht blockieren. Abschaltbar ueber dns.ddns.wanIp.verify = false.
    if [ "${if ddns.wanIp.verify then "1" else "0"}" = "1" ]; then
      OBSERVED=""
      for url in https://ifconfig.me/ip https://api.ipify.org; do
        candidate=$(curl -s4 --fail-with-body --connect-timeout 5 --max-time 10 "$url" || true)
        if printf '%s' "$candidate" | grep -Eq '^(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])){3}$'; then
          OBSERVED="$candidate"
          break
        fi
      done
      if [ -z "$OBSERVED" ]; then
        echo "WARN: verify aktiv, aber kein Beobachter erreichbar — Gegenprobe uebersprungen" >&2
      elif [ "$OBSERVED" != "$WAN_IP" ]; then
        echo "FATAL: IP-Drift — Adapter meldet $WAN_IP, beobachtet $OBSERVED. Kein DNS-Schreibvorgang." >&2
        exit 1
      else
        echo "Gegenprobe OK: $WAN_IP == beobachtet"
      fi
    fi

    echo "Adapter $ACTION delivered WAN_IP=$WAN_IP"

    # ── 3. Cloudflare-Update ────────────────────────────────────────────────
    ZONE="${zone}"
    WAN_NAMES="${wanFqdnsStr}"

    if [ -z "''${CREDENTIALS_DIRECTORY:-}" ] || [ ! -f "$CREDENTIALS_DIRECTORY/cf-ddns-token" ]; then
      echo "FATAL: sealed cf-ddns-token missing." >&2
      exit 1
    fi
    TOKEN_FILE="$CREDENTIALS_DIRECTORY/cf-ddns-token"

    if grep -q "^CF_DNS_API_TOKEN=" "$TOKEN_FILE"; then
      TOKEN=$(grep "^CF_DNS_API_TOKEN=" "$TOKEN_FILE" | cut -d'=' -f2-)
    elif grep -q "^CF_API_TOKEN=" "$TOKEN_FILE"; then
      TOKEN=$(grep "^CF_API_TOKEN=" "$TOKEN_FILE" | cut -d'=' -f2-)
    else
      TOKEN=$(cat "$TOKEN_FILE")
    fi

    (umask 077; printf '%s' "$TOKEN" > "$RUNTIME_DIRECTORY/cf-token")
    AUTH=(--variable token@"$RUNTIME_DIRECTORY/cf-token" --expand-header "Authorization: Bearer {{token:trim}}")
    unset TOKEN

    cf() {
      local method="$1" url="$2" data="''${3:-}"
      if [ -n "$data" ]; then
        curl -s --fail-with-body --connect-timeout 5 --max-time 20 "''${AUTH[@]}" -X "$method" "$url" \
          -H "Content-Type: application/json" \
          --data "$data"
      else
        curl -s --fail-with-body --connect-timeout 5 --max-time 20 "''${AUTH[@]}" -X "$method" "$url" \
          -H "Content-Type: application/json"
      fi
    }

    cf_error() {
      printf '%s' "$1" | jq -r '(.errors // []) | map(.message // tostring) | join("; ")' 2>/dev/null || true
    }

    MARKER="managed-by=mediNix-core/513"

    ZONE_RESPONSE=$(cf GET "https://api.cloudflare.com/client/v4/zones?name=$ZONE" || true)
    if ! printf '%s' "$ZONE_RESPONSE" | jq -e '.success == true' >/dev/null 2>&1; then
      echo "FATAL: Cloudflare zone lookup for $ZONE failed: $(cf_error "$ZONE_RESPONSE")" >&2
      exit 1
    fi
    ZONE_ID=$(printf '%s' "$ZONE_RESPONSE" | jq -r --arg zone "$ZONE" '[.result[] | select(.name == $zone and .status == "active")] | if length == 1 then .[0].id else empty end')
    if [ -z "$ZONE_ID" ] || [ "$ZONE_ID" = "null" ]; then
      echo "FATAL: expected exactly one active Cloudflare zone for $ZONE." >&2
      exit 1
    fi

    update_record() {
      local record_name="$1"
      local rtype="$2"
      local content="$3"
      local proxied="false"

      echo "Ensuring $record_name $rtype -> $content"

      local search_types="A AAAA CNAME"
      for stype in $search_types; do
        if [ "$stype" = "$rtype" ]; then continue; fi
        local records
        if ! records=$(cf GET "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$stype"); then
          echo "FATAL: Cloudflare lookup failed for $record_name $stype." >&2
          exit 1
        fi
        if ! printf '%s' "$records" | jq -e '.success == true' >/dev/null 2>&1; then
          echo "FATAL: Cloudflare lookup failed for $record_name $stype: $(cf_error "$records")" >&2
          exit 1
        fi
        local foreign_id
        foreign_id=$(printf '%s' "$records" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment != $marker)][0].id // empty')
        if [ -n "$foreign_id" ]; then
          echo "FATAL: foreign $stype record exists for $record_name — refusing to touch it." >&2
          exit 1
        fi
        for id in $(printf '%s' "$records" | jq -r --arg marker "$MARKER" '.result[] | select(.comment == $marker) | .id'); do
          echo "  Deleting conflicting $stype $id"
          cf DELETE "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$id" > /dev/null
        done
      done

      local record_info
      if ! record_info=$(cf GET "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$rtype"); then
        echo "FATAL: Cloudflare lookup failed for $record_name $rtype." >&2
        exit 1
      fi
      if ! printf '%s' "$record_info" | jq -e '.success == true' >/dev/null 2>&1; then
        echo "FATAL: Cloudflare lookup failed for $record_name $rtype: $(cf_error "$record_info")" >&2
        exit 1
      fi
      local foreign_id
      foreign_id=$(printf '%s' "$record_info" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment != $marker)][0].id // empty')
      if [ -n "$foreign_id" ]; then
        echo "FATAL: foreign $rtype record exists for $record_name — refusing to overwrite it." >&2
        exit 1
      fi
      local own_count
      own_count=$(printf '%s' "$record_info" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment == $marker)] | length')
      if [ "$own_count" -gt 1 ]; then
        echo "FATAL: multiple managed $rtype records exist for $record_name — refusing to guess." >&2
        exit 1
      fi
      local record_id current_content current_proxied
      record_id=$(printf '%s' "$record_info" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment == $marker)][0].id // empty')
      current_content=$(printf '%s' "$record_info" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment == $marker)][0].content // empty')
      current_proxied=$(printf '%s' "$record_info" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment == $marker)][0].proxied // false')

      local payload
      payload=$(jq -n \
        --arg type "$rtype" \
        --arg name "$record_name" \
        --arg content "$content" \
        --argjson proxied "$proxied" \
        --arg marker "$MARKER" \
        '{type:$type,name:$name,content:$content,ttl:1,proxied:$proxied,comment:$marker}')

      if [ -z "$record_id" ]; then
        echo "  Creating..."
        echo "$payload" | jq -c . >/dev/null
        cf POST "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records" "$payload" | jq -e '.success' > /dev/null
      elif [ "$current_content" != "$content" ] || [ "$current_proxied" != "false" ]; then
        echo "  Updating ($current_content proxied=$current_proxied)..."
        cf PUT "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$record_id" "$payload" | jq -e '.success' > /dev/null
      else
        echo "  Already correct."
      fi
    }

    update_record "wan.$ZONE" "A" "$WAN_IP"
    for host in $WAN_NAMES; do
      [ -z "$host" ] && continue
      update_record "$host" "CNAME" "wan.$ZONE"
    done

    # Alte managed-by=mediNix-core/513-Records (Wildcard-CNAME, Apex-CNAME,
    # LAN-only- oder entfernte Dienste) aufraeumen. Nur eigene A/AAAA/CNAME,
    # nie _acme-challenge-TXT, mit Loeschlimit pro Lauf.
    DESIRED=" wan.$ZONE $WAN_NAMES "
    MANAGED=$(cf GET "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?per_page=100")
    echo "$MANAGED" | jq -e '.success' > /dev/null
    STALE_TSV=$(echo "$MANAGED" | jq -r --arg marker "$MARKER" --arg desired "$DESIRED" '
      ($desired | split(" ") | map(select(length > 0))) as $want
      | .result[]
      | select(.comment == $marker)
      | select(.type == "A" or .type == "AAAA" or .type == "CNAME")
      | select((.name | startswith("_acme-challenge")) | not)
      | select(.name as $n | ($want | index($n)) == null)
      | [.id, .name, .type] | @tsv')
    STALE_COUNT=$(printf '%s\n' "$STALE_TSV" | grep -c . || true)
    if [ "$STALE_COUNT" -gt 20 ]; then
      echo "FATAL: mehr als 20 verwaiste managed DNS-Records ($STALE_COUNT) — Abbruch statt Massenloeschung." >&2
      exit 1
    fi
    while IFS=$'\t' read -r rid rname rtype; do
      [ -z "''${rid:-}" ] && continue
      echo "  Pruning stale $rtype $rname ($rid)"
      cf DELETE "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$rid" | jq -e '.success' > /dev/null
    done <<< "$STALE_TSV"

    echo "DDNS anchor sync completed."
  '';

in
{
  imports = [ ../lib/router-adapter-speedport.nix ];

  options.medinix._internal.ddns.routerScripts = lib.mkOption {
    type = lib.types.attrsOf lib.types.path;
    default = { };
    internal = true;
    description = ''
      Vom Router-Adapter (z. B. router-adapter-speedport.nix) bereitgestellte
      Skripte. Schlüssel "check" und "reconnect". Leer = kein Router-Adapter.
    '';
  };

  config = lib.mkMerge [
    {
      medinix.manifest.cloudflare-dns = {
        enable = cfg.enable && cfg.dns.mode == "standalone" && ddns.enable;
        num = 513;
        unitName = "cloudflare-ddns";
        transport = "none";
        stateMode = "stateless";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        hasDaemon = false;
        ui = {
          title = "Cloudflare DDNS";
          description = "WAN-A-Anker + explizite WAN-CNAMEs";
          icon = "cloudflare";
          group = "Security";
          showOnLanding = false;
        };
        monitoring = {
          enable = false;
        };
        ops = {
          priority = "high";
          ramBudget = "64M";
          notes = "DDNS-Orchestrator fuer Cloudflare (getrennt vom ACME-Token).";
        };
        sources = {
          upstream = "https://developers.cloudflare.com/dns/manage-dns-records/";
          repo = "https://github.com/cloudflare/cloudflare-go";
        };
      };
    }
    (lib.mkIf (cfg.enable && cfg.dns.mode == "standalone" && ddns.enable) {

      assertions = [
        {
          assertion = credPath != null;
          message = ''
            [mediNix/513] DDNS is on but no dedicated Cloudflare credential was set.
            Set dns.ddns.cloudflareTokenCredential (its OWN token, NOT the ACME one).
            dns.ddns.tokenFile is not accepted. Ref: ADR-51.
          '';
        }
        {
          assertion = (ddns.tokenFile or null) == null;
          message = ''
            [mediNix/513] dns.ddns.tokenFile is rejected. Seal the token with
            systemd-creds and point acmeCredential / cloudflareTokenCredential
            at the .cred blob.
          '';
        }
        {
          assertion = zone != null;
          message = ''
            [mediNix/513] DDNS is enabled but neither dns.ddns.zone nor medinix.domain is set.
            Ref: ADR-51
          '';
        }
        {
          assertion = ddns.wanIp.provider != "command" || ddns.wanIp.command != null;
          message = "[mediNix/513] wanIp.provider = \"command\" requires wanIp.command != null.";
        }
        {
          assertion = ddns.wanIp.provider != "speedport" || hasReconnect;
          message = ''
            [mediNix/513] wanIp.provider = "speedport", aber kein Router-Adapter
            aktiv. Bitte router-adapter-speedport.nix importieren.
          '';
        }
      ];

      # ── Drift-Check (alle ddns.interval) ──────────────────────────────────
      systemd.services.cloudflare-ddns = lib.mkMerge [
        ((import ../lib/service-factory.nix { inherit lib config pkgs; }) {
          name = "cloudflare-ddns";
          uid = cfUid;
          profile = "network";
          stateDir = cfStateDir;
          hardeningOnly = true;
          extraConfig = {
            Type = "oneshot";
            RuntimeDirectoryMode = "0700";
            NoExecPaths = [ "/" ];
            ExecPaths = [ "/nix/store" ];
          }
          //
            lib.optionalAttrs
              (
                (credPath != null)
                || (ddns.wanIp.provider == "speedport" && ddns.wanIp.speedportPasswordCredential != null)
              )
              {
                LoadCredentialEncrypted =
                  (lib.optional (credPath != null) "cf-ddns-token:${credPath}")
                  ++ (lib.optional (
                    ddns.wanIp.provider == "speedport" && ddns.wanIp.speedportPasswordCredential != null
                  ) "speedport-password:${ddns.wanIp.speedportPasswordCredential}");
              };
        })
        {
          description = "mediNix 513 DDNS — drift check";
          wantedBy = [ "multi-user.target" ];
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];

          path = [
            pkgs.curl
            pkgs.jq
            pkgs.iproute2
            pkgs.gawk
            pkgs.gnugrep
          ];

          script = mkDdnsScript "check";

          unitConfig = {
            OnFailure = [ "alert-ntfy@%p.service" ];
          };

          serviceConfig = {
            # BEWUSST kein Restart: verhindert Lockout/Retry-Sturm bei Router- oder CF-Ausfall.
            # Fehlschlag → ntfy (OnFailure). Der naechste Intervall-Timer prueft erneut.
            Restart = "no";
            TimeoutStartSec = "120s";
          };
        }
      ];

      # ── Zwangstrennung (05:00, nur mit Router-Adapter) ────────────────────
      systemd.services.cloudflare-ddns-reconnect = lib.mkIf hasReconnect (
        lib.mkMerge [
          ((import ../lib/service-factory.nix { inherit lib config pkgs; }) {
            name = "cloudflare-ddns-reconnect";
            uid = cfUid;
            profile = "network";
            stateDir = cfStateDir;
            hardeningOnly = true;
            extraConfig = {
              Type = "oneshot";
              RuntimeDirectoryMode = "0700";
              NoExecPaths = [ "/" ];
              ExecPaths = [ "/nix/store" ];
              # Kein Parallel-Check — sonst zwei CF-Calls mit evtl. verschiedenen IPs.
              Conflicts = [ "cloudflare-ddns.service" ];
            }
            // lib.optionalAttrs ((credPath != null) || (ddns.wanIp.speedportPasswordCredential != null)) {
              LoadCredentialEncrypted =
                (lib.optional (credPath != null) "cf-ddns-token:${credPath}")
                ++ (lib.optional (
                  ddns.wanIp.speedportPasswordCredential != null
                ) "speedport-password:${ddns.wanIp.speedportPasswordCredential}");
            };
          })
          {
            description = "mediNix 513 DDNS — forced reconnect at 05:00";
            wantedBy = [ ]; # nur per Timer
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];

            path = [
              pkgs.curl
              pkgs.jq
              pkgs.iproute2
              pkgs.gawk
              pkgs.gnugrep
            ];

            script = mkDdnsScript "reconnect";

            unitConfig = {
              OnFailure = [ "alert-ntfy@%p.service" ];
            };

            serviceConfig = {
              # BEWUSST kein Restart: verhindert Doppel-Reconnect bei CF-Fehler.
              # Fehlschlag → ntfy (OnFailure). 4h-Check zieht IP später nach.
              Restart = "no";
              TimeoutStartSec = "180s";
            };
          }
        ]
      );

      # ── Timer ─────────────────────────────────────────────────────────────
      systemd.timers.cloudflare-ddns = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnUnitActiveSec = ddns.interval;
          OnBootSec = "5m";
          Persistent = true;
        };
      };

      systemd.timers.cloudflare-ddns-reconnect = lib.mkIf hasReconnect {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = ddns.reconnect.time;
          Persistent = false; # NICHT nachholen
          AccuracySec = "1s";
        };
      };

      # ── User/Group/StateDir ──────────────────────────────────────────────
      users.groups.cloudflare-ddns = {
        gid = cfUid;
      };
      users.users.cloudflare-ddns = {
        uid = cfUid;
        group = "cloudflare-ddns";
        isSystemUser = true;
        home = cfStateDir;
        createHome = true;
      };

      medinix.factoryUnits."cloudflare-ddns" = {
        uid = cfUid;
        stateDir = cfStateDir;
      };
    })
  ];
}
