# ---
# id: "moonfin"
# kind: module
# num: 564
# title: "Moonfin — Jellyfin-Client im Wayland-Kiosk"
# status: active
# anchors: ["separation-of-concerns", "least-privilege"]
# upstream: "intern"
# provides: ["moonfin"]
# requires: ["player"]
# ---
# 56-player/564-moonfin.nix — Moonfin-AppImage, Wrapper, Paket-Option und
# Startkommando fuer den Wayland-Kiosk aus 560-player-kiosk.nix.
# Player-Apps sind LAN-only (Dekade 56-player; WAN-Gate 519).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  p = config.medinix.player;

  # Moonfin 3.2.0 (Linux-AppImage, Flutter): offizieller Release-Build.
  # appimage-run braucht zusaetzlich libepoxy/libXv sowie Mesa/glvnd fuer EGL.
  moonfinAppImage = pkgs.fetchurl {
    url = "https://github.com/Moonfin-Client/Moonfin-Core/releases/download/3.2.0/Moonfin_Linux_v3.2.0.AppImage";
    hash = "sha256-1JbG/Xu4RjJTN90dOdg3c2hpZDQXedXtfNghnQj+fMk=";
  };
  moonfinRun = pkgs.appimage-run.override {
    extraPkgs =
      p: with p; [
        libepoxy
        libXv
        mesa
        libglvnd
        libsecret
        gnome-keyring
      ];
  };
  moonfinWrapper = pkgs.writeShellScriptBin "medinix-moonfin" ''
    export APPIMAGE_EXTRACT_AND_RUN=1
    export GDK_BACKEND=wayland
    export GTK_CSD=0
    exec ${pkgs.util-linux}/bin/setpriv \
      --inh-caps=-all \
      --ambient-caps=-all \
      -- \
      ${moonfinRun}/bin/appimage-run ${moonfinAppImage}
  '';
in
{
  # _0 foundation
  options.medinix.player.moonfinPackage = lib.mkOption {
    type = lib.types.package;
    default = moonfinWrapper;
    defaultText = lib.literalExpression "AppImage-Wrapper (Moonfin 3.2.0)";
    description = ''
      Paket fuer den Kiosk-Modus `moonfin`. Default ist der AppImage-Wrapper
      (`bin/medinix-moonfin`); ein Override muss eine ausfuehrbare Datei
      `bin/medinix-moonfin` mitbringen.
    '';
  };

  # _6 player
  config = lib.mkMerge [
    (lib.mkIf p.enable {
      medinix.player.modeCommands.moonfin = "${p.moonfinPackage}/bin/medinix-moonfin";
    })
  ];
}
