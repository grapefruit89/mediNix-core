# ---
# id: "575-update-notifier"
# title: "Update Notifier — checks mediNix-core flake for new version, notifies via ntfy"
# domain: 57
# folder: 57-maintenance
# status: active
# complexity: 3
# last_reviewed: 2026-11-26
# links:
#   adr: ADR-50
# provides: []
# requires: ["50-core/503-policies"]
# ports: []
# upstream_docs: []
# forum_links: []
# upstream_github: ""
# nixpkgs_attr: ""
# state_dir: ""
# uds_socket: false
# systemd_hardened: true
# skill: nixos-context7-gate
# note: "NO auto-update. Only notifies. User decides when to rebuild."
# anchors: ["observability",  "least-privilege",  "andon"]
# ---
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix.maintenance.updateNotifier;
  # ntfy topic from observability.ntfy (if ntfy is running)
  ntfyTopic = config.medinix.observability.ntfy.topic or "mediNix-updates";
  ntfy = (import ../50-core/500-framework.nix { inherit lib; }).services.ntfy;
in
lib.mkIf cfg.enable {
  # Daily check: is a new mediNix-core version available?
  systemd.timers.mediNix-update-notifier = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
    };
  };

  systemd.services.mediNix-update-notifier = {
    description = "Check mediNix-core flake for updates (notify only, no auto-update)";
    serviceConfig = lib.mkMerge [
      (import ../50-core/503-policies.nix { inherit lib; }).client
      {
        Type = "oneshot";
        User = "media";
        Group = "media";
        # ntfy lauscht nur auf dem Unix-Socket (S-71): Zugriff ueber die Gruppe.
        # Nur setzen, wenn ntfy laeuft — sonst fehlt die Gruppe und die Unit
        # scheitert schon beim Start.
        SupplementaryGroups = lib.optionals (config.medinix.observability.ntfy.enable or false) [ "ntfy" ];
        BindReadOnlyPaths = [ "/nix/var/nix/daemon-socket" ];
      }
    ];
    path = [
      pkgs.nix
      pkgs.jq
      pkgs.curl
    ];
    script = ''
      set -euo pipefail
      current=$(nix flake metadata github:grapefruit89/mediNix-core --json 2>/dev/null \
        | jq -r '.locks.nodes."mediNix-core".locked.lastModified' || echo "0")
      local=$(nix flake metadata . --json 2>/dev/null \
        | jq -r '.locks.nodes."mediNix-core".locked.lastModified' || echo "0")

      if [ "$current" != "$local" ] && [ "$current" != "0" ]; then
        msg="mediNix-core update available (remote=$current, local=$local) — please run nixos-rebuild"
        curl -s --unix-socket "${ntfy.uds_path}" -d "$msg" "${ntfy.uds_url}/${ntfyTopic}" || true
        echo "$msg"
      else
        echo "mediNix-core is up to date (local=$local)"
      fi
    '';
  };
}
