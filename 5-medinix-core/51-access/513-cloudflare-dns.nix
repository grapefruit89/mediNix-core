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
# Orchestrator. Talks ONLY to the DNS provider (Cloudflare) and the router
# adapter (via medinix._internal.ddns.routerScripts). Knows nothing about
# Speedport, OpenWrt or Fritzbox — that lives in the adapter.
#
# Two services:
#   cloudflare-ddns.service           -> check (every ddns.interval, idempotent)
#   cloudflare-ddns-reconnect.service -> reconnect (05:00, ONE reconnect, no retry)
#
# Speedport login budget: 1 (reconnect) + N (checks) — no polling, no retry
# loop in the orchestrator. The adapter does everything in ONE login session.
#
# IPv4-only (decision 2026-12-26, issue #42): 513 publishes exclusively the
# A anchor and explicit CNAMEs. AAAA are not published; existing
# managed-by=mediNix-core/513 AAAA records are deliberately removed by the
# prune. WAN IPv6 is reconsidered only with a concrete need (e.g. no public
# IPv4/CGNAT); LAN IPv6 is independent of this.
# References: `5-medinix-core/51-access/511-caddy.nix`,
# `5-medinix-core/lib/router-adapter-speedport.nix`.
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

  # Cloudflare publishes ONLY the explicit WAN allowlist from the same
  # route source as 511/515/518: active services with WAN class AND
  # wanAllowed. No wildcard CNAME, no apex CNAME, no LAN-only names.
  routes = ia.routesOf cfg manifest;
  wanRoutes = lib.filterAttrs (_: r: r.wan && r.wanAllowed) routes;
  wanFqdns = lib.unique (lib.concatMap (r: r.domainHosts) (lib.attrValues wanRoutes));
  wanFqdnsStr = builtins.concatStringsSep " " wanFqdns;

  credPath = ddns.cloudflareTokenCredential or null;

  # Scripts provided by the router adapter (see router-adapter-speedport.nix).
  # Empty = no router adapter configured, check uses the external fallback.
  routerScripts = config.medinix._internal.ddns.routerScripts;
  hasReconnect = routerScripts ? reconnect;
  ddnsActive = cfg.enable && cfg.dns.mode == "standalone" && ddns.enable;

  # Shared script generator, parameterised by "check" or "reconnect".
  # It stays in the scaffold let (not extracted to lib/ddns-render.nix):
  # the flake checks grep the payload directly on
  # c.systemd.services.cloudflare-ddns.script, and an extraction would add
  # generated-map/index churn for no behaviour change. Revisit if a second
  # consumer appears.
  mkDdnsScript = action: ''
    set -euo pipefail
    ACTION="${action}"

    # 1. Get the IP from the adapter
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
            # Fallback: external IP lookup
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

    # 2. Validate the IP (again — the adapter already validated)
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

    # 2b. Cross-check: reported IP vs. observed public IP. Replaces the
    # stale-history check from Nix-Grok (ddclient's updates.json) without
    # its cache: mediNix reads no history, it compares the REPORTED value
    # with an independent observer. Drift gets loud (OnFailure -> ntfy)
    # instead of silently writing a wrong A record — the router-cache case.
    # No observer reachable = warning only: a network problem must not
    # block the sync. Disable via dns.ddns.wanIp.verify = false.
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
        echo "WARN: verify active but no observer reachable — cross-check skipped" >&2
      elif [ "$OBSERVED" != "$WAN_IP" ]; then
        echo "FATAL: IP drift — adapter reports $WAN_IP, observed $OBSERVED. No DNS write." >&2
        exit 1
      else
        echo "Cross-check OK: $WAN_IP == observed"
      fi
    fi

    echo "Adapter $ACTION delivered WAN_IP=$WAN_IP"

    # 3. Cloudflare update
    ZONE="${zone}"
    WAN_NAMES="${wanFqdnsStr}"
    # Dry run (#32): print the plan only, write nothing. Option
    # medinix.dns.ddns.dryRun, overridable per run via DDNS_DRY_RUN=1.
    DRY_RUN_DEFAULT="${if ddns.dryRun then "1" else "0"}"
    DRY_RUN="''${DDNS_DRY_RUN:-$DRY_RUN_DEFAULT}"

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

    # Cloudflare call with status handling and bounded retry (#32):
    # - 429 is retried with retry-after (capped), also for writes
    #   (rejected request, nothing applied).
    # - GET is retried in a bounded way on 5xx/network errors.
    # - Writes are NOT retried on 5xx (POST is not idempotent); the next
    #   timer run tries again.
    # Output is always the response body; exit != 0 on final failure so
    # callers can print the Cloudflare error message.
    cf() {
      local method="$1" url="$2" data="''${3:-}"
      local attempt=1 max_attempts=3
      local body status headers retry_after wait_s curl_rc retryable
      headers="$RUNTIME_DIRECTORY/cf-headers"
      while true; do
        : > "$headers"
        if [ -n "$data" ]; then
          body=$(curl -s --connect-timeout 5 --max-time 20 -D "$headers" -w '\n%{http_code}' "''${AUTH[@]}" -X "$method" "$url" \
            -H "Content-Type: application/json" \
            --data "$data") && curl_rc=0 || curl_rc=$?
        else
          body=$(curl -s --connect-timeout 5 --max-time 20 -D "$headers" -w '\n%{http_code}' "''${AUTH[@]}" -X "$method" "$url" \
            -H "Content-Type: application/json") && curl_rc=0 || curl_rc=$?
        fi
        status=$(printf '%s' "$body" | tail -n 1)
        body=$(printf '%s' "$body" | sed '$d')
        case "$status" in
          ""|*[!0-9]*) status=000 ;;
        esac
        if [ "$curl_rc" -eq 0 ] && [ "$status" -ge 200 ] && [ "$status" -lt 300 ]; then
          printf '%s' "$body"
          return 0
        fi
        retryable=0
        if [ "$status" = "429" ]; then
          retryable=1
        fi
        if [ "$method" = "GET" ] && { [ "$status" -ge 500 ] || [ "$curl_rc" -ne 0 ]; }; then
          retryable=1
        fi
        if [ "$retryable" -eq 1 ] && [ "$attempt" -lt "$max_attempts" ]; then
          retry_after=$(grep -i '^retry-after:' "$headers" | tail -n 1 | tr -dc '0-9' || true)
          if [ -n "$retry_after" ]; then
            wait_s="$retry_after"
          else
            wait_s=$((attempt * 2))
          fi
          # Do not sit out a long retry-after: protect TimeoutStartSec and
          # leave the retry to the next timer run.
          if [ "$wait_s" -le 30 ]; then
            echo "WARN: Cloudflare $method HTTP $status (attempt $attempt/$max_attempts), retry in ''${wait_s}s" >&2
            sleep "$wait_s"
            attempt=$((attempt + 1))
            continue
          fi
        fi
        printf '%s' "$body"
        return 1
      done
    }

    cf_error() {
      printf '%s' "$1" | jq -r '(.errors // []) | map(((.code // "?") | tostring) + ": " + (.message // tostring)) | join("; ")' 2>/dev/null || true
    }

    # Write access with an error message instead of a silent jq failure (#32).
    cf_checked() {
      local desc="$1"
      shift
      local out
      if ! out=$(cf "$@"); then
        echo "FATAL: $desc failed: $(cf_error "$out")" >&2
        exit 1
      fi
      if ! printf '%s' "$out" | jq -e '.success == true' >/dev/null 2>&1; then
        echo "FATAL: $desc failed: $(cf_error "$out")" >&2
        exit 1
      fi
      printf '%s' "$out"
    }

    # Read all pages of a list API (#32): cleanup and name lookups must
    # not stop at per_page=100, or stale records beyond page 1 remain and
    # the delete limit only sees a slice.
    cf_list_all() {
      local base_url="$1" desc="$2"
      local page=1 total_pages=1 merged='[]' response sep='?'
      case "$base_url" in
        *'?'*) sep='&' ;;
      esac
      while [ "$page" -le "$total_pages" ]; do
        if ! response=$(cf GET "$base_url''${sep}per_page=100&page=$page"); then
          echo "FATAL: $desc failed: $(cf_error "$response")" >&2
          return 1
        fi
        if ! printf '%s' "$response" | jq -e '.success == true' >/dev/null 2>&1; then
          echo "FATAL: $desc failed: $(cf_error "$response")" >&2
          return 1
        fi
        merged=$(printf '%s' "$response" | jq -c --argjson acc "$merged" '$acc + .result')
        total_pages=$(printf '%s' "$response" | jq -r '.result_info.total_pages // 1')
        if [ "$total_pages" -gt 100 ]; then
          echo "FATAL: $desc reports $total_pages pages — aborting instead of unbounded pagination." >&2
          return 1
        fi
        page=$((page + 1))
      done
      printf '%s' "$merged" | jq -c '{success: true, result: .}'
    }

    MARKER="managed-by=mediNix-core/513"

    if ! ZONE_RESPONSE=$(cf GET "https://api.cloudflare.com/client/v4/zones?name=$ZONE"); then
      echo "FATAL: Cloudflare zone lookup for $ZONE failed: $(cf_error "$ZONE_RESPONSE") (check the token scope: Zone:DNS:Edit + Zone:Read, this zone only)" >&2
      exit 1
    fi
    if ! printf '%s' "$ZONE_RESPONSE" | jq -e '.success == true' >/dev/null 2>&1; then
      echo "FATAL: Cloudflare zone lookup for $ZONE failed: $(cf_error "$ZONE_RESPONSE")" >&2
      exit 1
    fi
    ZONE_ID=$(printf '%s' "$ZONE_RESPONSE" | jq -r --arg zone "$ZONE" '[.result[] | select(.name == $zone and .status == "active")] | if length == 1 then .[0].id else empty end')
    if [ -z "$ZONE_ID" ] || [ "$ZONE_ID" = "null" ]; then
      echo "FATAL: expected exactly one active Cloudflare zone for $ZONE." >&2
      exit 1
    fi

    # Plan/apply split (#32): first the complete change set is read and
    # checked (foreign records, stale limit), then it goes out as ONE
    # batch call. Cloudflare runs deletes -> patches -> posts atomically;
    # an error means no partial change.
    PLAN_DELETES='[]'
    PLAN_PATCHES='[]'
    PLAN_POSTS='[]'

    plan_delete() {
      PLAN_DELETES=$(printf '%s' "$PLAN_DELETES" | jq -c --arg id "$1" \
        'if any(.[]; .id == $id) then . else . + [{id: $id}] end')
    }

    plan_record() {
      local record_name="$1"
      local rtype="$2"
      local content="$3"
      local proxied="false"

      echo "Ensuring $record_name $rtype -> $content"

      local search_types="A AAAA CNAME"
      for stype in $search_types; do
        if [ "$stype" = "$rtype" ]; then continue; fi
        local records
        if ! records=$(cf_list_all "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$stype" "Cloudflare lookup for $record_name $stype"); then
          exit 1
        fi
        local foreign_id
        foreign_id=$(printf '%s' "$records" | jq -r --arg marker "$MARKER" '[.result[] | select(.comment != $marker)][0].id // empty')
        if [ -n "$foreign_id" ]; then
          echo "FATAL: foreign $stype record exists for $record_name — refusing to touch it." >&2
          exit 1
        fi
        for id in $(printf '%s' "$records" | jq -r --arg marker "$MARKER" '.result[] | select(.comment == $marker) | .id'); do
          echo "  Plan: delete conflicting $stype $record_name ($id)"
          plan_delete "$id"
        done
      done

      local record_info
      if ! record_info=$(cf_list_all "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$record_name&type=$rtype" "Cloudflare lookup for $record_name $rtype"); then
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
        echo "  Plan: create $rtype $record_name -> $content"
        PLAN_POSTS=$(printf '%s' "$PLAN_POSTS" | jq -c --argjson rec "$payload" '. + [$rec]')
      elif [ "$current_content" != "$content" ] || [ "$current_proxied" != "false" ]; then
        echo "  Plan: PATCH $rtype $record_name ($current_content proxied=$current_proxied) -> $content"
        # PATCH instead of PUT (#32): unspecified fields (settings, tags)
        # are kept instead of falling back to defaults.
        local patch_payload
        patch_payload=$(jq -n \
          --arg id "$record_id" \
          --arg content "$content" \
          --argjson proxied "$proxied" \
          --arg marker "$MARKER" \
          '{id:$id,content:$content,ttl:1,proxied:$proxied,comment:$marker}')
        PLAN_PATCHES=$(printf '%s' "$PLAN_PATCHES" | jq -c --argjson rec "$patch_payload" '. + [$rec]')
      else
        echo "  Already correct."
      fi
    }

    plan_record "wan.$ZONE" "A" "$WAN_IP"
    for host in $WAN_NAMES; do
      [ -z "$host" ] && continue
      plan_record "$host" "CNAME" "wan.$ZONE"
    done

    # Clean up old managed-by=mediNix-core/513 records (wildcard CNAME,
    # apex CNAME, LAN-only or removed services). Only own A/AAAA/CNAME,
    # never _acme-challenge TXT, with a delete limit per run.
    DESIRED=" wan.$ZONE $WAN_NAMES "
    if ! MANAGED=$(cf_list_all "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records" "Cloudflare managed-record list"); then
      exit 1
    fi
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
      echo "FATAL: more than 20 orphaned managed DNS records ($STALE_COUNT) — aborting instead of mass deletion." >&2
      exit 1
    fi
    while IFS=$'\t' read -r rid rname rtype; do
      [ -z "''${rid:-}" ] && continue
      echo "  Plan: prune stale $rtype $rname ($rid)"
      plan_delete "$rid"
    done <<< "$STALE_TSV"

    # Apply: one atomic batch instead of many single calls (#32).
    PLAN=$(jq -n \
      --argjson deletes "$PLAN_DELETES" \
      --argjson patches "$PLAN_PATCHES" \
      --argjson posts "$PLAN_POSTS" \
      '{deletes:$deletes,patches:$patches,posts:$posts}')
    PLAN_COUNTS=$(printf '%s' "$PLAN" | jq -r '"\(.deletes | length) \(.patches | length) \(.posts | length)"')
    read -r N_DELETES N_PATCHES N_POSTS <<< "$PLAN_COUNTS"
    # Free-plan limit of the batch API: 200 records per action.
    if [ "$N_DELETES" -gt 200 ] || [ "$N_PATCHES" -gt 200 ] || [ "$N_POSTS" -gt 200 ]; then
      echo "FATAL: DDNS plan too large for one batch (deletes=$N_DELETES patches=$N_PATCHES posts=$N_POSTS, limit 200/action)." >&2
      exit 1
    fi
    if [ "$N_DELETES" -eq 0 ] && [ "$N_PATCHES" -eq 0 ] && [ "$N_POSTS" -eq 0 ]; then
      echo "DDNS plan is empty — nothing to change."
    elif [ "$DRY_RUN" = "1" ]; then
      echo "DRY-RUN: would apply deletes=$N_DELETES patches=$N_PATCHES posts=$N_POSTS:"
      printf '%s\n' "$PLAN" | jq .
      echo "DRY-RUN: nothing was written."
    else
      echo "Applying DDNS batch: deletes=$N_DELETES patches=$N_PATCHES posts=$N_POSTS"
      cf_checked "Applying DDNS batch" POST "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/batch" "$PLAN" > /dev/null
    fi

    echo "DDNS anchor sync completed."
  '';
