# ---
# id: "player"
# kind: module
# num: 561
# title: "TV-Kiosk-Player (Wayland Labwc, LAN-only)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns", "blast-radius"]
# upstream: "intern"
# provides: ["player"]
# ---
# 56-player/561-player.nix — hardwareunabhaengiger Wayland-TV-Kiosk der
# LAN-only-Dekade 56-player. Die Player-Apps Fladder, Moonfin, Moonlight-Qt und
# YouTube (VacuumTube) werden hier zentral als Modi bereitgestellt; der Host
# setzt nur wenige flache Werte (Modusliste, Startmodus, Umgebung, Umgebungs-
# Pakete, Moonlight-Ziel). Kein WAN: 56-player ist strikt LAN-only (Gate 519).
#
# Ein GUI-Dienst (Labwc als DRM-Kiosk auf tty1 mit genau einem
# Single-App-Kommando), kein X11/Desktop, kein Server-Stack. Der Host liefert
# die GPU-Familie ueber `medinix.host.gpu.vendor`; die passenden
# VA-API-/OpenCL-Variablen kommen aus `lib/gpu.nix`.
#
# Nur bei `medinix.player.enable = true` aktiv (Zero-Side-Effect fuer
# `nixosModules.default`).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  p = cfg.player;

  gpuLib = import ../lib/gpu.nix { inherit lib pkgs; };
  gpuConfig = gpuLib.resolve cfg.host.gpu.vendor;

  kioskService = "medinix-player-kiosk";

  # Labwc-Konfiguration: keine Xwayland-Persistenz, keine Desktopshell.
  labwcConfig = pkgs.runCommand "medinix-labwc-config" { } ''
    mkdir -p "$out"
    cat > "$out/rc.xml" <<'EOF'
    <?xml version="1.0"?>
    <labwc_config>
      <core>
        <xwaylandPersistence>no</xwaylandPersistence>
      </core>
      <windowRules>
        <windowRule identifier="*">
          <action name="Maximize" />
        </windowRule>
      </windowRules>
    </labwc_config>
    EOF
  '';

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

  moonlightPackage = if p.moonlight.package != null then p.moonlight.package else pkgs.moonlight-qt;

  defaultMode =
    if p.initialMode != "" then
      p.initialMode
    else if p.modes != [ ] then
      lib.head p.modes
    else
      "";

  modeCases = lib.concatStringsSep "\n" (
    lib.optional (lib.elem "fladder" p.modes) ''
      fladder)
        exec ${p.fladderPackage}/bin/fladder
        ;;
    ''
    ++ lib.optional (lib.elem "moonfin" p.modes) ''
      moonfin)
        exec ${p.moonfinPackage}/bin/medinix-moonfin
        ;;
    ''
    ++ lib.optional (lib.elem "moonlight" p.modes) (
      ''
        moonlight)
          export QT_QPA_PLATFORM=wayland
      ''
      + lib.optionalString p.moonlight.confirmEnable ''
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
      ''
      + lib.optionalString (!p.moonlight.confirmEnable) ''
        exec ${moonlightPackage}/bin/moonlight stream \
          ${lib.escapeShellArgs p.moonlight.streamArgs} \
          ${lib.escapeShellArg p.moonlight.server} \
          ${lib.escapeShellArg p.moonlight.app}
      ''
      + ''
        ;;
      ''
    )
    ++ lib.optional (lib.elem "youtube" p.modes) ''
      youtube)
        exec ${p.youtubePackage}/bin/VacuumTube --ozone-platform=wayland --fullscreen
        ;;
    ''
  );

  defaultKiosk = pkgs.writeShellScriptBin "medinix-player-kiosk" ''
    set -eu
    mode="$(${pkgs.coreutils}/bin/cat /run/medinix-player-mode 2>/dev/null || true)"
    if [ -z "$mode" ]; then
      mode=${lib.escapeShellArg defaultMode}
    fi
    case "$mode" in
    ${modeCases}
      *)
        echo "medinix-player-kiosk: unknown mode '$mode'" >&2
        exit 1
        ;;
    esac
  '';

  resolvedKioskCommand =
    if p.kioskCommand != "" then p.kioskCommand else "${defaultKiosk}/bin/medinix-player-kiosk";

  # Wrapper setzt XDG_RUNTIME_DIR auch ohne PAM-Env und startet Labwc als
  # Single-App-Session: endet das Kiosk-Kommando, endet Labwc (-> Restart).
  kioskLauncher = pkgs.writeShellScript "medinix-player-kiosk-launcher" ''
    set -eu
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    exec ${pkgs.labwc}/bin/labwc \
      -C ${lib.escapeShellArg (toString labwcConfig)} \
      -S ${lib.escapeShellArg resolvedKioskCommand}
  '';
