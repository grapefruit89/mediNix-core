# ---
# id: "player"
# kind: module
# num: 557
# title: "Jellyfin TV-Kiosk-Player (Wayland cage + jellyfin-desktop)"
# status: active
# anchors: ["least-privilege", "separation-of-concerns", "blast-radius"]
# upstream: "intern"
# provides: ["player"]
# ---
# 55-core/557-player.nix — hardwareunabhaengiger TV-Kiosk-Player.
#
# Ein GUI-Dienst (cage auf tty1 + jellyfin-desktop), kein X11/Desktop, kein
# Server-Stack. Der Host liefert die GPU-Familie ueber
# `medinix.host.gpu.vendor`; die passenden VA-API-/OpenCL-Variablen kommen aus
# `lib/gpu.nix` und werden hier nicht dupliziert oder hartkodiert.
#
# Nur bei `medinix.player.enable = true` aktiv (Zero-Side-Effect fuer
# `nixosModules.default`). Das persistente Profil-/Token-Verzeichnis wird
# nicht-destruktiv geseedet: bestehende Dateien bleiben unberuehrt.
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

  # Immer der GPU-Record: fuer VAAPI/NVDEC ist das "copy" (mpv auto-copy,
  # Hardware-Decode mit Rueckkopie). Direktes "enabled" (mpv auto/Zero-Copy)
  # entkoppelt im libmpv-/Qt-Renderpfad Bild und Ton (Daumenkino bei
  # weiterlaufendem Ton) — deshalb hier kein "enabled" mehr.
  jellyfinDecoderMode = gpuConfig.decoder.jellyfinHardwareDecoding;

  jellyfinProfileId = "0123456789abcdef0123456789abcdef";

  jellyfinKiosk = pkgs.writeShellScriptBin "jellyfin-kiosk" ''
    exec ${pkgs.jellyfin-desktop}/bin/jellyfin-desktop \
      ${lib.escapeShellArgs p.jellyfinArgs} \
      --config-dir ${lib.escapeShellArg p.configDir}
  '';

  jellyfinProfilesJson = pkgs.writeText "jellyfin-profiles.json" (
    builtins.toJSON {
      defaultProfile = jellyfinProfileId;
    }
  );

  jellyfinProfileJson = pkgs.writeText "jellyfin-profile.json" (
    builtins.toJSON {
      name = "Default";
    }
  );

  jellyfinDesktopConf = pkgs.writeText "jellyfin-desktop.conf" (
    builtins.toJSON {
      sections = {
        main = {
          # TV-Kiosk ohne sichtbaren Mauszeiger.
          disablemouse = true;
        };
        path = {
          startupurl_desktop = p.upstreamUrl;
          startupurl_extension = "bundled";
        };
        # Decoder-Wert kommt aus dem GPU-Record (lib/gpu.nix); `copy`
        # laesst mpv `auto-copy` den verfuegbaren Hardwaredecoder waehlen.
        audio = {
          device = "auto";
          channels = "2.0";
        };
        # Schluesselname folgt dem Schema von jellyfin-desktop
        # (`hardwareDecoding`, nicht `jellyfinHardwareDecoding`).
        video = {
          hardwareDecoding = jellyfinDecoderMode;
        };
      };
      version = 7;
    }
  );

  profileDir = "${p.configDir}/profiles/${jellyfinProfileId}";
  logsDir = "${profileDir}/logs";
  inputmapsDir = "${p.configDir}/inputmaps";
