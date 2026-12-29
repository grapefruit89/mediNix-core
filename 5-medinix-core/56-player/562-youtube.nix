# ---
# id: "youtube"
# kind: module
# num: 562
# title: "YouTube — VacuumTube im Wayland-Kiosk"
# status: active
# anchors: ["separation-of-concerns", "least-privilege"]
# upstream: "intern"
# provides: ["youtube"]
# requires: ["player"]
# ---
# 56-player/562-youtube.nix — YouTube-Leanback ueber VacuumTube.
#
# Das Modul besitzt das Paket-Option `medinix.player.youtubePackage` und
# steuert das Startkommando fuer den Kiosk-Dispatch aus 560-player-kiosk.nix
# bei. Player-Apps sind LAN-only (Dekade 56-player; WAN-Gate 519).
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
  options.medinix.player.youtubePackage = lib.mkOption {
    type = lib.types.package;
    default = pkgs.vacuum-tube;
    defaultText = lib.literalExpression "pkgs.vacuum-tube";
    description = "Paket fuer den Kiosk-Modus `youtube` (VacuumTube, Leanback).";
  };

  # _6 player
  config = lib.mkMerge [
    (lib.mkIf p.enable {
      medinix.player.modeCommands.youtube = "${p.youtubePackage}/bin/VacuumTube --ozone-platform=wayland --fullscreen";
    })
  ];
}
