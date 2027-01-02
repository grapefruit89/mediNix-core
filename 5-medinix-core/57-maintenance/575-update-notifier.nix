# ---
# id: "update-notifier"
# kind: module
# num: 575
# title: "Update Notifier — checks mediNix-core flake for new version, notifies via ntfy"
# status: active
# anchors: ["least-privilege", "andon"]
# upstream: "intern"
# provides: ["update-notifier"]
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
  ntfy =
    config.medinix.manifest.ntfy or {
      udsPath = "/run/ntfy/ntfy.sock";
      udsUrl = "http://localhost";
    };

  notifier = pkgs.writeShellApplication {
    name = "mediNix-update-notifier";
    runtimeInputs = [
      pkgs.nix
      pkgs.jq
      pkgs.curl
    ];
    text = ''
      current=$(nix flake metadata github:grapefruit89/mediNix-core --json 2>/dev/null \
        | jq -r '.locks.nodes."mediNix-core".locked.lastModified')
      local=$(nix flake metadata . --json 2>/dev/null \
        | jq -r '.locks.nodes."mediNix-core".locked.lastModified')

      # Fail-closed: unbekannte Version ist kein "up to date".
      if [ -z "$current" ] || [ "$current" = "0" ] || [ -z "$local" ] || [ "$local" = "0" ]; then
        echo "FAIL: Flake-Version nicht bestimmbar (remote=$current, local=$local)" >&2
        exit 1
      fi

      if [ "$current" != "$local" ] && [ "$current" != "0" ]; then
        msg="mediNix-core update available (remote=$current, local=$local) — please run nixos-rebuild"
        curl --fail -s --unix-socket "${ntfy.udsPath}" -d "$msg" "${ntfy.udsUrl}/${ntfyTopic}"
        echo "$msg"
      else
        echo "mediNix-core is up to date (local=$local)"
      fi
    '';
  };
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
    unitConfig.OnFailure = [ "alert-ntfy@%n.service" ];
    serviceConfig = lib.mkMerge [
      (import ../50-foundation/503-policies.nix { inherit lib; }).client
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
    script = lib.getExe notifier;
  };
}
