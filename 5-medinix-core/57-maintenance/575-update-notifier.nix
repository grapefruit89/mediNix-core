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
        | jq -r '.locks.nodes."mediNix-core".locked.lastModified' || echo "0")
      local=$(nix flake metadata . --json 2>/dev/null \
        | jq -r '.locks.nodes."mediNix-core".locked.lastModified' || echo "0")

      if [ "$current" != "$local" ] && [ "$current" != "0" ]; then
        msg="mediNix-core update available (remote=$current, local=$local) — please run nixos-rebuild"
        curl -s --unix-socket "${ntfy.udsPath}" -d "$msg" "${ntfy.udsUrl}/${ntfyTopic}" || true
        echo "$msg"
      else
        echo "mediNix-core is up to date (local=$local)"
      fi
    '';
  };
in
{
  # _2 security
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.mediNix-update-notifier.serviceConfig.User = "media";
      systemd.services.mediNix-update-notifier.serviceConfig.Group = "media";
      # ntfy lauscht nur auf dem Unix-Socket (S-71): Zugriff ueber die Gruppe.
      # Nur setzen, wenn ntfy laeuft — sonst fehlt die Gruppe und die Unit
      # scheitert schon beim Start.
      systemd.services.mediNix-update-notifier.serviceConfig.SupplementaryGroups =
        lib.optionals (config.medinix.observability.ntfy.enable or false)
          [ "ntfy" ];
    })

    # Daily check: is a new mediNix-core version available?

    # _7 maintenance
    (lib.mkIf cfg.enable {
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
            BindReadOnlyPaths = [ "/nix/var/nix/daemon-socket" ];
          }
        ];
        script = lib.getExe notifier;
      };
    })
  ];
}
