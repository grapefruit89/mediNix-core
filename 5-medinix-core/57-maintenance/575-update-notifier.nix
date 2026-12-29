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
    export MEDINIX_NTFY_UDS_PATH=${lib.escapeShellArg (toString (ntfy.udsPath))}
    export MEDINIX_NTFY_UDS_URL=${lib.escapeShellArg (toString (ntfy.udsUrl))}
    export MEDINIX_NTFY_TOPIC=${lib.escapeShellArg (toString (ntfyTopic))}
  '' + builtins.readFile ../../scripting/runtime/054-575-update-notifier.sh;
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