in
{
  # _0 foundation
  imports = [ ../lib/router-adapter-speedport.nix ];

  options.medinix._internal.ddns.routerScripts = lib.mkOption {
    type = lib.types.attrsOf lib.types.path;
    default = { };
    internal = true;
    description = ''
      Scripts provided by the router adapter (e.g.
      router-adapter-speedport.nix). Keys "check" and "reconnect".
      Empty = no router adapter.
    '';
  };

  # _1 access
  config = lib.mkMerge [
    {
      medinix.manifest.cloudflare-dns = {
        enable = ddnsActive;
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
          description = "WAN A anchor + explicit WAN CNAMEs";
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
          notes = "DDNS orchestrator for Cloudflare (separate from the ACME token).";
        };
        sources = {
          upstream = "https://developers.cloudflare.com/dns/manage-dns-records/";
          repo = "https://github.com/cloudflare/cloudflare-go";
        };
      };
    }

    (lib.mkIf ddnsActive {
      medinix.factoryUnits."cloudflare-ddns" = {
        uid = cfUid;
        stateDir = cfStateDir;
      };

      # Drift check (every ddns.interval). Credential loading lives in
      # the security section below, RuntimeDirectoryMode in maintenance.
      systemd.services.cloudflare-ddns = lib.mkMerge [
        ((import ../lib/service-factory.nix { inherit lib config pkgs; }) {
          name = "cloudflare-ddns";
          uid = cfUid;
          profile = "network";
          stateDir = cfStateDir;
          hardeningOnly = true;
          extraConfig = {
            Type = "oneshot";
            NoExecPaths = [ "/" ];
            ExecPaths = [ "/nix/store" ];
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
            pkgs.gnused
            pkgs.coreutils
          ];

          script = mkDdnsScript "check";

          unitConfig = {
            OnFailure = [ "alert-ntfy@%p.service" ];
          };

          serviceConfig = {
            # Deliberately no restart: prevents lockout/retry storms on
            # router or Cloudflare failure. Failure -> ntfy (OnFailure).
            # The next interval timer checks again.
            Restart = "no";
            TimeoutStartSec = "120s";
          };
        }
      ];

      systemd.timers.cloudflare-ddns = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnUnitActiveSec = ddns.interval;
          OnBootSec = "5m";
          Persistent = true;
        };
      };
    })

    (lib.mkIf (ddnsActive && hasReconnect) {
      # Forced reconnect (05:00, only with a router adapter).
      systemd.services.cloudflare-ddns-reconnect = lib.mkMerge [
        ((import ../lib/service-factory.nix { inherit lib config pkgs; }) {
          name = "cloudflare-ddns-reconnect";
          uid = cfUid;
          profile = "network";
          stateDir = cfStateDir;
          hardeningOnly = true;
          extraConfig = {
            Type = "oneshot";
            NoExecPaths = [ "/" ];
            ExecPaths = [ "/nix/store" ];
            # No parallel check — otherwise two Cloudflare calls with
            # possibly different IPs.
            Conflicts = [ "cloudflare-ddns.service" ];
          };
        })
        {
          description = "mediNix 513 DDNS — forced reconnect at 05:00";
          wantedBy = [ ]; # timer only
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];

          path = [
            pkgs.curl
            pkgs.jq
            pkgs.iproute2
            pkgs.gawk
            pkgs.gnugrep
            pkgs.gnused
            pkgs.coreutils
          ];

          script = mkDdnsScript "reconnect";

          unitConfig = {
            OnFailure = [ "alert-ntfy@%p.service" ];
          };

          serviceConfig = {
            # Deliberately no restart: prevents double reconnects on
            # Cloudflare failure. Failure -> ntfy (OnFailure). The 4h
            # check catches up later.
            Restart = "no";
            TimeoutStartSec = "180s";
          };
        }
      ];

      systemd.timers.cloudflare-ddns-reconnect = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = ddns.reconnect.time;
          Persistent = false; # do NOT catch up
          AccuracySec = "1s";
        };
      };
    })

    # _2 security
    (lib.mkIf ddnsActive {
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

      systemd.services.cloudflare-ddns.serviceConfig.LoadCredentialEncrypted =
        lib.optional (credPath != null) "cf-ddns-token:${credPath}"
        ++ lib.optional (
          ddns.wanIp.provider == "speedport" && ddns.wanIp.speedportPasswordCredential != null
        ) "speedport-password:${ddns.wanIp.speedportPasswordCredential}";
    })

    (lib.mkIf (ddnsActive && hasReconnect) {
      systemd.services.cloudflare-ddns-reconnect.serviceConfig.LoadCredentialEncrypted =
        lib.optional (credPath != null) "cf-ddns-token:${credPath}"
        ++ lib.optional (
          ddns.wanIp.speedportPasswordCredential != null
        ) "speedport-password:${ddns.wanIp.speedportPasswordCredential}";
    })

    # _7 maintenance
    (lib.mkIf ddnsActive {
      systemd.services.cloudflare-ddns.serviceConfig.RuntimeDirectoryMode = lib.mkForce "0700";
    })

    (lib.mkIf (ddnsActive && hasReconnect) {
      systemd.services.cloudflare-ddns-reconnect.serviceConfig.RuntimeDirectoryMode =
        lib.mkForce "0700";
    })

    # _9 guardrails
    (lib.mkIf ddnsActive {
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
            [mediNix/513] wanIp.provider = "speedport", but no router adapter
            is active. Import router-adapter-speedport.nix.
          '';
        }
      ];
    })
  ];
}