in
{
  options.medinix.player = {
    enable = lib.mkEnableOption "Blechfreier TV-Kiosk-Player (cage + jellyfin-desktop)";

    user = lib.mkOption {
      type = lib.types.str;
      default = "medinix";
      description = "Kiosk-Ausfuehrungsnutzer (unprivilegiert, Wayland-Sitzung).";
    };

    configDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/medinix/jellyfin-desktop";
      description = "Persistentes Profil-/Token-Verzeichnis fuer jellyfin-desktop.";
    };

    upstreamUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://${cfg.cluster.jellyfinDomain}/";
      description = ''
        Start-Webadresse der Jellyfin-Instanz (z. B. Cluster-Domain oder
        `http://127.0.0.1:<port>` fuer einen lokalen Loopback-Proxy). Kein
        Schema-Zwang.
      '';
    };

    inputMapFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        SSoT-Pfad einer deklarativen Remote-Inputmap (JSON), die nach
        `<configDir>/inputmaps/` verlinkt wird. null = keine Inputmap.
      '';
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Zusaetzliche Pakete fuer die Player-Sitzung (System-Pakete).";
    };

    hardwareDecoding = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Erzwingt eine beschleunigungsfaehige GPU-Deklaration (Assertion) und
        migriert bestehende Profile auf den Decoder-Modus aus dem GPU-Record
        (`sections.video.hardwareDecoding = "copy"`: mpv auto-copy; kein
        Zero-Copy `"enabled"`); bestehende Profile werden nicht-destruktiv
        migriert.
      '';
    };

    jellyfinArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "--fullscreen"
        "--tv"
      ];
      description = ''
        Startargumente fuer jellyfin-desktop im Kiosk (vor `--config-dir`).
      '';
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
        assertion = p.upstreamUrl != "";
        tag = "mediNix-player-557";
        message = ''
          [mediNix/55-core] medinix.player.upstreamUrl darf nicht leer sein.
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

    # ── Wayland-Kiosk: EIN GUI-Dienst, kein X11/DE ───────────────────────
    services.cage = {
      enable = true;
      inherit (p) user;
      program = lib.mkDefault "${jellyfinKiosk}/bin/jellyfin-kiosk";
      environment = {
        QT_QPA_PLATFORM = "wayland";
      }
      // gpuConfig.env;
    };

    systemd.services."cage-tty1".after = [ "network-online.target" ];
    systemd.services."cage-tty1".wants = [ "network-online.target" ];

    # Kiosk nie tot stehen lassen: stuerzt jellyfin-desktop oder Wayland ab,
    # startet systemd die TV-Sitzung nach 2 s neu. StartLimit aus, damit ein
    # anhaltender Fehler nicht nach fuenf Versuchen dauerhaft schwarz bleibt.
    systemd.services."cage-tty1" = {
      unitConfig.StartLimitIntervalSec = 0;
      serviceConfig = {
        Restart = "always";
        RestartSec = "2s";
      };
    };

    # Der Kiosk kann vor dem ersten routable-Event starten (wait-online ist
    # bewusst aus); WebEngine bleibt dann auf seinem Offline-Fehlerbild
    # stehen. Ereignisgetrieben beim Netzwerk-Start den Kiosk neu starten.
    services.networkd-dispatcher = {
      enable = true;
      rules."player-network-ready" = {
        onState = [ "routable" ];
        script = ''
          #!/bin/sh
          ${pkgs.systemd}/bin/systemctl --no-block try-restart cage-tty1.service || true
        '';
      };
    };

    systemd.services."getty@tty1".enable = false;
    systemd.services."autovt@tty1".enable = false;

    # Power-Taste im TV-Kiosk: sauberer Suspend statt Herunterfahren.
    services.logind.settings.Login.HandlePowerKey = lib.mkDefault "suspend";

    # ── Deklaratives Config-Seeding (tmpfiles + nicht-destruktiv) ────────
    systemd.tmpfiles.rules = [
      "d /var/lib/medinix 0755 root root -"
      "d ${p.configDir} 0750 ${p.user} users -"
      "d ${p.configDir}/profiles 0750 ${p.user} users -"
      "d ${profileDir} 0750 ${p.user} users -"
      "d ${logsDir} 0750 ${p.user} users -"
      "d ${inputmapsDir} 0750 ${p.user} users -"
      "L+ ${profileDir}/inputmaps - - - - ../../inputmaps"
    ]
    ++ lib.optionals (p.inputMapFile != null) [
      "L+ ${inputmapsDir}/${baseNameOf (toString p.inputMapFile)} - - - - ${p.inputMapFile}"
    ];

    system.activationScripts."medinix-player-seed" = {
      deps = [ "users" ];
      text = ''
        ${pkgs.coreutils}/bin/install -d -m 0755 /var/lib/medinix
        ${pkgs.coreutils}/bin/install -d -o ${p.user} -g users -m 0750 ${lib.escapeShellArg p.configDir}
        ${pkgs.coreutils}/bin/install -d -o ${p.user} -g users -m 0750 ${lib.escapeShellArg "${p.configDir}/profiles"}
        ${pkgs.coreutils}/bin/install -d -o ${p.user} -g users -m 0750 ${lib.escapeShellArg profileDir}
        ${pkgs.coreutils}/bin/install -d -o ${p.user} -g users -m 0750 ${lib.escapeShellArg logsDir}
        ${pkgs.coreutils}/bin/install -d -o ${p.user} -g users -m 0750 ${lib.escapeShellArg inputmapsDir}

        if [ ! -f ${lib.escapeShellArg "${p.configDir}/profiles.json"} ]; then
          ${pkgs.coreutils}/bin/install -o ${p.user} -g users -m 0640 ${jellyfinProfilesJson} ${lib.escapeShellArg "${p.configDir}/profiles.json"}
        fi
        if [ ! -f ${lib.escapeShellArg "${profileDir}/profile.json"} ]; then
          ${pkgs.coreutils}/bin/install -o ${p.user} -g users -m 0640 ${jellyfinProfileJson} ${lib.escapeShellArg "${profileDir}/profile.json"}
        fi
        if [ ! -f ${lib.escapeShellArg "${profileDir}/jellyfin-desktop.conf"} ]; then
          ${pkgs.coreutils}/bin/install -o ${p.user} -g users -m 0640 ${jellyfinDesktopConf} ${lib.escapeShellArg "${profileDir}/jellyfin-desktop.conf"}
        fi
      '';
    };

    system.activationScripts.medinix-player-hardware-decoding = lib.mkIf p.hardwareDecoding {
      deps = [ "medinix-player-seed" ];
      text = ''
        conf=${lib.escapeShellArg "${profileDir}/jellyfin-desktop.conf"}
        if [ -f "$conf" ]; then
          cur=$(${pkgs.jq}/bin/jq -r '.sections.video.hardwareDecoding // empty' "$conf" 2>/dev/null || true)
          if [ "$cur" != ${lib.escapeShellArg jellyfinDecoderMode} ]; then
            tmp=$(${pkgs.coreutils}/bin/mktemp)
            if ${pkgs.jq}/bin/jq --indent 4 --arg v ${lib.escapeShellArg jellyfinDecoderMode} '.sections.video.hardwareDecoding = $v' "$conf" > "$tmp"; then
              ${pkgs.coreutils}/bin/install -o ${lib.escapeShellArg p.user} -g users -m 0640 "$tmp" "$conf"
            fi
            ${pkgs.coreutils}/bin/rm -f "$tmp"
          fi
        fi
      '';
    };

    system.activationScripts.medinix-player-ui = {
      deps = [ "medinix-player-seed" ];
      text = ''
        conf=${lib.escapeShellArg "${profileDir}/jellyfin-desktop.conf"}
        if [ -f "$conf" ]; then
          cur=$(${pkgs.jq}/bin/jq -r '.sections.main.disablemouse // empty' "$conf" 2>/dev/null || true)
          if [ "$cur" != "true" ]; then
            tmp=$(${pkgs.coreutils}/bin/mktemp)
            if ${pkgs.jq}/bin/jq --indent 4 '.sections.main.disablemouse = true' "$conf" > "$tmp"; then
              ${pkgs.coreutils}/bin/install -o ${lib.escapeShellArg p.user} -g users -m 0640 "$tmp" "$conf"
            fi
            ${pkgs.coreutils}/bin/rm -f "$tmp"
          fi
        fi
      '';
    };

    systemd.services."cage-tty1".restartTriggers = [
      (pkgs.writeText "medinix-player-network-ready" "restart kiosk when network becomes routable")
      (pkgs.writeText "medinix-player-ui" "sections.main.disablemouse=true")
    ]
    ++ lib.optionals p.hardwareDecoding [
      (pkgs.writeText "medinix-player-hardware-decoding" "sections.video.hardwareDecoding=${jellyfinDecoderMode}")
    ];
  };
}
