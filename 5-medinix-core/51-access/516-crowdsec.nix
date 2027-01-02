# ---
# id: "crowdsec"
# kind: module
# num: 516
# title: "CrowdSec — Edge-IPS (Engine + Firewall-Bouncer)"
# status: "active"
# anchors: ["defense-in-depth", "poka-yoke", "least-privilege", "site-reliability-engineering"]
# upstream: "github:crowdsecurity/crowdsec"
# changelog: "https://github.com/crowdsecurity/crowdsec/releases"
# version_source: "nixpkgs"
# provides: ["crowdsec"]
# requires: ["framework", "ingress-access", "service-factory", "caddy"]
# package: "crowdsec"
# ---
# 51-access/516-crowdsec.nix — CrowdSec edge IPS
# ADR-51: exactly ONE edge bouncer (ADR-0000 section 3, _1 = access).
#
# What happens here:
#   Engine  (native: services.crowdsec) reads the Caddy access logs from
#           journald (511 logs JSON to stdout, no file rework) and creates
#           decisions (bans).
#   Bouncer (services.crowdsec-firewall-bouncer) applies the decisions in
#           nftables — only when the host manages the firewall
#           (hostIntegration.nftables == "managed", publish-don't-apply).
#
# Not here: TLS/ACME (514), Caddyfile (511). 516 has no ingress port and no
# Caddy vhost (caddyClass = "none"); the local CrowdSec LAPI listens only on
# the operating port 8080 (SocketBindAllow, no registry endpoint).
#
# Secrets (#236): no secret in argv/env/log. Console enroll is DISABLED:
# `cscli console enroll` only takes the key as a positional argument (no
# stdin/file option in the upstream CLI), which would expose it in
# /proc/<pid>/cmdline. Env would be equally visible in /proc/<pid>/environ.
# Until upstream offers a file/stdin handover, setting enrollKeyCredential
# fails closed (assertion in _9) instead of leaking. Central API, signal
# sharing and the community blocklist do not need console enroll.
# References: `5-medinix-core/51-access/511-caddy.nix`,
# `5-medinix-core/52-security/521-creds.nix`, issue #236.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  active = cfg.crowdsec.enable;
  managed = cfg.hostIntegration.nftables == "managed";
  bouncerActive = active && cfg.crowdsec.bouncer && managed;
  blocklistActive = active && cfg.crowdsec.centralApi.communityBlocklist;
  ia = import ../lib/ingress-access.nix { inherit lib; };
  internal = cfg.security.internalCidrs;
  df = import ../lib/framework.nix { inherit lib; };
  policies = import ../50-foundation/503-policies.nix { inherit lib config; };
  # Static bouncer account instead of DynamicUser (soft constraint
  # 2026-12-21). Not a manifest service: this file already carries the
  # engine manifest (dendritic article I) and 511-519 are taken; slot 519
  # is the bouncer identity number (UID/GID 5190). The frameband check in
  # flake.nix pins exactly name+UID+system account as the exception (#43).
  bouncerIdent = df.deriveIdentity "crowdsec-firewall-bouncer" 519;

  # Caddy writes the access log (JSON, headers stripped) to stdout, i.e.
  # journald. The acquisition reads exactly this unit — no extra file log,
  # no rotation, no second source. The unit depends on the mode: global
  # runs the host Caddy (`caddy.service`), standalone its own
  # `caddy-media.service`. This used to be hardcoded to
  # `caddy-media.service`, so in global mode CrowdSec read into the void
  # with no assertion and no warning (silent blind flight, no bans).
  # Ref: review 2026-10-17, finding 13.
  caddyUnit = ia.caddyUnitOf cfg.ingress.mode config.services.caddy.enable;

  centralApi = cfg.crowdsec.centralApi;
  cscli = lib.getExe' config.services.crowdsec.package "cscli";
  blocklistGuard = pkgs.writeShellScriptBin "mediNix-crowdsec-blocklist-guard" ''
    set -eu
    file=${lib.escapeShellArg centralApi.freshnessFile}
    max_age=$(( ${toString centralApi.maxListAgeHours} * 3600 ))
    if [ ! -s "$file" ]; then
      echo "FAIL: CrowdSec community blocklist missing ($file); refusing to run silently without a CAPI list." >&2
      exit 1
    fi
    now="$(${pkgs.coreutils}/bin/date +%s)"
    mtime="$(${pkgs.coreutils}/bin/stat -c %Y "$file")"
    if [ $((now - mtime)) -gt "$max_age" ]; then
      echo "FAIL: CrowdSec community blocklist stale ($file older than ${toString centralApi.maxListAgeHours}h)." >&2
      exit 1
    fi
  '';
  blocklistSync = pkgs.writeShellScriptBin "mediNix-crowdsec-blocklist-sync" ''
        set -eu
        count="$(${cscli} decisions list --all --origin CAPI --limit 0 -o json | ${pkgs.python3}/bin/python3 -c 'import json, sys
    d = json.load(sys.stdin)
    items = d if isinstance(d, list) else d.get("decisions", [])
    print(len(items))
    sys.exit(0 if items else 1)')"
        if [ "$count" -lt 1 ]; then
          echo "FAIL: no active CAPI decisions (community blocklist empty/expired)." >&2
          exit 1
        fi
        ${pkgs.coreutils}/bin/touch ${lib.escapeShellArg centralApi.freshnessFile}
  '';
  # Own setup script: upstream calls `cscli capi register` as soon as the
  # runtime credential is not in the setup namespace. Our CAPI credentials
  # are provided as a root-only secret file instead. Console enroll is
  # deliberately absent here (#236): cscli only accepts the enroll key as
  # argv, so enrolling would leak it via /proc. See the header.
  crowdsecSetup = pkgs.writeShellScript "mediNix-crowdsec-setup" ''
    set -o errexit
    set -o nounset
    set -o pipefail

    echo "Updating hub..."
    ${cscli} hub update

    echo "Installing resources..."
    ${cscli} collections install crowdsecurity/caddy

    if [ ! -s /var/lib/crowdsec/data/local_api_credentials.yaml ]; then
      echo "No local API credentials currently created. Generating local API credentials..."
      ${cscli} machines add "${config.networking.hostName}" --auto --file /var/lib/crowdsec/data/local_api_credentials.yaml
    fi

    echo "Completed crowdsec setup"
  '';
  # Runtime secrets audit (#236), run as root by its own oneshot unit
  # (mediNix-crowdsec-secrets-audit, required by and ordered before
  # crowdsec-setup): existence + owner + mode of the plain credential files
  # this module loads, plus the bouncer key/log and the LAPI credentials.
  # Eval assertions cannot stat host files; this is the runtime half.
  # It never prints file contents, only paths and modes.
  secretsAudit = pkgs.writeShellScript "mediNix-crowdsec-secrets-audit" ''
    set -eu
    fail=0
    check_root_only() {
      # $1 = path, $2 = label; must exist, be root-owned, no group/other bits
      if [ -L "$1" ]; then
        echo "FAIL secrets-audit: $2 is a symlink, refusing: $1" >&2; fail=1; return
      fi
      if [ ! -f "$1" ]; then
        echo "FAIL secrets-audit: $2 missing: $1" >&2; fail=1; return
      fi
      owner="$(${pkgs.coreutils}/bin/stat -c %U "$1")"
      mode="$(${pkgs.coreutils}/bin/stat -c %a "$1")"
      if [ "$owner" != "root" ]; then
        echo "FAIL secrets-audit: $2 not root-owned ($owner): $1" >&2; fail=1
      fi
      case "$mode" in
        400|600) ;;
        *) echo "FAIL secrets-audit: $2 mode $mode, want 400 or 600: $1" >&2; fail=1 ;;
      esac
    }
    check_exact() {
      # $1 = path, $2 = label, $3 = allowed modes (pipe list, #236 exact:
      # bouncer key 400, register log 600, LAPI credentials 400|600 --
      # group-readable 440/640/750 no longer passes). If present it must
      # be a regular file, never a symlink (stat would follow it).
      [ -e "$1" ] || [ -L "$1" ] || return 0
      if [ -L "$1" ] || [ ! -f "$1" ]; then
        echo "FAIL secrets-audit: $2 not a regular file: $1" >&2; fail=1; return
      fi
      owner="$(${pkgs.coreutils}/bin/stat -c %U "$1")"
      group="$(${pkgs.coreutils}/bin/stat -c %G "$1")"
      if [ "$owner" != "root" ] || [ "$group" != "root" ]; then
        echo "FAIL secrets-audit: $2 not root:root ($owner:$group): $1" >&2; fail=1; return
      fi
      mode="$(${pkgs.coreutils}/bin/stat -c %a "$1")"
      case "|$3|" in
        *"|$mode|"*) ;;
        *) echo "FAIL secrets-audit: $2 mode $mode, want $3: $1" >&2; fail=1 ;;
      esac
    }
    capi_file=${lib.escapeShellArg centralApi.credentialsFile}
    check_root_only "$capi_file" "CAPI credentials"
    capi_dir="$(${pkgs.coreutils}/bin/dirname "$capi_file")"
    if [ -d "$capi_dir" ]; then
      dir_mode="$(${pkgs.coreutils}/bin/stat -c %a "$capi_dir")"
      dir_owner="$(${pkgs.coreutils}/bin/stat -c %U "$capi_dir")"
      if [ "$dir_owner" != "root" ] || [ "$dir_mode" != "700" ]; then
        echo "FAIL secrets-audit: secrets dir $capi_dir is $dir_owner:$dir_mode, want root:700" >&2
        fail=1
      fi
    fi
    check_exact /var/lib/crowdsec-firewall-bouncer-register/api-key.cred "bouncer API key" "400"
    check_exact /var/lib/crowdsec-firewall-bouncer-register/register.log "bouncer register log" "600"
    check_exact /var/lib/crowdsec/data/local_api_credentials.yaml "LAPI credentials" "400|600"
    ${lib.optionalString (cfg.security.allowPlainCredentialFiles or false) ''
      # Plain-credential transition deadline (#236): enforced at runtime
      # because pure eval has no clock. End state stays TPM2/systemd-creds
      # (#34, #61); see 521-creds for the inventory and the option.
      plain_until=${lib.escapeShellArg (cfg.security.allowPlainCredentialFilesUntil or "")}
      if [ -z "$plain_until" ]; then
        echo "FAIL secrets-audit: allowPlainCredentialFiles=true without allowPlainCredentialFilesUntil deadline (#236)" >&2
        fail=1
      else
        plain_parsed="$(${pkgs.coreutils}/bin/date -u -d "$plain_until" +%F 2>/dev/null || true)"
        if [ "$plain_parsed" != "$plain_until" ]; then
          echo "FAIL secrets-audit: allowPlainCredentialFilesUntil '$plain_until' is not a valid YYYY-MM-DD date (#236)" >&2
          fail=1
        elif [ "$(${pkgs.coreutils}/bin/date -u +%F)" \> "$plain_until" ]; then
          echo "FAIL secrets-audit: allowPlainCredentialFiles deadline $plain_until passed; seal the credentials (TPM2/systemd-creds, #34/#61) or renew the deadline deliberately" >&2
          fail=1
        fi
      fi
    ''}
    exit "$fail"
  '';
  cscliLocalConfig = pkgs.writeText "mediNix-crowdsec-cscli.yaml" ''
    common:
      log_media: stdout
    config_paths:
      config_dir: /etc/crowdsec
      data_dir: /var/lib/crowdsec-firewall-bouncer-register
      hub_dir: /var/lib/crowdsec/data/hub
      index_path: /var/lib/crowdsec/data/hub/.index.json
      simulation_path: /etc/crowdsec/simulation.yaml
      plugin_dir: /etc/crowdsec/plugins
      notification_dir: /etc/crowdsec/notifications
      pattern_dir: /etc/crowdsec/patterns
    api:
      client:
        credentials_path: /var/lib/crowdsec/data/local_api_credentials.yaml
      server:
        enable: true
        listen_uri: 127.0.0.1:8080
        profiles_path: /etc/crowdsec/profiles.yaml
        console_path: /var/lib/crowdsec/data/console.yaml
        online_client:
          credentials_path: /dev/null
    db_config:
      type: sqlite
      db_path: /var/lib/crowdsec/data/crowdsec.db
  '';
  # Bouncer registration (#236): stdout (the API key) and stderr are kept
  # strictly separate. The key lands in a 0600 temp file first and is moved
  # into place as 0400 only on success; the error log is 0600 and receives
  # stderr only, never key material. systemd reads api-key.cred as root
  # (LoadCredential), so 0400 does not lock out the bouncer.
  bouncerRegister = pkgs.writeShellScript "mediNix-crowdsec-bouncer-register" ''
    set -eu
    umask 077
    register_dir=/var/lib/crowdsec-firewall-bouncer-register
    key_file="$register_dir/api-key.cred"
    log="$register_dir/register.log"
    err_file="$register_dir/.register.err"
    key_tmp="$register_dir/.api-key.tmp"
    rm -f "$log" "$err_file" "$key_tmp"
    trap 'rm -f "$err_file" "$key_tmp"' EXIT
    cscli_local="${cscli} -c ${cscliLocalConfig}"

    if ! bouncers_json="$($cscli_local bouncers list --output json 2>"$err_file")"; then
      {
        echo "CrowdSec LAPI not reachable for bouncer registration:"
        cat "$err_file"
      } >"$log" || true
      chmod 0600 "$log"
      exit 1
    fi

    if printf '%s' "$bouncers_json" | ${pkgs.jq}/bin/jq -e -- \
      'any(.[]; .name == "mediNix-firewall-bouncer")' >/dev/null; then
      if [ -f "$key_file" ] && [ ! -L "$key_file" ] && [ -s "$key_file" ]; then
        # Fail closed (#236): a key that cannot be tightened to 0400 must
        # not silently stay group/world-readable.
        chmod 0400 "$key_file"
        exit 0
      fi
      $cscli_local bouncers delete mediNix-firewall-bouncer 2>"$err_file" || true
    else
      rm -f "$key_file"
    fi

    if ! $cscli_local bouncers add --output raw -- mediNix-firewall-bouncer >"$key_tmp" 2>"$err_file"; then
      {
        echo "Failed to register bouncer (stderr only, key material withheld):"
        cat "$err_file"
      } >"$log" || true
      chmod 0600 "$log"
      rm -f "$key_tmp" "$key_file"
      exit 1
    fi
    if [ ! -s "$key_tmp" ]; then
      echo "Failed to register bouncer: empty API key, refusing to install it" >"$log"
      chmod 0600 "$log"
      rm -f "$key_tmp" "$key_file"
      exit 1
    fi
    chmod 0400 "$key_tmp"
    mv "$key_tmp" "$key_file"
    chmod 0400 "$key_file"
  '';
