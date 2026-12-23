# ---
# id: "player"
# kind: module
# num: 557
# title: "TV-Kiosk-Player (Wayland Labwc)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns", "blast-radius"]
# upstream: "intern"
# provides: ["player"]
# ---
# 55-core/557-player.nix — hardwareunabhaengiger Wayland-TV-Kiosk.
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
        <windowRule identifier="*" type="normal">
          <action name="SetFullscreen" />
        </windowRule>
      </windowRules>
    </labwc_config>
    EOF
  '';

  # Wrapper setzt XDG_RUNTIME_DIR auch ohne PAM-Env und startet Labwc als
  # Single-App-Session: endet das Kiosk-Kommando, endet Labwc (-> Restart).
  kioskLauncher = pkgs.writeShellScript "medinix-player-kiosk-launcher" ''
    set -eu
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    exec ${pkgs.labwc}/bin/labwc \
      -C ${lib.escapeShellArg (toString labwcConfig)} \
      -S ${lib.escapeShellArg p.kioskCommand}
  '';
in
{
  options.medinix.player = {
    enable = lib.mkEnableOption "Blechfreier Wayland-TV-Kiosk (Labwc)";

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
        das Labwc als Single-App-Session startet. Die Anwendung waehlt anhand
        von `/run/medinix-player-mode` den aktiven Player-Modus.
      '';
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
      {
        assertion = cfg.host.gpu.vendor != "none";
        tag = "mediNix-player-557";
        message = ''
          [mediNix/55-core] medinix.player.enable = true verlangt eine
          explizite GPU-Familie (medinix.host.gpu.vendor != "none").
          Kein stiller CPU-Fallback im Kiosk-Player.
        '';
      }
      {
        assertion = config.users.users ? ${p.user};
        tag = "mediNix-player-557";
        message = ''
          [mediNix/55-core] medinix.player.user = "${p.user}" existiert nicht
          in users.users. Entweder den Nutzer anlegen oder "medinix" nutzen.
        '';
      }
      {
        assertion = p.kioskCommand != "";
        tag = "mediNix-player-557";
        message = ''
          [mediNix/55-core] medinix.player.kioskCommand darf nicht leer sein.
        '';
      }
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