in
{
  options.medinix.player = {
    enable = lib.mkEnableOption "LAN-only Wayland-TV-Kiosk (Labwc)";

    user = lib.mkOption {
      type = lib.types.str;
      default = "medinix";
      description = "Kiosk-Ausfuehrungsnutzer (unprivilegiert, Wayland-Sitzung).";
    };

    kioskCommand = lib.mkOption {
      type = lib.types.str;
      default = "";
      description = ''
        Vollstaendiger Pfad zum Kiosk-Programm (ein ausfuehrbares Kommando),
        das Labwc als Single-App-Session startet. Leer (Default) = automatisch
        erzeugtes Kiosk-Kommando aus `medinix.player.modes` fuer Fladder,
        Moonfin, Moonlight und YouTube (VacuumTube).
      '';
    };

    fladderPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.fladder;
      defaultText = lib.literalExpression "pkgs.fladder";
      description = "Paket fuer den Kiosk-Modus `fladder` (Fladder, inkl. mdk-sdk).";
    };

    moonfinPackage = lib.mkOption {
      type = lib.types.package;
      default = moonfinWrapper;
      defaultText = lib.literalExpression "AppImage-Wrapper (Moonfin 3.2.0)";
      description = ''
        Paket fuer den Kiosk-Modus `moonfin`. Default ist der AppImage-Wrapper
        (`bin/medinix-moonfin`); ein Override muss eine ausfuehrbare Datei
        `bin/medinix-moonfin` mitbringen.
      '';
    };

    youtubePackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.vacuum-tube;
      defaultText = lib.literalExpression "pkgs.vacuum-tube";
      description = "Paket fuer den Kiosk-Modus `youtube` (VacuumTube, Leanback).";
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Zusaetzliche Umgebungsvariablen fuer die Labwc-Kiosk-Sitzung.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Zusaetzliche Pakete fuer die Player-Sitzung (System-Pakete).";
    };
  };

  config = lib.mkIf p.enable {
    assertions = [
      ((import ../lib/version-ratchet.nix { inherit lib; }).assertionFor "fladder"
        p.fladderPackage.version
      )
      {
        assertion = cfg.host.gpu.vendor != "none";
        tag = "mediNix-player-561";
        message = ''
          [mediNix/56-player] medinix.player.enable = true verlangt eine
          explizite GPU-Familie (medinix.host.gpu.vendor != "none").
          Kein stiller CPU-Fallback im Kiosk-Player.
        '';
      }
      {
        assertion = config.users.users ? ${p.user};
        tag = "mediNix-player-561";
        message = ''
          [mediNix/56-player] medinix.player.user = "${p.user}" existiert nicht
          in users.users. Entweder den Nutzer anlegen oder "medinix" nutzen.
        '';
      }
      {
        assertion = p.kioskCommand != "" || p.modes != [ ];
        tag = "mediNix-player-561";
        message = ''
          [mediNix/56-player] medinix.player braucht entweder ein explizites
          kioskCommand oder eine nicht-leere Modusliste `medinix.player.modes`.
        '';
      }
    ];

    # Altprofil der entfernten Jellyfin-Desktop-App restlos loeschen.
    systemd.tmpfiles.rules = [
      "R /var/lib/medinix/jellyfin-desktop"
    ];

    # ── Selbsttragender Default-User (ohne feste UID, ohne media) ────────
    users.users.medinix = lib.mkIf (p.user == "medinix") {
      isNormalUser = lib.mkDefault true;
      hashedPassword = lib.mkDefault "!";
      # User-Manager schon vor der ersten SSH-/Kiosk-Session starten, damit
      # PipeWire/WirePlumber und die Audio-Sockets beim Kiosk-Start bereit sind.
      linger = lib.mkDefault true;
      extraGroups = [
        "audio"
        "video"
        "input"
        "render"
      ];
    };

    environment.systemPackages = p.extraPackages;

    # ── Audio: PipeWire (ALSA + Pulse-Kompatibilitaet inkl. HDMI) ────────
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = false;
      pulse.enable = true;
      wireplumber.enable = true;
    };
    services.pulseaudio.enable = lib.mkDefault false;
    security.rtkit.enable = true;

    # Fladder TV-/Leanback-Schalter vorbelegen; bestehende Logins und weitere
    # Einstellungen in shared_preferences.json bleiben erhalten.
    system.activationScripts = lib.optionalAttrs (lib.elem "fladder" p.modes) {
      medinix-player-fladder-prefs = {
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
    };

    # PAM-Dienst fuer die Logind-Sitzung des Kiosk-Dienstes (DRM/Input-Zugriff).
    security.pam.services."medinix-kiosk" = {
      startSession = true;
      rules.session.systemd.enable = lib.mkDefault true;
    };

    # ── Wayland-Kiosk: EIN GUI-Dienst (Labwc), kein X11/DE ───────────────
    systemd.services.${kioskService} = {
      description = "mediNix Wayland TV-Kiosk (Labwc)";
      wantedBy = [ "graphical.target" ];
      conflicts = [ "getty@tty1.service" ];
      after = [
        "systemd-user-sessions.service"
        "plymouth-start.service"
        "plymouth-quit-wait.service"
        "systemd-logind.service"
        "getty@tty1.service"
        "network-online.target"
      ];
      before = [ "graphical.target" ];
      wants = [
        "dbus.socket"
        "systemd-logind.service"
        "plymouth-quit.service"
        "network-online.target"
      ];
      unitConfig.StartLimitIntervalSec = 0;
      environment =
        gpuConfig.env
        // p.environment
        // {
          QT_QPA_PLATFORM = "wayland";
          XDG_SESSION_TYPE = "wayland";
        };
      serviceConfig = {
        User = p.user;
        PAMName = "medinix-kiosk";
        TTYPath = "/dev/tty1";
        TTYReset = "yes";
        TTYVHangup = "yes";
        TTYVTDisallocate = "yes";
        StandardInput = "tty-fail";
        StandardOutput = "journal";
        StandardError = "journal";
        IgnoreSIGPIPE = false;
        UtmpIdentifier = "%n";
        UtmpMode = "user";
        ExecStart = "${kioskLauncher}";
        Restart = "always";
        RestartSec = "2s";
        TimeoutStopSec = "2s";
      };
    };

    # Kiosk nach Netzwerk-Start neu starten (Player brauchen Netzzugang).
    services.networkd-dispatcher = {
      enable = true;
      rules."player-network-ready" = {
        onState = [ "routable" ];
        script = ''
          #!/bin/sh
          ${pkgs.systemd}/bin/systemctl --no-block try-restart ${kioskService}.service || true
        '';
      };
    };

    systemd.services."getty@tty1".enable = false;
    systemd.services."autovt@tty1".enable = false;

    # Power-Taste im TV-Kiosk: sauberer Suspend statt Herunterfahren.
    services.logind.settings.Login.HandlePowerKey = lib.mkDefault "suspend";
  };
}
