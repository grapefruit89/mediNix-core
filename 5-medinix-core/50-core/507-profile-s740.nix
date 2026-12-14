# ---
# id: "507-profile-s740"
# title: "Host-Profil: Fujitsu Futro S740 Media-Player (opt-in, Default aus)"
# domain: 50
# folder: "50-core"
# status: active
# complexity: 4
# last_reviewed: 2026-12-14
# links:
#   adr: ADR-0000
# anchors: ["declarative", "host-vs-guest", "least-privilege", "fail-closed"]
# provides: ["options.medinix.hostProfiles.s740"]
# requires: []
# ---
# 50-core/507-profile-s740.nix — Media-PLAYER-Profil des Fujitsu Futro S740
# (Celeron J4105, Gemini Lake Gen9.5 UHD 600, WLAN primaer / LAN-Fallback, headless).
#
# Rolle: media-player. Kein Server-Stack (kein Jellyfin-Server, kein *arr,
# kein Caddy). Auf der Kiste laeuft genau ein GUI-Dienst: cage + jellyfin-desktop.
#
# Belegt (2026-12-14 am Host gemessen):
#   - jellyfin-desktop 2.0.0 (--tv --fullscreen per --help bestaetigt)
#   - services.cage existiert in NixOS 26.05, Unit heisst cage-tty1
#   - VA-API: mpv nutzt drmprime auf /dev/dri/renderD128, LIBVA_DRIVER_NAME=iHD
#   - WLAN rtl8xxxu (0bda:8179), power/control=on, iw power_save off
#   - Governor powersave, nowatchdog, SATA-ALPM med_power_with_dipm
#
# Nur bei `medinix.hostProfiles.s740.enable = true` aktiv.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.medinix;
  profile = cfg.hostProfiles.s740;

  jellyfinProfileId = "0123456789abcdef0123456789abcdef";
  jellyfinConfigDir = profile.jellyfinConfigDir;

  # jellyfin-desktop startet direkt in die TV-Oberflaeche mit festem Config-Dir.
  jellyfinKiosk = pkgs.writeShellScriptBin "jellyfin-kiosk" ''
    exec ${pkgs.jellyfin-desktop}/bin/jellyfin-desktop \
      --fullscreen --tv --config-dir ${lib.escapeShellArg jellyfinConfigDir}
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
        path = {
          startupurl_desktop = "https://${cfg.cluster.jellyfinDomain}/";
          startupurl_extension = "bundled";
        };
      };
      version = 7;
    }
  );

  # OSMC-Remote (2017:1688): Standard-HID-Keycodes -> Jellyfin-Desktop-Aktionen.
  # Alias-Namen (evdev/App-Token) sind absichtlich mit abgedeckt.
  osmcInputMapJson = builtins.toJSON {
    name = "OSMC Remote";
    idmatcher = "OSMC Remote Controller";
    mapping = {
      "KEY_BACK" = "back";
      "KEY_ESC" = "back";
      "KEY_HOMEPAGE" = "home";
      "KEY_HOME" = "home";
      "KEY_INFO" = "toggle_osd";
      "KEY_CONTEXT_MENU" = "context_menu";
      "KEY_MENU" = "context_menu";
      "KEY_PLAYPAUSE" = "play_pause";
      "KEY_PLAY_PAUSE" = "play_pause";
    };
  };
  osmcInputMap = pkgs.writeText "osmc-remote.json" osmcInputMapJson;
