# ---
# id: "moonlight"
# kind: module
# num: 561
# title: "Moonlight — Sunshine-Streaming im Wayland-Kiosk"
# status: active
# anchors: ["separation-of-concerns", "least-privilege"]
# upstream: "github:moonlight-stream/moonlight-qt"
# changelog: "https://github.com/moonlight-stream/moonlight-qt/releases"
# version_source: "nixpkgs"
# provides: ["moonlight"]
# requires: ["player"]
# package: "moonlight-qt"
# ---
# 56-player/561-moonlight.nix — Moonlight-Konfiguration, Startkommando und
# Assertions fuer den Wayland-Kiosk aus 560-player-kiosk.nix.
#
# Der Kiosk-Dispatch laeuft ueber `medinix.player.modeCommands.moonlight`;
# der Host liefert die Modusliste, das Moonlight-Ziel und optionale Flags.
# Player-Apps sind LAN-only (Dekade 56-player; WAN-Gate 519).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  p = config.medinix.player;
  moonlightPackage = if p.moonlight.package != null then p.moonlight.package else pkgs.moonlight-qt;

  moonlightLauncher = pkgs.writeShellScriptBin "medinix-player-moonlight" ''
    export QT_QPA_PLATFORM=wayland
    ${lib.optionalString p.moonlight.confirmEnable ''
      while :; do
        if ${pkgs.zenity}/bin/zenity \
          --question \
          --title="Moonlight" \
          --text=${lib.escapeShellArg p.moonlight.confirmText} \
          --ok-label=${lib.escapeShellArg p.moonlight.confirmOkLabel} \
          --cancel-label=${lib.escapeShellArg p.moonlight.confirmCancelLabel}; then
          exec ${moonlightPackage}/bin/moonlight stream \
            ${lib.escapeShellArgs p.moonlight.streamArgs} \
            ${lib.escapeShellArg p.moonlight.server} \
            ${lib.escapeShellArg p.moonlight.app}
        fi
        read -r -t 1 _ < /dev/zero || true
      done
    ''}${
      lib.optionalString (!p.moonlight.confirmEnable) ''
        exec ${moonlightPackage}/bin/moonlight stream \
          ${lib.escapeShellArgs p.moonlight.streamArgs} \
          ${lib.escapeShellArg p.moonlight.server} \
          ${lib.escapeShellArg p.moonlight.app}
      ''
    }
  '';
in
{
  # _0 foundation
  options.medinix.player.moonlight = {
    enable = lib.mkEnableOption "Moonlight-Konfiguration im mediNix-Player (Sunshine-Streaming)";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      defaultText = lib.literalExpression "null";
      description = ''
        Optionales Paket-Override fuer Moonlight.
        null = `pkgs.moonlight-qt` aus nixpkgs.
      '';
    };

    server = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = "Adresse (IP oder Hostname) des Sunshine-Servers.";
    };

    app = lib.mkOption {
      type = lib.types.str;
      default = "Desktop";
      description = "Name der Sunshine-App, die Moonlight streamen soll.";
    };

    streamArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "--1080"
        "--fps"
        "60"
        "--bitrate"
        "25000"
        "--video-codec"
        "H.264"
        "--video-decoder"
        "hardware"
        "--display-mode"
        "fullscreen"
        "--audio-config"
        "stereo"
      ];
      description = "Zusaetzliche Argumente fuer `moonlight stream` (vor Server und App).";
    };

    confirmEnable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Vor dem Moonlight-Start nachfragen (Verhindert ungewolltes Wecken des
        Sunshine-Hosts). Der Dialog laeuft ueber zenity.
      '';
    };

    confirmText = lib.mkOption {
      type = lib.types.str;
      default = "Moonlight starten und den Server wecken?";
      description = "Text im Moonlight-Bestaetigungsdialog.";
    };

    confirmOkLabel = lib.mkOption {
      type = lib.types.str;
      default = "OK – Wecken und Starten";
      description = "Beschriftung des OK-Knopfs im Moonlight-Dialog.";
    };

    confirmCancelLabel = lib.mkOption {
      type = lib.types.str;
      default = "Abbrechen";
      description = "Beschriftung des Abbrechen-Knopfs im Moonlight-Dialog.";
    };
  };

  # _6 player
  config = lib.mkMerge [
    (lib.mkIf p.enable {
      medinix.player.modeCommands.moonlight = "${moonlightLauncher}/bin/medinix-player-moonlight";
    })

    # _9 guardrails
    (lib.mkIf p.moonlight.enable {
      assertions = [
        {
          assertion = p.enable;
          tag = "mediNix-moonlight-561";
          message = ''
            [mediNix/56-player] medinix.player.moonlight.enable = true setzt
            medinix.player.enable = true voraus (Wayland-Kiosk aus 560-player-kiosk).
          '';
        }
      ];
    })

    (lib.mkIf p.enable {
      assertions = [
        ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "moonlight"
          moonlightPackage.version
        )
        {
          assertion = !(lib.elem "moonlight" p.modes) || p.moonlight.enable;
          tag = "mediNix-moonlight-561";
          message = ''
            [mediNix/56-player] Modus "moonlight" in medinix.player.modes
            verlangt medinix.player.moonlight.enable = true.
          '';
        }
      ];
    })

    (lib.mkIf (p.enable && p.moonlight.enable) {
      assertions = [
        {
          assertion = p.moonlight.server != "";
          tag = "mediNix-moonlight-561";
          message = ''
            [mediNix/56-player] medinix.player.moonlight.server darf nicht leer sein.
          '';
        }
        {
          assertion = p.moonlight.app != "";
          tag = "mediNix-moonlight-561";
          message = ''
            [mediNix/56-player] medinix.player.moonlight.app darf nicht leer sein.
          '';
        }
        {
          assertion = p.modes != [ ];
          tag = "mediNix-moonlight-561";
          message = ''
            [mediNix/56-player] medinix.player.modes darf nicht leer sein.
          '';
        }
      ];
    })
  ];
}
