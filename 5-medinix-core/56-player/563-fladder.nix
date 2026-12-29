# ---
# id: "fladder"
# kind: module
# num: 563
# title: "Fladder — Jellyfin-Client im Wayland-Kiosk"
# status: active
# anchors: ["separation-of-concerns", "least-privilege"]
# upstream: "github:DonutWare/Fladder"
# changelog: "https://github.com/DonutWare/Fladder/releases"
# version_source: "nixpkgs"
# provides: ["fladder"]
# requires: ["player"]
# package: "fladder"
# ---
# 56-player/563-fladder.nix — Fladder-Paket, Version-Ratchet, TV-Leanback-
# Prefs und Startkommando fuer den Wayland-Kiosk aus 560-player-kiosk.nix.
# Player-Apps sind LAN-only (Dekade 56-player; WAN-Gate 519).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  p = config.medinix.player;
in
{
  # _0 foundation
  options.medinix.player.fladderPackage = lib.mkOption {
    type = lib.types.package;
    default = pkgs.fladder;
    defaultText = lib.literalExpression "pkgs.fladder";
    description = "Paket fuer den Kiosk-Modus `fladder` (Fladder, inkl. mdk-sdk).";
  };

  # _6 player
  config = lib.mkMerge [
    (lib.mkIf p.enable {
      medinix.player.modeCommands.fladder = "${p.fladderPackage}/bin/fladder";
    })

    (lib.mkIf (p.enable && lib.elem "fladder" p.modes) {
      # Fladder TV-/Leanback-Schalter vorbelegen; bestehende Logins und weitere
      # Einstellungen in shared_preferences.json bleiben erhalten.
      system.activationScripts.medinix-player-fladder-prefs = {
        deps = [ "users" ];
        text = ''
          p=/home/${p.user}/.local/share/nl.jknaapen.fladder/shared_preferences.json
          if [ -f "$p" ]; then
            tmp=$(${pkgs.coreutils}/bin/mktemp)
            if ${pkgs.jq}/bin/jq '
              .["flutter.clientSettings"]
              |= (fromjson | .forceLeanBackMode = true | .useTVExpandedLayout = true | tojson)
            ' "$p" > "$tmp" && [ -s "$tmp" ]; then
              ${pkgs.coreutils}/bin/install -o ${p.user} -g users -m 0640 "$tmp" "$p"
            fi
            ${pkgs.coreutils}/bin/rm -f "$tmp"
          fi
        '';
      };
    })

    # _9 guardrails
    (lib.mkIf p.enable {
      assertions = [
        ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "fladder"
          p.fladderPackage.version
        )
      ];
    })
  ];
}