in
{
  options.medinix.hostProfiles.s740 = {
    enable = lib.mkEnableOption "Fujitsu Futro S740 Media-Player-Profil (cage + jellyfin-desktop)";

    wifiInterface = lib.mkOption {
      type = lib.types.str;
      default = "wlan0";
      description = "WLAN-Interface (Host-Wert, in local.nix setzen).";
    };

    ethernetInterface = lib.mkOption {
      type = lib.types.str;
      default = "eth0";
      description = "LAN-Fallback/Debug (Host-Wert, in local.nix setzen).";
    };

    secretsFile = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/medinix/wireless.env";
      description = "Datei mit `psk_home=...` (root:wpa_supplicant 0640).";
    };

    jellyfinConfigDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/medinix/jellyfin-desktop";
      description = "Persistenter --config-dir fuer jellyfin-desktop.";
    };
  };

  config = lib.mkIf profile.enable {
    # --- GPU & VA-API (Gemini Lake Gen9.5 -> iHD) -------------------------
    hardware.graphics = {
      enable = true;
      extraPackages = with pkgs; [
        intel-media-driver
        libva
      ];
    };

    # --- Wayland-Kiosk: EIN GUI-Dienst, kein X11/DE -----------------------
    services.cage = {
      enable = true;
      user = "medinix";
      program = "${jellyfinKiosk}/bin/jellyfin-kiosk";
      environment = {
        LIBVA_DRIVER_NAME = "iHD";
        QT_QPA_PLATFORM = "wayland";
      };
    };

    # Kiosk erst nach dem Netz starten (Login-Seite soll erreichbar sein).
    systemd.services."cage-tty1".after = [ "network-online.target" ];
    systemd.services."cage-tty1".wants = [ "network-online.target" ];

    # Kein konkurrierender Getty/Autologin auf tty1 (auch kein autovt).
    systemd.services."getty@tty1".enable = false;
    systemd.services."autovt@tty1".enable = false;
    systemd.services."autovt@".enable = false;

    # --- Persistente jellyfin-desktop-Konfiguration + Remote-Inputmap ----
    # /var/lib/medinix muss fuer medinix durchquerbar sein (wireless.env
    # bleibt 0640 root:wpa_supplicant und damit unlesbar).
    system.activationScripts."medinix-jellyfin-seed" = {
      deps = [ "users" ];
      text = ''
        ${pkgs.coreutils}/bin/chmod 0755 /var/lib/medinix
        ${pkgs.coreutils}/bin/install -d -o medinix -g users -m 0750 ${lib.escapeShellArg jellyfinConfigDir}
        ${pkgs.coreutils}/bin/install -d -o medinix -g users -m 0750 ${lib.escapeShellArg "${jellyfinConfigDir}/profiles"}
        ${pkgs.coreutils}/bin/install -d -o medinix -g users -m 0750 ${lib.escapeShellArg "${jellyfinConfigDir}/profiles/${jellyfinProfileId}"}
        ${pkgs.coreutils}/bin/install -d -o medinix -g users -m 0750 ${lib.escapeShellArg "${jellyfinConfigDir}/profiles/${jellyfinProfileId}/logs"}
        ${pkgs.coreutils}/bin/install -d -o medinix -g users -m 0750 ${lib.escapeShellArg "${jellyfinConfigDir}/inputmaps"}

        ${pkgs.coreutils}/bin/install -o medinix -g users -m 0640 ${jellyfinProfilesJson} ${lib.escapeShellArg "${jellyfinConfigDir}/profiles.json"}
        ${pkgs.coreutils}/bin/install -o medinix -g users -m 0640 ${jellyfinProfileJson} ${lib.escapeShellArg "${jellyfinConfigDir}/profiles/${jellyfinProfileId}/profile.json"}
        ${pkgs.coreutils}/bin/install -o medinix -g users -m 0640 ${jellyfinDesktopConf} ${lib.escapeShellArg "${jellyfinConfigDir}/profiles/${jellyfinProfileId}/jellyfin-desktop.conf"}
        ${pkgs.coreutils}/bin/install -o medinix -g users -m 0640 ${osmcInputMap} ${lib.escapeShellArg "${jellyfinConfigDir}/inputmaps/osmc-remote.json"}
        ${pkgs.coreutils}/bin/ln -sfn ../../inputmaps ${lib.escapeShellArg "${jellyfinConfigDir}/profiles/${jellyfinProfileId}/inputmaps"}
      '';
    };

    # --- Netzwerk: genau EIN DHCP-Client (systemd-networkd) ---------------
    networking.useDHCP = false;
    networking.extraHosts = ''
      ${cfg.cluster.serverLanIp} ${cfg.cluster.jellyfinDomain} ${cfg.cluster.idDomain}
    '';
    systemd.network.enable = true;

    networking.wireless = {
      enable = lib.mkDefault true;
      secretsFile = lib.mkDefault profile.secretsFile;
    };

    # --- udev: USB-Autosuspend fuer den WLAN-Stick verbieten + SATA-ALPM --
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0bda", ATTR{idProduct}=="8179", TEST=="power/control", ATTR{power/control}="on"
      ACTION=="add", SUBSYSTEM=="scsi_host", KERNEL=="host*", ATTR{link_power_management_policy}="med_power_with_dipm"
      # S3-Wakeup: OSMC-Remote (2017:1688) + Eltern-Hub + Root-Hub freigeben
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="2017", ATTR{idProduct}=="1688", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
      ACTION=="add", SUBSYSTEM=="usb", DEVPATH=="*/usb1/1-8", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
      ACTION=="add", SUBSYSTEM=="usb", KERNEL=="usb1", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
      # OSMC-Maus-Interface ignorieren: kein Mauszeiger unter Wayland/cage
      ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ATTRS{idVendor}=="2017", ATTRS{idProduct}=="1688", ENV{ID_INPUT_MOUSE}=="1", ENV{ID_INPUT_KEY}!="1", ENV{LIBINPUT_IGNORE_DEVICE}="1"
    '';

    # Nach S3-Resume: WLAN-Powersave aus + wpa_supplicant/networkd sauber neu.
    powerManagement.resumeCommands = ''
      ${pkgs.iw}/bin/iw dev ${lib.escapeShellArg profile.wifiInterface} set power_save off || true
      systemctl restart wpa_supplicant-${profile.wifiInterface}.service systemd-networkd.service
      ${pkgs.iw}/bin/iw dev ${lib.escapeShellArg profile.wifiInterface} set power_save off || true
      ( ${pkgs.curl}/bin/curl -fsS --max-time 2 "https://${cfg.cluster.jellyfinDomain}/System/Ping" >/dev/null 2>&1 || true ) &
    '';

    # --- WiFi-Watchdog (nicht loopend): 2x Dienst-Neustart, Reboot max 1/30min
    systemd.services.medinix-wifi-watchdog = {
      description = "Self-healing WiFi watchdog (headless media player)";
      path = with pkgs; [
        iproute2
        iputils
        systemd
        coreutils
        gawk
      ];
      serviceConfig.Type = "oneshot";
      script = ''
        GW=$(ip route show default | awk '/default/ {print $3; exit}')
        if [ -n "$GW" ] && ping -c 2 -W 3 "$GW" >/dev/null 2>&1; then
          rm -f /run/medinix-wifi-fails
          exit 0
        fi

        FAILS=$(cat /run/medinix-wifi-fails 2>/dev/null || echo 0)
        FAILS=$((FAILS + 1))
        echo "$FAILS" > /run/medinix-wifi-fails

        if [ "$FAILS" -eq 2 ]; then
          systemctl restart "wpa_supplicant-${profile.wifiInterface}.service" systemd-networkd.service
        elif [ "$FAILS" -ge 4 ]; then
          NOW=$(date +%s)
          LAST=$(cat /var/lib/medinix/last-watchdog-reboot 2>/dev/null || echo 0)
          if [ $((NOW - LAST)) -gt 1800 ]; then
            mkdir -p /var/lib/medinix
            echo "$NOW" > /var/lib/medinix/last-watchdog-reboot
            systemctl reboot
          fi
        fi
      '';
    };

    systemd.timers.medinix-wifi-watchdog = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "90s";
      };
    };

    # --- Strom sparen (nur gemessen/belegt) -------------------------------
    powerManagement.cpuFreqGovernor = "powersave";
    boot.kernelParams = [
      "nowatchdog"
      "quiet"
      "splash"
    ];
    boot.consoleLogLevel = 3;
    boot.plymouth.enable = false;
    boot.kernel.sysctl."vm.swappiness" = 10;
    services.fstrim.enable = true;
    zramSwap = {
      enable = true;
      memoryPercent = 50;
    };

    # --- SSH-Haertung & genau EIN Admin-User ------------------------------
    services.openssh = {
      enable = true;
      openFirewall = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        PermitEmptyPasswords = false;
        MaxAuthTries = 3;
        LoginGraceTime = "30s";
      };
    };

    networking.firewall.enable = true;
    networking.firewall.allowedTCPPorts = [ 22 ];

    users.mutableUsers = false;
    security.sudo.wheelNeedsPassword = false;

    users.users.root = {
      hashedPassword = "!";
      openssh.authorizedKeys.keys = [ ];
    };

    users.users.medinix = {
      isNormalUser = true;
      uid = 1000;
      hashedPassword = "!";
      extraGroups = [
        "wheel"
        "audio"
        "video"
        "input"
        "render"
      ];
    };

    # --- Minimal ----------------------------------------------------------
    services.nscd.enable = false;
    system.nssModules = lib.mkForce [ ];
    systemd.oomd.enable = false;
    services.avahi.enable = false;
    environment.systemPackages = with pkgs; [
      nano
      git
      efibootmgr
      iw
      (pkgs.callPackage ../packages/learn-remote { })
    ];
    documentation.enable = false;
    documentation.nixos.enable = false;
    documentation.man.enable = false;
    time.timeZone = "Europe/Berlin";

    nix.settings.auto-optimise-store = lib.mkDefault true;
    # medinix hat bereits passwortloses sudo (wheel); trusted-user macht
    # Remote-Deploys mit --target-host ohne Signaturumweg moeglich.
    nix.settings.trusted-users = [
      "root"
      "medinix"
    ];
    nix.gc = lib.mkDefault {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
    nix.optimise.automatic = lib.mkDefault true;

    # --- Fail-Closed ------------------------------------------------------
    assertions = [
      {
        assertion = !config.networking.useDHCP;
        message = "[s740] networking.useDHCP muss false sein (dhcpcd + networkd Doppel-IP).";
      }
      {
        assertion = config.services.openssh.settings.PasswordAuthentication == false;
        message = "[s740] SSH-Passwortauthentifizierung darf nicht aktiv sein.";
      }
      {
        assertion = config.services.openssh.settings.KbdInteractiveAuthentication == false;
        message = "[s740] SSH-Tastaturinteraktion darf nicht aktiv sein.";
      }
      {
        assertion = config.services.openssh.settings.PermitRootLogin == "no";
        message = "[s740] PermitRootLogin muss 'no' sein.";
      }
      {
        assertion = !config.users.mutableUsers;
        message = "[s740] users.mutableUsers muss false sein.";
      }
      {
        assertion = config.users.users.medinix.uid == 1000;
        message = "[s740] User medinix muss UID 1000 besitzen.";
      }
      {
        assertion = config.users.users.medinix.hashedPassword == "!";
        message = "[s740] medinix darf kein Passwort haben (nur Key).";
      }
      {
        assertion = !(config.users.users ? nixos);
        message = "[s740] Schatten-Account 'nixos' verboten.";
      }
      {
        assertion = config.users.users.root.hashedPassword == "!";
        message = "[s740] Root-Passwort muss gesperrt sein.";
      }
      {
        assertion = builtins.elem "wheel" config.users.users.medinix.extraGroups;
        message = "[s740] medinix muss in der wheel-Gruppe sein.";
      }
      {
        assertion =
          config.services.openssh.enable
          && builtins.length config.users.users.medinix.openssh.authorizedKeys.keys >= 2;
        message = "[s740] SSH muss aktiv sein und mindestens zwei Keys hinterlegt haben.";
      }
      {
        assertion = builtins.elem "medinix" config.nix.settings.trusted-users;
        message =
          "[s740] nix.settings.trusted-users muss 'medinix' enthalten. "
          + "Deploy ausschliesslich lokal gebaut per: nixos-rebuild switch "
          + "--flake \"path:\$PWD#s740\" --target-host medinix@192.168.2.164 --use-remote-sudo";
      }
      {
        assertion = !config.services.nscd.enable;
        message = "[s740] nscd-Overhead ist auszuschalten.";
      }
      {
        assertion = !config.systemd.oomd.enable;
        message = "[s740] oomd-Overhead ist auszuschalten.";
      }
    ];
  };
}