in
{
  # _0 foundation
  options.medinix.crowdsec = {
    enable = lib.mkEnableOption "CrowdSec edge IPS (engine + optional firewall bouncer)";

    bouncer = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Enable the firewall bouncer (applies decisions in nftables).
        Requires `medinix.hostIntegration.nftables = "managed"` — otherwise
        the assertion aborts (fail-closed) instead of silently doing nothing.
      '';
    };

    centralApi = {
      # Decision by Luigi 2026-12-27 (#87/#88): signal sharing YES. No
      # enable switch/gate anymore; only attacker IP, scenario and
      # timestamp go to the Central API, no content/passwords/media.
      enrollKeyCredential = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          DISABLED (#236): path to a root-only secret file (0600) with the
          CrowdSec console enroll key. `cscli console enroll` only accepts
          the key as argv (visible in /proc), and env would be visible in
          /proc/<pid>/environ, so enroll stays off until upstream offers a
          stdin/file handover. Setting this fails closed via assertion
          instead of leaking the key. null = no console enrollment;
          Central API, signal sharing and the community blocklist stay
          active without it.
        '';
      };

      credentialsFile = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/medinix/secrets/crowdsec-capi.yaml";
        description = ''
          Root-only secret file (0600, in a root:0700 directory) with the
          Central API credentials. Existence, owner and mode are checked
          at runtime by the secrets audit (#236), not only at eval time.
          Plain-file transition: see allowPlainCredentialFiles in
          `5-medinix-core/52-security/521-creds.nix`; end state is
          TPM2/systemd-creds (#34, #61).
        '';
      };

      communityBlocklist = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Use the community blocklist via the Central API and monitor its freshness.";
      };

      maxListAgeHours = lib.mkOption {
        type = lib.types.int;
        default = 24;
        description = "Maximum age of the community blocklist before the gate raises an alarm.";
      };

      freshnessFile = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/crowdsec/community-blocklist.stamp";
        description = "Stamp file updated by the CAPI blocklist sync.";
      };
    };
  };

  # _1 access
  config = lib.mkMerge [
    {
      # Service profile: the engine owns the account (UID = GID = 5160,
      # UPG per ADR-0000 section 4). extraGroups systemd-journal: the
      # engine must be able to read the Caddy journal entries.
      medinix.manifest.crowdsec = {
        packageVersion = config.services.crowdsec.package.version;
        enable = active;
        num = (import ../lib/programm-register.nix).numOf "crowdsec";
        unitName = "crowdsec";
        transport = "none";
        stateMode = "stateful";
        realization = "module";
        hardeningProfile = "network";
        accessGroup = "none";
        hasDaemon = true;
        extraGroups = [ "systemd-journal" ];
        ui = {
          title = "CrowdSec";
          description = "Edge IPS (Caddy access logs)";
          icon = "crowdsec";
          group = "Security";
        };
        monitoring = {
          enable = false; # no HTTP interface to the outside
        };
        ops = {
          priority = "high";
          ramBudget = "256M";
          notes = "Reads Caddy from the journal; ban decisions go to the firewall bouncer.";
        };
        sources = {
          upstream = "https://docs.crowdsec.net/docs/data_sources/intro";
          repo = "https://github.com/crowdsecurity/crowdsec";
          nixos = "https://search.nixos.org/options?query=services.crowdsec";
        };
      };
    }

    (lib.mkIf active {
      # Engine (native). #212: hub update behaviour pinned — daily
      # autoUpdateService timer instead of the inherited off default.
      # Boot without network remains a residual: setup loads hub
      # collections at start (nixpkgs in the pinned rev has no
      # hub.updateOnStart, CI eval PR #214); failure gets loud via
      # OnFailure below instead of silently blind.
      services.crowdsec = {
        enable = true;
        autoUpdateService = true;
        # Collection = Caddy parser + base-http-scenarios (hub:
        # crowdsecurity/caddy pulls crowdsecurity/base-http-scenarios
        # including http-probing).
        hub.collections = [
          "crowdsecurity/caddy"
        ];
        settings = {
          # Central API: attacker IP, scenario and timestamp only; community
          # blocklist via CAPI. No context/custom sharing.
          config = {
            api.server.online_client = {
              credentials_path = "/run/credentials/crowdsec.service/capiCredentials";
              sharing = true;
              pull.community = true;
              pull.blocklists = false;
            };
          };
          # Console sharing stays off; enroll itself is disabled (#236, see
          # the assertion in _9): cscli only accepts the key as argv.
          console = {
            configuration = {
              share_context = false;
              share_custom = false;
              share_manual_decisions = false;
              share_tainted = false;
            };
          };
          acquisitions = [
            {
              source = "journalctl";
              journalctl_filter = [ "_SYSTEMD_UNIT=${caddyUnit}" ];
              labels.type = "caddy";
            }
          ];
          # Internal networks are never banned (user requirement 2026-12-11,
          # parser whitelist in s02-enrich): the match drops the log line
          # before any scenario sees it, so no alert/decision is created.
          # Covered: loopback, RFC1918, link-local, IPv6 ULA and CGNAT
          # (WireGuard net 100.64.0.0/10, see medinix.vpn.address).
          parsers.s02Enrich = [
            {
              name = "mediNix/whitelist-internal";
              description = "RFC1918, loopback, link-local, ULA and VPN: never lock out the operator";
              whitelist = {
                reason = "mediNix internal networks (LAN, VPN, host)";
                ip = [ "::1" ];
                cidr = [
                  "127.0.0.0/8"
                  "10.0.0.0/8"
                  "172.16.0.0/12"
                  "192.168.0.0/16"
                  "169.254.0.0/16"
                  "100.64.0.0/10"
                  "fc00::/7"
                  "fe80::/10"
                ]
                ++ cfg.vpn.address;
              };
            }
          ];

          # Without a profile CrowdSec reacts to NO decision (module warning).
          profiles = [
            {
              name = "default.yaml";
              filters = [ "Alert.Remediation == true && Alert.GetScope() == \"Ip\"" ];
              decisions = [
                {
                  type = "ban";
                  duration = "168h";
                }
              ];
              on_success = "break";
            }
          ];
        };
      };

      # #212: setup/hub-update failure gets loud instead of silent.
      systemd.services.crowdsec-setup.unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      systemd.services.crowdsec-update-hub.unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      systemd.services.crowdsec-setup.serviceConfig.ExecStart = lib.mkForce "${crowdsecSetup}";
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.ExecStartPre =
        "${pkgs.curl}/bin/curl --fail --silent --show-error --max-time 2 --retry 30 --retry-delay 1 --retry-connrefused http://127.0.0.1:8080/health";
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.ExecStart = lib.mkForce "${
        bouncerRegister
      }";

      # Runtime secrets audit as root before setup (#236): existence,
      # owner and mode of the credential files; never prints contents.
      # Own oneshot instead of ExecStartPre on crowdsec-setup: upstream
      # sets ExecStartPre as a plain string (chown), so a list definition
      # here cannot merge with it in serviceConfig. Setup requires the
      # audit, so a failed audit blocks setup (fail-closed) and alerts.
      # No PrivateUsers/user namespace: the audit stats root-owned files
      # and must see their real owner. No RemainAfterExit: every setup
      # start re-runs the audit.
      systemd.services."mediNix-crowdsec-secrets-audit" = {
        description = "CrowdSec runtime secrets audit (root-only credential files, #236)";
        before = [ "crowdsec-setup.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${secretsAudit}";
          Restart = "no";
          NoNewPrivileges = true;
          PrivateTmp = true;
          PrivateDevices = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectKernelLogs = true;
          ProtectControlGroups = true;
          ProtectClock = true;
          ProtectHostname = true;
          RestrictSUIDSGID = true;
          RestrictNamespaces = true;
          RestrictRealtime = true;
          LockPersonality = true;
          CapabilityBoundingSet = [ ];
          MemoryDenyWriteExecute = true;
          RemoveIPC = true;
          ProcSubset = "pid";
          SystemCallFilter = [ "@system-service" ];
          SystemCallErrorNumber = "EPERM";
          SystemCallArchitectures = "native";
        };
        unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      };
      systemd.services.crowdsec-setup.requires = [ "mediNix-crowdsec-secrets-audit.service" ];
      systemd.services.crowdsec-setup.after = [ "mediNix-crowdsec-secrets-audit.service" ];

      # CrowdSec upstream sets DynamicUser=true although the service owns
      # a static account (crowdsec, UID/GID 5160). With DynamicUser the
      # state dirs point at /var/lib/private/crowdsec (0700 root) and
      # sibling units without their own state-dir mount (setup, bouncer
      # register) fail in cscli ("mkdir /var/lib/crowdsec: file exists").
      # All three units therefore run with the static account; their
      # unit-security fields live in the security section below (A9).

      # Hardening injection (no account: the engine owns it, see manifest).
      # No RestrictNetworkInterfaces: the engine loads hub scenarios and
      # consensus data from the internet.
      systemd.services.crowdsec = (import ../lib/service-factory.nix { inherit lib config pkgs; }) {
        name = "crowdsec";
        profile = "network";
        stateDir = "/var/lib/crowdsec";
        ownsAccount = false;
        hardeningOnly = true;
        extraConfig = {
          # Root-only secret files: systemd reads them as root and passes them
          # via /run/credentials/crowdsec.service/; no plaintext in the store.
          # Without them the engine does not start (fail-closed). The enroll
          # key is deliberately NOT loaded (#236, enroll disabled).
          # LoadCredential (not Encrypted) follows the carrier decade (A9).
          LoadCredential = lib.mkForce [
            "capiCredentials:${cfg.crowdsec.centralApi.credentialsFile}"
          ];
          DynamicUser = lib.mkForce false;
          ReadWritePaths = [ "/var/lib/crowdsec" ];
          ProtectControlGroups = "strict";
          ProtectHostname = "true:${config.services.crowdsec.name}";
          ProtectKernelLogs = false;
          # S-07: CrowdSec LAPI listens on port 8080
          SocketBindAllow = [ "ipv4:tcp:8080" ];
        };
      };
    })

    (lib.mkIf blocklistActive {
      systemd.services."mediNix-crowdsec-blocklist-guard" = {
        description = "CrowdSec community blocklist freshness gate (alarm instead of silence)";
        serviceConfig = policies.base // {
          Type = "oneshot";
          ExecStart = lib.getExe blocklistGuard;
          MemoryDenyWriteExecute = true;
          PrivateDevices = true;
        };
        unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      };
      systemd.timers."mediNix-crowdsec-blocklist-guard" = {
        description = "CrowdSec community blocklist freshness check";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "hourly";
          Persistent = true;
        };
      };

      systemd.services."mediNix-crowdsec-blocklist-sync" = {
        description = "Check the CrowdSec community blocklist via CAPI and update the stamp";
        after = [ "crowdsec.service" ];
        wants = [ "crowdsec.service" ];
        serviceConfig = policies.base // {
          Type = "oneshot";
          ExecStart = lib.getExe blocklistSync;
          ReadWritePaths = [ (builtins.dirOf centralApi.freshnessFile) ];
          MemoryDenyWriteExecute = true;
          PrivateDevices = true;
        };
        unitConfig.OnFailure = [ "alert-ntfy@%p.service" ];
      };
      systemd.timers."mediNix-crowdsec-blocklist-sync" = {
        description = "Verify the CrowdSec community blocklist via CAPI hourly";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "hourly";
          Persistent = true;
        };
      };
    })

    (lib.mkIf bouncerActive {
      # Firewall bouncer (only with host-managed firewall).
      systemd.services.crowdsec-firewall-bouncer.restartTriggers = [ bouncerRegister ];
      services.crowdsec-firewall-bouncer = {
        enable = true;
        # Static account instead of the upstream DynamicUser.
        createRulesets = false;
        settings.mode = "nftables";
        settings.nftables = {
          ipv4 = {
            table = "crowdsec";
            chain = "crowdsec-chain";
            set-only = true;
          };
          ipv6 = {
            table = "crowdsec6";
            chain = "crowdsec6-chain";
            set-only = true;
          };
        };
        registerBouncer.bouncerName = "mediNix-firewall-bouncer";
      };
    })

    # _2 security
    (lib.mkIf active {
      # Named unit-security fields (A9 #242); carrier-decade fields and the
      # secrets-audit unit live in the access section above.
      systemd.services.crowdsec-setup.serviceConfig.DynamicUser = lib.mkForce false;
      systemd.services.crowdsec-setup.serviceConfig.RestrictSUIDSGID = true;
      # Setup needs no capabilities (cscli as the crowdsec account; the
      # upstream ExecStartPre=+chown runs with full rights via the "+"
      # prefix anyway). Without these lines the unit sat above the
      # systemd_security baseline (issue #43).
      systemd.services.crowdsec-setup.serviceConfig.MemoryDenyWriteExecute = true;
      systemd.services.crowdsec-setup.serviceConfig.RemoveIPC = true;
      systemd.services.crowdsec-setup.serviceConfig.ProcSubset = "pid";
      systemd.services.crowdsec-setup.serviceConfig.NoNewPrivileges = true;
      systemd.services.crowdsec-setup.serviceConfig.PrivateTmp = true;
      systemd.services.crowdsec-setup.serviceConfig.ProtectSystem = "strict";
      systemd.services.crowdsec-setup.serviceConfig.CapabilityBoundingSet = [ ];

      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.DynamicUser = lib.mkForce false;
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.RestrictSUIDSGID = true;
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.RestrictAddressFamilies =
        lib.mkForce
          [
            "AF_UNIX"
            "AF_INET"
            "AF_INET6"
          ];
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.NoNewPrivileges = true;
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.PrivateTmp = true;
      systemd.services.crowdsec-firewall-bouncer-register.serviceConfig.ProtectSystem = "strict";
    })

    (lib.mkIf blocklistActive {
      systemd.services."mediNix-crowdsec-blocklist-guard".serviceConfig.User = "crowdsec";
      systemd.services."mediNix-crowdsec-blocklist-guard".serviceConfig.Group = "crowdsec";
      systemd.services."mediNix-crowdsec-blocklist-sync".serviceConfig.User = "crowdsec";
      systemd.services."mediNix-crowdsec-blocklist-sync".serviceConfig.Group = "crowdsec";
    })

    (lib.mkIf bouncerActive {
      users.groups.crowdsec-firewall-bouncer = {
        gid = bouncerIdent.uid;
      };
      users.users.crowdsec-firewall-bouncer = {
        inherit (bouncerIdent) uid;
        group = "crowdsec-firewall-bouncer";
        isSystemUser = true;
      };
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.User =
        lib.mkDefault "crowdsec-firewall-bouncer";
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.Group =
        lib.mkDefault "crowdsec-firewall-bouncer";
      # The upstream unit bypasses the factory and did not bring this
      # hardening (systemd_security ratchet, issue #43: exposure 2.3 vs
      # baseline 1.6). Values as in the factory profile (503-policies);
      # CAP_NET_ADMIN stays as the upstream AmbientCapability because the
      # bouncer must write nftables sets. ProtectSystem=strict keeps the
      # RuntimeDirectory writable. Carrier-decade fields live in the
      # access section above (A9).
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.DynamicUser = lib.mkForce false;
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.RestrictSUIDSGID = true;
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.MemoryDenyWriteExecute = true;
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.RemoveIPC = true;
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.NoNewPrivileges = true;
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.PrivateTmp = true;
      systemd.services.crowdsec-firewall-bouncer.serviceConfig.ProtectSystem = "strict";

      # Kernel-side exception: internal sources are never dropped. Why not
      # in the zone table (526): `accept` in a base chain is not final — a
      # `drop` in another base chain always wins. And an nftables set
      # cannot be referenced across tables. So the ban rule lives in the
      # SAME table as the set, extended with `ip saddr != @medinix_internal`.
      # Effect: even if CrowdSec creates a decision for a LAN client
      # (parser gap, manual ban, new scenario), the kernel does not drop
      # the packet. The engine whitelist (s02-enrich) stays the first
      # layer; this is the last.
      networking.nftables.tables.crowdsec = {
        family = "ip";
        content = ''
          set crowdsec-blacklists {
            type ipv4_addr
            flags timeout
          }

          set medinix_internal_v4 {
            type ipv4_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v4} }
          }

          chain crowdsec-chain {
            type filter hook input priority filter; policy accept;
            ip saddr @crowdsec-blacklists ip saddr != @medinix_internal_v4 drop
          }
        '';
      };

      networking.nftables.tables.crowdsec6 = {
        family = "ip6";
        content = ''
          set crowdsec6-blacklists {
            type ipv6_addr
            flags timeout
          }

          set medinix_internal_v6 {
            type ipv6_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " internal.v6} }
          }

          chain crowdsec6-chain {
            type filter hook input priority filter; policy accept;
            ip6 saddr @crowdsec6-blacklists ip6 saddr != @medinix_internal_v6 drop
          }
        '';
      };
    })

    # _7 maintenance
    (lib.mkIf active {
      # State dirs created before the units (static account). Deliberately
      # tmpfiles instead of StateDirectory on the upstream units, so the
      # units are prepared reproducibly; the hardening options above keep
      # the systemd-analyze score below the DynamicUser baseline despite
      # the static account.
      systemd.tmpfiles.rules = [
        "d /var/lib/crowdsec 0750 crowdsec crowdsec -"
        "d /var/lib/crowdsec/data 0750 crowdsec crowdsec -"
        "d /var/lib/crowdsec/data/hub 0750 crowdsec crowdsec -"
      ];
    })

    # _9 guardrails
    (lib.mkIf active {
      assertions = [
        {
          # Without ingress.enable there is no Caddy unit — the engine
          # would run without a data source and ban nothing (fail-open by
          # silence). Ref: review 2026-10-17, finding 13.
          assertion = cfg.ingress.enable;
          message = ''
            [mediNix/516] CrowdSec is active, but medinix.ingress is off.
            The engine reads its data exclusively from the Caddy access logs
            (unit ${caddyUnit}) — without ingress there is no source and no bans.
            Either set medinix.ingress.enable = true or
            medinix.crowdsec.enable = false.
          '';
        }
        {
          assertion = !(cfg.crowdsec.bouncer && !managed);
          message = ''
            [mediNix/516] CrowdSec firewall bouncer is active (medinix.crowdsec.bouncer = true),
            but the host does not manage the firewall (medinix.hostIntegration.nftables =
            "${cfg.hostIntegration.nftables}", expected "managed").

            The bouncer writes to nftables — that is host sovereignty
            (publish-don't-apply, ADR-0000). Two ways:
              a) host takes over the firewall:  medinix.hostIntegration.nftables = "managed";
              b) run only the engine:           medinix.crowdsec.bouncer = false;
                 (the host duty then stands in docs/ADMIN-HANDOFF.md)
          '';
        }
        {
          assertion = cfg.crowdsec.centralApi.credentialsFile != "";
          message = ''
            [mediNix/516] CrowdSec Central API is active, but the CAPI
            credentials file is empty (fail-closed): without access the
            detection must not silently keep running. Set the CAPI secret
            file; existence/owner/mode are checked by the runtime secrets
            audit (#236).
          '';
        }
        {
          # #236: no safe handover exists, so enroll is disabled instead
          # of leaking the key via argv/env.
          assertion = cfg.crowdsec.centralApi.enrollKeyCredential == null;
          message = ''
            [mediNix/516] centralApi.enrollKeyCredential is set, but console
            enroll is disabled (#236): cscli only accepts the enroll key as
            argv (visible in /proc/<pid>/cmdline) and env would be visible
            in /proc/<pid>/environ. There is no stdin/file option upstream.
            Unset enrollKeyCredential; Central API, signal sharing and the
            community blocklist work without console enroll. Re-enable only
            with a safe upstream handover.
          '';
        }
        {
          assertion =
            !cfg.crowdsec.centralApi.communityBlocklist || cfg.crowdsec.centralApi.maxListAgeHours > 0;
          message = "[mediNix/516] Community blocklist needs a positive freshness limit (maxListAgeHours > 0).";
        }
      ];
    })
  ];
}

# Gold standard (ADR-51):
# - Exactly ONE edge bouncer; fail2ban is legacy (519 RT-3 applies)
# - Engine reads journald (511 logs JSON to stdout) — no second log source
# - Profiles are mandatory: without them CrowdSec does not react
# - The bouncer writes to nftables only with
#   hostIntegration.nftables == "managed"; otherwise the host duty is
#   documented in ADMIN-HANDOFF.md
# - UPG: primary group = crowdsec (UID/GID 5160); systemd-journal only as
#   supplementary group in the manifest (extraGroups)
# - Secrets (#236): no secret in argv/env/log; enroll disabled, bouncer
#   key 0400 with separated stderr and 0600 error log, runtime audit of
#   credential existence/owner/mode
